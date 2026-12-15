class_name CameraRig
extends Camera3D
## Street-football sideline camera. Stable horizontal orientation, perspective
## depth and bounded tracking of the action. Full-field view remains optional.
## Mode indices are intentionally preserved for old settings and career saves.
# IDs 0-6 are part of the saved settings format. Append, never reorder.
enum { CAM_BROADCAST, CAM_LOW, CAM_END, CAM_TOP, CAM_FIRST_PERSON, CAM_SECOND_PERSON, CAM_THIRD_PERSON,
	CAM_LONGITUDINAL, CAM_ORBIT, CAM_MOBILE, CAM_TACTICAL }
const NAMES := ["Lateral", "Lateral próxima", "Diagonal", "Campo inteiro"]
const STREET_NAMES := ["Lateral", "Lateral próxima", "Diagonal", "Campo inteiro", "1ª pessoa", "2ª pessoa · Frontal", "3ª pessoa · Atrás",
	"Longitudinal", "Orbital", "Individual próxima", "Tática elevada"]
const STREET_DEFAULT := CAM_LONGITUDINAL
const SAFE_WIDTH := 0.86
const SAFE_HEIGHT := 0.76
const LENS_FOV := 44.0
const CLOSE_FOV := 46.0
const PLAYER_HEIGHT := 2.15
var mode: int = CAM_BROADCAST
var keeper_view := false # transient drill camera, never a saved mode index
var field_type := C.FIELD_COURT
var focus := Vector3.ZERO
var shake := 0.0
var impact_scale := 1.0
const IMPACT_MAX_OFFSET := 0.085


static func impact_profile(quality: int, enabled: bool) -> float:
	if not enabled or quality == MatchFx.MINIMAL:
		return 0.0
	return 0.45 if quality == MatchFx.REDUCED else 1.0


static func event_impulse(events: Array, sim: MatchSim) -> float:
	var strength := 0.0
	for event in events:
		var kind := str(event.get("type", ""))
		var actor := MatchFx.event_player(sim, int(event.get("by", -1)))
		var victim := MatchFx.event_player(sim, int(event.get("victim", -1)))
		var local_actor := actor != null and actor.human >= 0
		var local_victim := victim != null and victim.human >= 0
		var value := 0.0
		match kind:
			"goal":
				value = 0.85 if bool(event.get("late_lead", false)) or bool(event.get("overtime", false)) else 0.65
			"fire_shot": value = 0.40
			"kick":
				if local_actor and event.get("kind", "") == "shot":
					var power := KickPresentation.feedback_strength(sim.field_type, float(event.get("power", 0.0)))
					if power > 0.45:
						value = lerpf(0.10, 0.26, power)
			"aerial":
				if local_actor and bool(event.get("shot", false)):
					value = 0.26
			"combat_stagger":
				if local_victim:
					value = 0.14
			"combat_down":
				if local_victim:
					value = 0.34
			"shot_block", "save":
				if local_actor and (kind == "shot_block" or not bool(event.get("catch", false))):
					value = 0.20
		strength = maxf(strength, value)
	return strength


static func impact_offset(axes: Basis, time: float, intensity: float, scale_factor: float, which: int) -> Vector3:
	if which in [CAM_TOP, CAM_TACTICAL]:
		return Vector3.ZERO
	var wave := Vector2(sin(time * 47.0), cos(time * 39.0)).limit_length(1.0)
	return (axes.x * wave.x + axes.y * wave.y) * IMPACT_MAX_OFFSET * clampf(intensity, 0.0, 1.0) * clampf(scale_factor, 0.0, 1.0)


