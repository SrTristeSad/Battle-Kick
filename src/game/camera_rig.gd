class_name CameraRig
extends Camera3D
## Street-football sideline camera. Stable horizontal orientation, perspective
## depth and bounded tracking of the action. Full-field view remains optional.
## Mode indices are intentionally preserved for old settings and career saves.
enum { CAM_BROADCAST, CAM_LOW, CAM_END, CAM_TOP }
const NAMES := ["Lateral", "Lateral próxima", "Diagonal", "Campo inteiro"]
const SAFE_WIDTH := 0.86
const SAFE_HEIGHT := 0.76
const LENS_FOV := 44.0
const CLOSE_FOV := 46.0
const PLAYER_HEIGHT := 2.15
var mode: int = CAM_BROADCAST
var field_type := C.FIELD_COURT
var focus := Vector3.ZERO
var shake := 0.0
var end_dir := 1.0
var _framed := false
var _last_mode := -1
var _distance := 14.0
var _zoom_hold := 0.0
var _shake_clock := 0.0
const ZOOM_HOLD_TIME := 0.25
const ZOOM_DEADBAND := 0.025


func _ready() -> void:
	projection = Camera3D.PROJECTION_PERSPECTIVE
	keep_aspect = Camera3D.KEEP_HEIGHT
	fov = LENS_FOV
	near = 0.15
	far = 300.0


static func field_points(field: int, traffic: bool = false) -> PackedVector3Array:
	var hx := C.field_half_length(field)
	var hz := C.field_half_width(field)
	var extra_x := C.GOAL_DEPTH + 0.8 if field == C.FIELD_COURT else 0.85
	var extra_z := 0.6
	if traffic and field == C.FIELD_STREET:
		extra_x = C.TRAFFIC_END_X - hx + 2.4
		extra_z = 2.7
	var points := PackedVector3Array()
	for x: float in [-hx - extra_x, hx + extra_x]:
		for z: float in [-hz - extra_z, hz + extra_z]:
			points.append(Vector3(x, 0.0, z))
			points.append(Vector3(x, PLAYER_HEIGHT, z))
	return points


static func camera_basis(which: int, direction: float = 1.0) -> Basis:
	var pitch := deg_to_rad(35.0)
	var yaw := 0.0
	match which:
		CAM_LOW:
			pitch = deg_to_rad(29.0)
		CAM_END:
			pitch = deg_to_rad(39.0)
			yaw = deg_to_rad(-direction * 16.0)
		CAM_TOP:
			pitch = deg_to_rad(80.0)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	return Basis.looking_at(-back, Vector3.UP)


static func lens_fov(which: int) -> float:
	return CLOSE_FOV if which == CAM_LOW else LENS_FOV


static func min_distance(field: int, which: int) -> float:
	if field == C.FIELD_STREET:
		return 9.5 if which == CAM_LOW else 12.0
	return 11.5 if which == CAM_LOW else 15.0


static func required_size(points: PackedVector3Array, center: Vector3, axes: Basis, aspect: float, minimum: float) -> float:
	var span_x := 0.0
	var span_y := 0.0
	for point in points:
		var delta := point - center
		span_x = maxf(span_x, absf(axes.x.dot(delta)))
		span_y = maxf(span_y, absf(axes.y.dot(delta)))
	return maxf(minimum, maxf(2.0 * span_x / (SAFE_WIDTH * maxf(aspect, 0.45)), 2.0 * span_y / SAFE_HEIGHT))


static func required_distance(points: PackedVector3Array, center: Vector3, axes: Basis, aspect: float, vertical_fov: float, minimum: float) -> float:
	# For a perspective camera the projected scale depends on each point's
	# depth. Fit the actual frustum, rather than approximating with an
	# orthographic bounding box that makes foreground players disappear.
	var tangent := tan(deg_to_rad(vertical_fov) * 0.5)
	var half_x := tangent * maxf(aspect, 0.45) * SAFE_WIDTH
	var half_y := tangent * SAFE_HEIGHT
	var distance := minimum
	for point in points:
		var local := axes.transposed() * (point - center)
		var need := maxf(absf(local.x) / half_x, absf(local.y) / half_y)
		distance = maxf(distance, local.z + maxf(need, 1.0))
	return distance


