class_name CameraRig
extends Camera3D
## Orthographic arcade cameras; fit actual action points with a stable orientation.
enum { CAM_BROADCAST, CAM_LOW, CAM_END, CAM_TOP }
const NAMES := ["Tática", "Ação próxima", "Diagonal", "Campo inteiro"]
const SAFE_WIDTH := 0.86
const SAFE_HEIGHT := 0.72
var mode: int = CAM_BROADCAST
var field_type := C.FIELD_COURT
var focus := Vector3.ZERO
var shake := 0.0
var end_dir := 1.0
var _framed := false
var _last_mode := -1


func _ready() -> void:
	projection = Camera3D.PROJECTION_ORTHOGONAL
	keep_aspect = Camera3D.KEEP_HEIGHT
	near = 0.3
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
			points.append(Vector3(x, 2.15, z))
	return points


static func camera_basis(which: int, direction: float = 1.0) -> Basis:
	var back := Vector3(0, 0.86, 0.51)
	match which:
		CAM_LOW:
			back = Vector3(0, 0.72, 0.69)
		CAM_END:
			back = Vector3(-direction * 0.37, 0.87, 0.42)
		CAM_TOP:
			back = Vector3(0, 0.985, 0.172)
	return Basis.looking_at(-back.normalized(), Vector3.UP)


static func required_size(points: PackedVector3Array, center: Vector3, axes: Basis, aspect: float, minimum: float) -> float:
	var span_x := 0.0
	var span_y := 0.0
	for point in points:
		var delta := point - center
		span_x = maxf(span_x, absf(axes.x.dot(delta)))
		span_y = maxf(span_y, absf(axes.y.dot(delta)))
	return maxf(minimum, maxf(2.0 * span_x / (SAFE_WIDTH * maxf(aspect, 0.45)), 2.0 * span_y / SAFE_HEIGHT))


static func fit_layout(points: PackedVector3Array, aspect: float, field: int, which: int, direction: float = 1.0) -> Dictionary:
	var axes := camera_basis(which, direction)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for point in points:
		var projected := Vector2(axes.x.dot(point), axes.y.dot(point))
		lo = lo.min(projected)
		hi = hi.max(projected)
	var mid := (lo + hi) * 0.5 if not points.is_empty() else Vector2.ZERO
	var center := axes.x * mid.x + axes.y * mid.y
	var minimum := 11.0 if field == C.FIELD_STREET else 15.0
	return {"basis": axes, "center": center, "size": required_size(points, center, axes, aspect, minimum)}


func snap_to(p: Vector3) -> void:
	focus = p
	_framed = false
	if is_inside_tree():
		var points := field_points(field_type) if mode == CAM_TOP or (field_type == C.FIELD_STREET and mode == CAM_BROADCAST) else PackedVector3Array([p - Vector3(6, 0, 3), p + Vector3(6, 2, 3)])
		frame_action(points, 0.0, true)


func follow(target: Vector3, dt: float) -> void:
	frame_action(PackedVector3Array([target - Vector3(6, 0, 3), target + Vector3(6, 2, 3)]), dt)


func frame_action(points: PackedVector3Array, dt: float, immediate: bool = false) -> void:
	if points.is_empty():
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var layout := fit_layout(points, aspect, field_type, mode, end_dir)
	var axes: Basis = layout["basis"]
	var center: Vector3 = layout["center"]
	var desired: float = layout["size"]
	var reset := immediate or not _framed or _last_mode != mode
	if reset:
		focus = center
		size = desired
	else:
		focus = focus.lerp(center, 1.0 - exp(-maxf(dt, 0.0) * 6.0))
		var safe := required_size(points, focus, axes, aspect, desired)
		size = maxf(safe, lerpf(size, desired, 1.0 - exp(-maxf(dt, 0.0) * 2.0)))
	_framed = true
	_last_mode = mode
	shake = maxf(0.0, shake - dt * 2.5)
	var offset := Vector3.ZERO
	if shake > 0.0:
		var t := Time.get_ticks_msec() / 1000.0
		offset = (axes.x * sin(t * 47.0) + axes.y * cos(t * 39.0)) * minf(shake, 0.4) * 0.09
	global_transform = Transform3D(axes, focus + axes.z * 58.0 + offset)


func screen_to_world(stick: Vector2) -> Vector2:
	var right := global_basis.x
	var forward := -global_basis.z
	var r2 := Vector2(right.x, right.z).normalized()
	var f2 := Vector2(forward.x, forward.z)
	if f2.length() < 0.05:
		f2 = Vector2(global_basis.y.x, global_basis.y.z)
	return r2 * stick.x - f2.normalized() * stick.y