# A short anticipation point only for a verified released shot heading
# into the goal area. This is an estimate for framing, not a goal test.
static func shot_interest(sim: MatchSim) -> Vector3:
	if sim.phase != C.PH_PLAY:
		return Vector3.INF
	var team := sim._released_shot_team()
	if team < 0:
		return Vector3.INF
	var g := sim.goal_pos(team)
	var v := sim.ball.vel
	if v.x * sim.attack_dir(team) <= 3.0:
		return Vector3.INF
	var t := (g.x - sim.ball.pos.x) / v.x
	if t < 0.0 or t > 0.65:
		return Vector3.INF
	var z := sim.ball.pos.z + v.z * t
	var y := maxf(C.BALL_R, sim.ball.pos.y + v.y * t - 0.5 * C.GRAVITY * t * t)
	if absf(z) > C.goal_half_width(sim.field_type) + 0.65 or y > C.goal_height(sim.field_type) + 0.45:
		return Vector3.INF
	return Vector3(g.x, y, z)
var end_dir := 1.0
var _framed := false
var _last_mode := -1
var _last_keeper_view := false
var player_subject := -1
var orbit_yaw := 0.0
var orbit_recentering := false
const ORBIT_RECENTER_SPEED := 7.5
var _personal_anchor := Vector3.ZERO
var _personal_arm := 1.0
var _personal_fov := 68.0
const PERSONAL_EXTRA_FOV := 14.0
const PERSONAL_LENS_OPEN_RATE := 10.0
const PERSONAL_LENS_CLOSE_RATE := 2.5
const PERSONAL_WALL_MARGIN := 0.26
const STREET_CAMERA_SHOULDER := 1.50
const ARM_RECOVERY_RATE := 5.0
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


static func modes_for(field: int, human_count: int = -1) -> Array:
	var modes := [CAM_BROADCAST, CAM_LOW, CAM_END, CAM_TOP]
	if field == C.FIELD_STREET and human_count in [-1, 1]:
		modes.append_array([CAM_FIRST_PERSON, CAM_SECOND_PERSON, CAM_THIRD_PERSON])
	modes.append(CAM_LONGITUDINAL)
	if human_count in [-1, 1]:
		modes.append_array([CAM_ORBIT, CAM_MOBILE])
	modes.append(CAM_TACTICAL)
	return modes


static func name_for(which: int) -> String:
	return str(STREET_NAMES[clampi(which, 0, STREET_NAMES.size() - 1)])


static func description_for(which: int) -> String:
	match which:
		CAM_BROADCAST: return "Visão lateral da jogada."
		CAM_LOW: return "Lateral mais baixa, próxima da ação."
		CAM_END: return "Ângulo diagonal acompanhando a bola."
		CAM_TOP: return "Visão de todo o campo, quase de cima."
		CAM_FIRST_PERSON: return "Na altura dos olhos do atleta."
		CAM_SECOND_PERSON: return "Vista frontal do atleta controlado."
		CAM_THIRD_PERSON: return "Atrás do atleta, acompanhando seus movimentos."
		CAM_LONGITUDINAL: return "Vista elevada ao longo do campo."
		CAM_ORBIT: return "Girar: N/M, analógico direito ou arrasto. Centralizar: H, analógico direito para baixo ou toque duplo."
		CAM_MOBILE: return "Vista individual elevada e próxima."
		CAM_TACTICAL: return "Perspectiva elevada de toda a equipe."
		_: return ""


static func names_for(field: int) -> Array:
	var names := []
	for which in modes_for(field):
		names.append(name_for(int(which)))
	return names


static func personal_mode(which: int) -> bool:
	return which in [CAM_FIRST_PERSON, CAM_SECOND_PERSON, CAM_THIRD_PERSON, CAM_ORBIT, CAM_MOBILE]


static func saved_mode(field: int, which: int) -> int:
	var choice := clampi(which, CAM_BROADCAST, CAM_TACTICAL)
	if field != C.FIELD_STREET and choice in [CAM_FIRST_PERSON, CAM_SECOND_PERSON, CAM_THIRD_PERSON]:
		return CAM_TOP
	return choice


static func mode_index(field: int, which: int) -> int:
	return maxi(0, modes_for(field).find(saved_mode(field, which)))