static func fit_layout(points: PackedVector3Array, aspect: float, field: int, which: int, direction: float = 1.0) -> Dictionary:
	var axes := camera_basis(which, direction)
	var inverse := axes.transposed()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for point in points:
		var local := inverse * point
		lo = lo.min(local)
		hi = hi.max(local)
	var mid := (lo + hi) * 0.5 if not points.is_empty() else Vector3.ZERO
	var center := axes * mid
	var vertical_fov := lens_fov(which)
	var orthographic := which == CAM_TOP
	var minimum := 9.0 if field == C.FIELD_STREET else 12.0
	var height := required_size(points, center, axes, aspect, minimum)
	var distance := required_distance(points, center, axes, aspect, vertical_fov, min_distance(field, which))
	return {"basis": axes, "center": center, "size": height, "distance": distance, "fov": vertical_fov, "orthographic": orthographic}


func snap_to(p: Vector3) -> void:
	focus = p
	_framed = false
	if is_inside_tree():
		var points := field_points(field_type) if mode == CAM_TOP else PackedVector3Array([p - Vector3(5, 0, 2.7), p + Vector3(5, 2, 2.7)])
		frame_action(points, 0.0, true)


func follow(target: Vector3, dt: float) -> void:
	frame_action(PackedVector3Array([target - Vector3(5, 0, 2.7), target + Vector3(5, 2, 2.7)]), dt)


static func tracking_center(current: Vector3, desired: Vector3, dt: float) -> Vector3:
	# Catch up faster to long passes and switches, but keep short movement
	# smooth. This reduces extra widening caused solely by a lagging centre.
	var gap := current.distance_to(desired)
	var rate := 7.0 + clampf(gap - 1.0, 0.0, 8.0) * 1.5
	return current.lerp(desired, 1.0 - exp(-maxf(dt, 0.0) * rate))


static func advance_zoom(current: float, desired: float, required: float, dt: float, hold: float) -> Vector2:
	# Protect every important point immediately. Delay narrowing after a
	# wide frame so a sequence of passes does not make the lens pump.
	if required > current:
		return Vector2(required * 1.015, ZOOM_HOLD_TIME)
	var remaining := maxf(0.0, hold - maxf(dt, 0.0))
	if remaining > 0.0 or absf(current - desired) <= maxf(desired, 0.01) * ZOOM_DEADBAND:
		return Vector2(current, remaining)
	var next := maxf(required, lerpf(current, desired, 1.0 - exp(-maxf(dt, 0.0) * 1.75)))
	return Vector2(next, remaining)


func frame_action(points: PackedVector3Array, dt: float, immediate: bool = false) -> void:
	if points.is_empty():
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var layout := fit_layout(points, aspect, field_type, mode, end_dir)
	var axes: Basis = layout["basis"]
	var center: Vector3 = layout["center"]
	var desired: float = layout["distance"]
	var vertical_fov: float = layout["fov"]
	var orthographic: bool = layout["orthographic"]
	var desired_size: float = layout["size"]
	var reset := immediate or not _framed or _last_mode != mode
	projection = Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	fov = vertical_fov
	if reset:
		focus = center
		_distance = desired
		size = desired_size
		_zoom_hold = 0.0
	else:
		focus = tracking_center(focus, center, dt)
		if orthographic:
			var safe_size := required_size(points, focus, axes, aspect, desired_size)
			var zoom := advance_zoom(size, desired_size, safe_size, dt, _zoom_hold)
			size = zoom.x
			_zoom_hold = zoom.y
		else:
			var safe_distance := required_distance(points, focus, axes, aspect, vertical_fov, desired)
			var zoom := advance_zoom(_distance, desired, safe_distance, dt, _zoom_hold)
			_distance = zoom.x
			_zoom_hold = zoom.y
	_framed = true
	_last_mode = mode
	shake = maxf(0.0, shake - maxf(dt, 0.0) * 2.5)
	_shake_clock = fposmod(_shake_clock + maxf(dt, 0.0), TAU)
	var offset := Vector3.ZERO
	if shake > 0.0:
		offset = (axes.x * sin(_shake_clock * 47.0) + axes.y * cos(_shake_clock * 39.0)) * minf(shake, 0.35) * 0.06
	global_transform = Transform3D(axes, focus + axes.z * (58.0 if orthographic else _distance) + offset)


func screen_to_world(stick: Vector2) -> Vector2:
	# Camera orientation is fixed during play; movement does not reverse as
	# the ball crosses midfield or as the lens tracks a shot.
	var right := global_basis.x
	var forward := -global_basis.z
	var r2 := Vector2(right.x, right.z).normalized()
	var f2 := Vector2(forward.x, forward.z)
	if f2.length() < 0.05:
		f2 = Vector2(global_basis.y.x, global_basis.y.z)
	return r2 * stick.x - f2.normalized() * stick.y