static func mode_at(field: int, index: int) -> int:
	var modes := modes_for(field)
	return int(modes[clampi(index, 0, modes.size() - 1)])


static func available_mode(field: int, which: int, human_count: int) -> int:
	var choice := saved_mode(field, which)
	if personal_mode(choice) and human_count != 1:
		return CAM_LONGITUDINAL if choice in [CAM_ORBIT, CAM_MOBILE] else CAM_BROADCAST
	return choice


static func next_mode(field: int, which: int, human_count: int) -> int:
	var modes := modes_for(field, human_count)
	var index := modes.find(which)
	return int(modes[(index + 1) % modes.size()])


func turn_orbit(amount: float) -> void:
	if is_finite(amount) and absf(amount) > 0.00001:
		orbit_recentering = false
		# Positive input means turn the view toward screen-right.
		orbit_yaw = wrapf(orbit_yaw - clampf(amount, -PI, PI), -PI, PI)


func request_orbit_recenter() -> void:
	# Use the existing team-relative attack axis, not the position of the
	# goal or ball. Neither player facing nor pending commands are changed.
	orbit_yaw = wrapf(orbit_yaw, -PI, PI) if is_finite(orbit_yaw) else 0.0
	orbit_recentering = absf(orbit_yaw) > 0.0001
	if not orbit_recentering:
		orbit_yaw = 0.0


func advance_orbit_recenter(dt: float) -> void:
	if not orbit_recentering or not is_finite(dt) or dt <= 0.0:
		return
	orbit_yaw = move_toward(orbit_yaw, 0.0, ORBIT_RECENTER_SPEED * minf(dt, 0.1))
	if is_zero_approx(orbit_yaw):
		orbit_yaw = 0.0
		orbit_recentering = false


static func orbit_recenter_held(raw: Vector2, previous: bool) -> bool:
	# The right stick's unused vertical axis avoids taking R3 (attack or
	# a remapped gameplay action). Hysteresis avoids repeated triggers.
	if not raw.is_finite():
		return false
	if previous:
		return raw.y > 0.40
	return raw.y >= 0.80 and absf(raw.x) <= 0.35


static func personal_layout(which: int, athlete: Vector3, attack: float, field: int = C.FIELD_STREET, yaw: float = 0.0) -> Dictionary:
	# Stable team-relative heading prevents camera-relative steering from
	# rotating its own reference frame. The frontal view looks backward.
	var forward := Vector3.RIGHT * (-1.0 if attack < 0.0 else 1.0)
	var eye: Vector3
	var target: Vector3
	var lens: float
	match which:
		CAM_FIRST_PERSON:
			eye = athlete + Vector3.UP * 1.70 + forward * 0.12
			target = eye + forward - Vector3.UP * 0.94
			lens = 90.0
		CAM_SECOND_PERSON:
			eye = athlete + forward * 4.6 + Vector3.UP * 2.65
			target = athlete + Vector3.UP * 0.83
			lens = 68.0
		CAM_ORBIT:
			# Low, independently rotatable chase view; wider spacing on court.
			forward = forward.rotated(Vector3.UP, yaw)
			var distance := 5.2 if field == C.FIELD_STREET else 6.5
			eye = athlete - forward * distance + Vector3.UP * (3.1 if field == C.FIELD_STREET else 3.8)
			target = athlete + forward * 1.6 + Vector3.UP * 0.8
			lens = 72.0
		CAM_MOBILE:
			# Compact, elevated view: fixed axes and more ground near the feet.
			eye = athlete - forward * (3.4 if field == C.FIELD_STREET else 4.5) + Vector3.UP * (4.8 if field == C.FIELD_STREET else 5.8)
			target = athlete + forward * 1.15 + Vector3.UP * 0.45
			lens = 76.0
		_:
			eye = athlete - forward * 4.7 + Vector3.UP * 3.35
			target = athlete + forward * 1.4 + Vector3.UP * 0.65
			lens = 68.0
	return {"position": eye, "target": target, "basis": Basis.looking_at((target - eye).normalized(), Vector3.UP), "fov": lens}


# Camera-only clearance. The pitch is analytical (no physics colliders),
# so do not add raycast bodies or change the simulation's ball boundaries.
# In the street the camera may use the empty sidewalk, but never the
# neighborhood frontage. In court keep the lens inside the rounded boards.
static func personal_safe_point(field: int, point: Vector3) -> bool:
	if not point.is_finite():
		return false
	if field == C.FIELD_STREET:
		return absf(point.x) <= C.TRAFFIC_END_X - 0.6 and absf(point.z) <= C.STREET_HZ + STREET_CAMERA_SHOULDER
	var inner := Vector2(C.HX - C.CORNER_R, C.HZ - C.CORNER_R)
	var outside := Vector2(maxf(0.0, absf(point.x) - inner.x), maxf(0.0, absf(point.z) - inner.y))
	return outside.length_squared() <= pow(C.CORNER_R - PERSONAL_WALL_MARGIN, 2.0)


static func safe_personal_anchor(field: int, point: Vector3) -> Vector3:
	if field == C.FIELD_STREET:
		return Vector3(clampf(point.x, -C.TRAFFIC_END_X + 0.6, C.TRAFFIC_END_X - 0.6), point.y,
			clampf(point.z, -C.STREET_HZ - STREET_CAMERA_SHOULDER, C.STREET_HZ + STREET_CAMERA_SHOULDER))
	var inner := Vector2(C.HX - C.CORNER_R, C.HZ - C.CORNER_R)
	var center := Vector2(clampf(point.x, -inner.x, inner.x), clampf(point.z, -inner.y, inner.y))
	var flat := center + (Vector2(point.x, point.z) - center).limit_length(C.CORNER_R - PERSONAL_WALL_MARGIN - 0.001)
	return Vector3(flat.x, point.y, flat.y)


static func personal_clearance(field: int, anchor: Vector3, desired: Vector3) -> float:
	if personal_safe_point(field, desired):
		return 1.0
	if not personal_safe_point(field, anchor):
		return 0.0
	# Both legal regions are convex. A bounded binary search finds the
	# greatest safe fraction along the camera arm, including rounded corners.
	var lo := 0.0
	var hi := 1.0
	for i in 14:
		var mid := (lo + hi) * 0.5
		if personal_safe_point(field, anchor.lerp(desired, mid)):
			lo = mid
		else:
			hi = mid
	return lo


static func advance_personal_arm(current: float, allowed: float, dt: float, reset: bool = false) -> float:
	# Retract immediately, return smoothly. Never interpolate through a wall.
	if reset or allowed <= current:
		return allowed
	return minf(allowed, lerpf(current, allowed, 1.0 - exp(-maxf(dt, 0.0) * ARM_RECOVERY_RATE)))


static func constrained_personal_layout(layout: Dictionary, anchor: Vector3, arm: float) -> Dictionary:
	if arm >= 1.0:
		return layout
	var desired: Vector3 = layout["position"]
	var target: Vector3 = layout["target"]
	var original_axes: Basis = layout["basis"]
	var eye := anchor.lerp(desired, clampf(arm, 0.0, 1.0))
	# Keep the elevation: moving closer at the boundary should reveal feet
	# rather than placing the lens inside the controlled athlete.
	eye.y = desired.y
	var look := target - eye
	var heading := Vector3(-original_axes.z.x, 0.0, -original_axes.z.z).normalized()
	var horizontal := Vector3(look.x, 0.0, look.z).dot(heading)
	if horizontal < 0.18:
		look += heading * (0.18 - horizontal)
	return {"position": eye, "target": eye + look, "basis": Basis.looking_at(look.normalized(), Vector3.UP), "fov": layout["fov"]}


# Adapt only the lens: never rotate the camera or alter player input.
static func personal_ball_fov(which: int, layout: Dictionary, athlete: Vector3, ball_world: Vector3, aspect: float, field: int) -> float:
	var base := float(layout["fov"])
	if which == CAM_FIRST_PERSON or not ball_world.is_finite():
		return base
	var horizontal := Vector2(ball_world.x - athlete.x, ball_world.z - athlete.z)
	var reach := 9.0 if field == C.FIELD_STREET else 14.0
	if horizontal.length_squared() > reach * reach:
		return base
	var eye: Vector3 = layout["position"]
	var axes: Basis = layout["basis"]
	var local := axes.transposed() * (ball_world - eye)
	var depth := -local.z
	if depth <= 0.35:
		return base
	var half_v := (absf(local.y) + C.BALL_R) / (depth * 0.88)
	var half_h := (absf(local.x) + C.BALL_R) / (depth * maxf(aspect, 0.45) * 0.88)
	var needed := rad_to_deg(2.0 * atan(maxf(half_v, half_h)))
	return clampf(needed, base, base + PERSONAL_EXTRA_FOV)


static func advance_personal_fov(current: float, desired: float, base: float, dt: float, reset: bool = false) -> float:
	desired = clampf(desired, base, base + PERSONAL_EXTRA_FOV)
	if reset:
		return desired
	current = clampf(current, base, base + PERSONAL_EXTRA_FOV)
	var rate := PERSONAL_LENS_OPEN_RATE if desired > current else PERSONAL_LENS_CLOSE_RATE
	return lerpf(current, desired, 1.0 - exp(-maxf(dt, 0.0) * rate))


# A short transfer is a translation, not a pan toward a new direction.
# Bound the lag so the newly controlled player remains the visual subject.
static func personal_transfer_cut(field: int, which: int, previous: Vector3, athlete: Vector3, dt: float, reset: bool, switched: bool) -> bool:
	var cut_distance := 3.5 if field == C.FIELD_STREET else 5.0
	return reset or which == CAM_FIRST_PERSON or not previous.is_finite() or previous.distance_to(athlete) > cut_distance or (switched and dt <= 0.0)


static func personal_follow_anchor(field: int, previous: Vector3, athlete: Vector3, dt: float, cut: bool) -> Vector3:
	if cut:
		return safe_personal_anchor(field, athlete)
	var max_lag := 1.15 if field == C.FIELD_STREET else 1.6
	var next := previous.lerp(athlete, 1.0 - exp(-maxf(dt, 0.0) * 14.0))
	return safe_personal_anchor(field, athlete + (next - athlete).limit_length(max_lag))


static func personal_actor_fits(layout: Dictionary, athlete: Vector3, aspect: float) -> bool:
	var axes: Basis = layout["basis"]
	var eye: Vector3 = layout["position"]
	var tangent := tan(deg_to_rad(float(layout["fov"])) * 0.5)
	for point: Vector3 in [athlete, athlete + Vector3.UP * PLAYER_HEIGHT]:
		var local := axes.transposed() * (point - eye)
		var depth := -local.z
		if depth <= 0.1 or absf(local.y) > depth * tangent or absf(local.x) > depth * tangent * maxf(aspect, 0.45):
			return false
	return true


static func personal_follow_layout(field: int, which: int, previous: Vector3, athlete: Vector3, attack: float, yaw: float, aspect: float, arm: float, dt: float, reset: bool, switched: bool) -> Dictionary:
	var cut := personal_transfer_cut(field, which, previous, athlete, dt, reset, switched)
	var anchor := personal_follow_anchor(field, previous, athlete, dt, cut)
	var layout := personal_layout(which, anchor, attack, field, yaw)
	var desired: Vector3 = layout["position"]
	var allowed := personal_clearance(field, anchor, desired)
	var next_arm := advance_personal_arm(arm, allowed, dt, cut)
	layout = constrained_personal_layout(layout, anchor, next_arm)
	# At a boundary a retracted arm may make even modest lag unsafe. Prefer
	# showing the current player immediately to prolonging a smooth transfer.
	if not cut and not personal_actor_fits(layout, athlete, aspect):
		cut = true
		anchor = safe_personal_anchor(field, athlete)
		layout = personal_layout(which, anchor, attack, field, yaw)
		desired = layout["position"]
		next_arm = personal_clearance(field, anchor, desired)
		layout = constrained_personal_layout(layout, anchor, next_arm)
	return {"anchor": anchor, "arm": next_arm, "layout": layout, "cut": cut}


func frame_personal(which: int, athlete: Vector3, attack: float, subject: int, dt: float, immediate: bool = false, ball_world: Vector3 = Vector3.INF) -> void:
	var reset := immediate or not _framed or _last_mode != which or player_subject < 0
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var follow := personal_follow_layout(field_type, which, _personal_anchor, athlete, attack, orbit_yaw, aspect, _personal_arm, dt, reset, player_subject != subject)
	_personal_anchor = follow["anchor"]
	_personal_arm = float(follow["arm"])
	reset = bool(follow["cut"])
	var layout: Dictionary = follow["layout"]
	var axes: Basis = layout["basis"]
	var position_now: Vector3 = layout["position"]
	projection = Camera3D.PROJECTION_PERSPECTIVE
	var base_fov := float(layout["fov"])
	var wanted_fov := personal_ball_fov(which, layout, athlete, ball_world, aspect, field_type)
	_personal_fov = advance_personal_fov(_personal_fov, wanted_fov, base_fov, dt, reset or which == CAM_FIRST_PERSON)
	fov = _personal_fov
	near = 0.045 if which == CAM_FIRST_PERSON else 0.10
	shake = 0.0
	focus = athlete
	global_transform = Transform3D(axes, position_now)
	_framed = true
	_last_mode = which
	_last_keeper_view = false
	player_subject = subject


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


static func traffic_district_points() -> PackedVector3Array:
	# The interruption is also an establishing shot. Include the full
	# driving corridor, retreat space, junctions and the first rear block.
	var points := field_points(C.FIELD_STREET, true)
	for x: float in [-29.0, 29.0]:
		points.append(Vector3(x, 0.0, -35.0))
		points.append(Vector3(x, 5.0, -35.0))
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
		CAM_LONGITUDINAL:
			pitch = deg_to_rad(48.0)
			yaw = deg_to_rad(-direction * 90.0)
		CAM_TACTICAL:
			pitch = deg_to_rad(65.0)
			yaw = deg_to_rad(-direction * 48.0)
	var back := Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
	return Basis.looking_at(-back, Vector3.UP)


static func lens_fov(which: int) -> float:
	if which in [CAM_LONGITUDINAL, CAM_TACTICAL]:
		return 56.0
	return CLOSE_FOV if which == CAM_LOW else LENS_FOV


static func min_distance(field: int, which: int) -> float:
	if which == CAM_LONGITUDINAL:
		return 10.5 if field == C.FIELD_STREET else 14.0
	if which == CAM_TACTICAL:
		return 12.0 if field == C.FIELD_STREET else 17.0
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


static func keeper_basis() -> Basis:
	var pitch := deg_to_rad(44.0)
	var back := Vector3(-cos(pitch), sin(pitch), 0.0)
	return Basis.looking_at(-back, Vector3.UP)


static func keeper_points(goal: Vector2, keeper: Vector2, ball_position: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	for x: float in [goal.x - C.GOAL_DEPTH, goal.x + 13.0]:
		for z: float in [-4.5, 4.5]:
			points.append(Vector3(x, 0.0, z))
			points.append(Vector3(x, PLAYER_HEIGHT, z))
	points.append(C.v3(keeper, 0.0))
	points.append(C.v3(keeper, PLAYER_HEIGHT))
	if ball_position.is_finite() and absf(ball_position.x - goal.x) <= 15.0:
		points.append(ball_position)
	return points


static func finishing_points(goal: Vector2, shooter: Vector2, bp: Vector3) -> PackedVector3Array:
	var points := PackedVector3Array()
	for x: float in [goal.x - 17.0, goal.x + C.GOAL_DEPTH]:
		for z: float in [-4.0, 4.0]:
			points.append(Vector3(x, 0.0, z))
			points.append(Vector3(x, PLAYER_HEIGHT, z))
	points.append(C.v3(shooter, 0.0))
	points.append(C.v3(shooter, PLAYER_HEIGHT))
	if bp.is_finite() and absf(bp.x - goal.x) <= 20.0:
		points.append(bp)
	return points


static func fit_layout(points: PackedVector3Array, aspect: float, field: int, which: int, direction: float = 1.0, keeper: bool = false) -> Dictionary:
	var axes := keeper_basis() if keeper else camera_basis(which, direction)
	var inverse := axes.transposed()
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for point in points:
		var local := inverse * point
		lo = lo.min(local)
		hi = hi.max(local)
	var mid := (lo + hi) * 0.5 if not points.is_empty() else Vector3.ZERO
	var center := axes * mid
	var vertical_fov := 48.0 if keeper else lens_fov(which)
	var orthographic := which == CAM_TOP and not keeper
	var minimum := 9.0 if field == C.FIELD_STREET else 12.0
	var height := required_size(points, center, axes, aspect, minimum)
	var distance := required_distance(points, center, axes, aspect, vertical_fov, 10.0 if keeper else min_distance(field, which))
	return {"basis": axes, "center": center, "size": height, "distance": distance, "fov": vertical_fov, "orthographic": orthographic}


func snap_to(p: Vector3) -> void:
	shake = 0.0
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


func frame_action(points: PackedVector3Array, dt: float, immediate: bool = false, fallback_mode: int = -1) -> void:
	if points.is_empty():
		return
	var vp := get_viewport().get_visible_rect().size
	var aspect := vp.x / maxf(vp.y, 1.0)
	var framing_mode := fallback_mode if fallback_mode >= 0 else mode
	if personal_mode(framing_mode):
		framing_mode = CAM_BROADCAST
	var layout := fit_layout(points, aspect, field_type, framing_mode, end_dir, keeper_view)
	var axes: Basis = layout["basis"]
	var center: Vector3 = layout["center"]
	var desired: float = layout["distance"]
	var vertical_fov: float = layout["fov"]
	var orthographic: bool = layout["orthographic"]
	var desired_size: float = layout["size"]
	var reset := immediate or not _framed or _last_mode != framing_mode or _last_keeper_view != keeper_view or player_subject >= 0
	player_subject = -1
	near = 0.15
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
	_last_mode = framing_mode
	_last_keeper_view = keeper_view
	shake = maxf(0.0, shake - maxf(dt, 0.0) * 2.5)
	_shake_clock = fposmod(_shake_clock + maxf(dt, 0.0), TAU)
	var offset := Vector3.ZERO if keeper_view else impact_offset(axes, _shake_clock, shake, impact_scale, framing_mode)
	# Guarantee the same safe frustum after a lateral camera impulse.
	# Do not store the temporary distance in the normal zoom state.
	var framed_distance := _distance
	if not orthographic and not offset.is_zero_approx():
		framed_distance = maxf(framed_distance, required_distance(points, focus + offset, axes, aspect, vertical_fov, desired))
	global_transform = Transform3D(axes, focus + offset + axes.z * (58.0 if orthographic else framed_distance))


func screen_to_world(stick: Vector2) -> Vector2:
	return world_stick(global_basis, stick)


static func world_stick(axes: Basis, stick: Vector2) -> Vector2:
	var right := axes.x
	var forward := -axes.z
	var r2 := Vector2(right.x, right.z).normalized()
	var f2 := Vector2(forward.x, forward.z)
	if f2.length() < 0.05:
		f2 = Vector2(axes.y.x, axes.y.z)
	return r2 * stick.x - f2.normalized() * stick.y
