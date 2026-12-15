extends RefCounted
var runner


func _check_fit(points: PackedVector3Array, aspect: float, field: int, mode: int) -> void:
	var layout := CameraRig.fit_layout(points, aspect, field, mode)
	var center: Vector3 = layout["center"]
	var axes: Basis = layout["basis"]
	var height: float = layout["size"]
	var distance: float = layout["distance"]
	var tangent := tan(deg_to_rad(float(layout["fov"])) * 0.5)
	for point in points:
		var local := axes.transposed() * (point - center)
		if mode == CameraRig.CAM_TOP:
			runner.check(absf(local.x) <= height * aspect * CameraRig.SAFE_WIDTH * 0.5 + 0.001, "orthographic horizontal safe area")
			runner.check(absf(local.y) <= height * CameraRig.SAFE_HEIGHT * 0.5 + 0.001, "orthographic vertical safe area")
		else:
			var depth := distance - local.z
			runner.check(depth >= 0.99, "point remains in front of lens")
			runner.check(absf(local.x) <= depth * tangent * aspect * CameraRig.SAFE_WIDTH + 0.001, "perspective horizontal safe area")
			runner.check(absf(local.y) <= depth * tangent * CameraRig.SAFE_HEIGHT + 0.001, "perspective vertical safe area")


func test_entire_street_and_court_fit_common_screens() -> void:
	for field in [C.FIELD_STREET, C.FIELD_COURT]:
		for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
			for mode in CameraRig.NAMES.size():
				_check_fit(CameraRig.field_points(field), aspect, field, mode)


func test_traffic_camera_widens_for_car_and_sidewalk() -> void:
	var normal := CameraRig.field_points(C.FIELD_STREET)
	var traffic := CameraRig.field_points(C.FIELD_STREET, true)
	var a := CameraRig.fit_layout(normal, 16.0 / 9.0, C.FIELD_STREET, CameraRig.CAM_BROADCAST)
	var b := CameraRig.fit_layout(traffic, 16.0 / 9.0, C.FIELD_STREET, CameraRig.CAM_BROADCAST)
	runner.check(float(b["distance"]) > float(a["distance"]), "traffic expands perspective view")
	_check_fit(traffic, 16.0 / 9.0, C.FIELD_STREET, CameraRig.CAM_BROADCAST)


func test_action_frame_includes_ball_and_remote_human() -> void:
	var points := PackedVector3Array([Vector3(-18, 3.5, 5), Vector3(-20, 0, 4), Vector3(12, 2.2, -8)])
	_check_fit(points, 16.0 / 9.0, C.FIELD_COURT, CameraRig.CAM_BROADCAST)


func test_arcade_camera_lateral_angles_and_scale() -> void:
	var basis := CameraRig.camera_basis(CameraRig.CAM_BROADCAST)
	var pitch := rad_to_deg(asin(basis.z.y))
	runner.check(is_equal_approx(pitch, 35.0), "standard view uses lower sideline angle")
	runner.check(basis.x.dot(Vector3.RIGHT) > 0.999, "stable horizontal pitch")
	var points := PackedVector3Array([Vector3(-5, 0, -3), Vector3(5, 0, 3), Vector3(0, 2.15, 0)])
	var normal := CameraRig.fit_layout(points, 16.0 / 9.0, C.FIELD_COURT, CameraRig.CAM_BROADCAST)
	var close := CameraRig.fit_layout(points, 16.0 / 9.0, C.FIELD_COURT, CameraRig.CAM_LOW)
	var wide := CameraRig.fit_layout(CameraRig.field_points(C.FIELD_COURT), 16.0 / 9.0, C.FIELD_COURT, CameraRig.CAM_BROADCAST)
	runner.check(not normal["orthographic"] and not close["orthographic"], "perspective action views")
	runner.check(float(close["distance"]) < float(normal["distance"]), "close view gives larger players")
	runner.check(float(normal["distance"]) < float(wide["distance"]) * 0.6, "local action is substantially closer than whole court")
	for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
		_check_fit(points, aspect, C.FIELD_COURT, CameraRig.CAM_BROADCAST)


func test_near_foreground_requires_more_space_than_far_player() -> void:
	var axes := CameraRig.camera_basis(CameraRig.CAM_BROADCAST)
	var near_point := axes.x * 5.0 + axes.z * 4.0
	var far_point := axes.x * 5.0 - axes.z * 4.0
	var a := CameraRig.required_distance(PackedVector3Array([near_point]), Vector3.ZERO, axes, 16.0 / 9.0, CameraRig.LENS_FOV, 0.0)
	var b := CameraRig.required_distance(PackedVector3Array([far_point]), Vector3.ZERO, axes, 16.0 / 9.0, CameraRig.LENS_FOV, 0.0)
	runner.check(a > b + 7.9, "perspective fit accounts for actual player depth")


func test_camera_impacts_are_bounded_optional_and_keep_control_orientation() -> void:
	var axes := CameraRig.camera_basis(CameraRig.CAM_LOW)
	var peak := CameraRig.impact_offset(axes, 0.1, 1.0, 1.0, CameraRig.CAM_LOW)
	runner.check(peak.length() > 0.0 and peak.length() <= CameraRig.IMPACT_MAX_OFFSET + 0.000001 and absf(peak.dot(axes.z)) < 0.000001, "short lateral impulse without changing camera axes")
	runner.check(CameraRig.impact_offset(axes, 0.1, 1.0, 1.0, CameraRig.CAM_TOP).is_zero_approx(), "full-field view remains stable")
	runner.check(CameraRig.impact_profile(MatchFx.FULL, false) == 0.0 and CameraRig.impact_profile(MatchFx.MINIMAL, true) == 0.0, "disabled and minimal suppress tremor")
	runner.check(CameraRig.impact_profile(MatchFx.REDUCED, true) < CameraRig.impact_profile(MatchFx.FULL, true), "reduced profile attenuates tremor")
	var pair := TeamFactory.quick_pair(784)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {})
	var cues := [{"type": "fire_shot"}, {"type": "goal", "late_lead": true}, {"type": "fire_shot"}]
	runner.check(CameraRig.event_impulse(cues, sim) == CameraRig.event_impulse([cues[1]], sim), "effects take strongest impulse, not additive")
	runner.check(CameraRig.event_impulse([{"type": "windup", "kind": "shot", "by": 1}], sim) == 0.0, "windup never shakes camera")


func test_camera_anticipates_only_verified_short_goal_bound_shot() -> void:
	for field: int in [C.FIELD_COURT, C.FIELD_STREET]:
		var pair := TeamFactory.quick_pair(786)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"field_type": field})
		sim.phase = C.PH_PLAY
		var p := sim.players[1] as SimPlayer
		var g := sim.goal_pos(p.team)
		sim.ball.pos = C.v3(g - Vector2(sim.attack_dir(p.team) * 4.0, 0), C.BALL_R)
		sim.ball.vel = Vector3(sim.attack_dir(p.team) * 20.0, 1.0, 0)
		sim.ball.owner = -1
		sim.ball.last_touch = p.index
		sim.shot_live = true
		sim.report_shooter = p.index
		sim.report_shot_touch = sim.touch_id
		var interest := CameraRig.shot_interest(sim)
		runner.check(interest.is_finite() and is_equal_approx(interest.x, g.x), "nearby released shot adds goal crossing point")
		sim.ball.vel.z = 40.0
		runner.check(not CameraRig.shot_interest(sim).is_finite(), "wide shot does not pull camera to goal")
		sim.ball.vel.z = 0.0
		sim.touch_id += 1
		runner.check(not CameraRig.shot_interest(sim).is_finite(), "new touch cancels anticipation")
		sim.report_shot_touch = sim.touch_id
		sim.ball.owner = p.index
		runner.check(not CameraRig.shot_interest(sim).is_finite(), "carrier windup not treated as released shot")


func test_keeper_camera_fits_goal_and_shooter_without_reversing_controls() -> void:
	var goal := Vector2(-C.HX, 0.0)
	var points := CameraRig.keeper_points(goal, goal + Vector2(0.7, 5.8), Vector3(goal.x + 12.0, 1.6, -2.7))
	for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
		var layout := CameraRig.fit_layout(points, aspect, C.FIELD_COURT, CameraRig.CAM_TOP, 1.0, true)
		var axes: Basis = layout["basis"]
		var center: Vector3 = layout["center"]
		var distance: float = layout["distance"]
		var tangent := tan(deg_to_rad(float(layout["fov"])) * 0.5)
		runner.check(not layout["orthographic"] and axes.z.x < -0.5 and axes.x.z > 0.99, "behind goal stable lateral direction")
		for point in points:
			var local := axes.transposed() * (point - center)
			var depth := distance - local.z
			runner.check(depth > 0.0 and absf(local.x) <= depth * tangent * aspect * CameraRig.SAFE_WIDTH + 0.001 and absf(local.y) <= depth * tangent * CameraRig.SAFE_HEIGHT + 0.001, "keeper frame contains every point")


func test_finishing_camera_keeps_target_and_shooter_visible() -> void:
	var goal := Vector2(C.HX, 0.0)
	var points := CameraRig.finishing_points(goal, goal + Vector2(-16.0, 2.5), Vector3(C.HX, 1.9, -2.0))
	for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
		var layout := CameraRig.fit_layout(points, aspect, C.FIELD_COURT, CameraRig.CAM_BROADCAST, 1.0, true)
		var axes: Basis = layout["basis"]
		var center: Vector3 = layout["center"]
		var distance: float = layout["distance"]
		var tangent := tan(deg_to_rad(float(layout["fov"])) * 0.5)
		for point in points:
			var local := axes.transposed() * (point - center)
			var depth := distance - local.z
			runner.check(depth > 0.0 and absf(local.x) <= depth * tangent * aspect * CameraRig.SAFE_WIDTH + 0.001 and absf(local.y) <= depth * tangent * CameraRig.SAFE_HEIGHT + 0.001, "precision frame contains all points")


func test_personal_camera_perspectives_and_stable_controls() -> void:
	for side: float in [-1.0, 1.0]:
		var actor := Vector3(2.5, 0, -1.7)
		for mode: int in [CameraRig.CAM_FIRST_PERSON, CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON]:
			var layout := CameraRig.personal_layout(mode, actor, side)
			var eye: Vector3 = layout["position"]
			var axes: Basis = layout["basis"]
			var relative := (eye.x - actor.x) * side
			runner.check(eye.is_finite() and axes.is_finite() and is_equal_approx(axes.determinant(), 1.0), "valid orthonormal view")
			runner.check(absf(eye.z - actor.z) < 0.001 and eye.y > 1.5, "longitudinal instead of sideline")
			match mode:
				CameraRig.CAM_FIRST_PERSON: runner.check(relative > 0.0 and relative < 0.25 and eye.y < 1.9, "eye height and position")
				CameraRig.CAM_SECOND_PERSON: runner.check(relative > 4.0 and axes.z.x * side > 0.8, "front view faces athlete")
				CameraRig.CAM_THIRD_PERSON: runner.check(relative < -4.0 and axes.z.x * side < -0.8, "behind athlete faces attack")
			var up := CameraRig.world_stick(axes, Vector2.UP)
			var right := CameraRig.world_stick(axes, Vector2.RIGHT)
			runner.check(absf(up.dot(right)) < 0.001 and is_equal_approx(up.length(), 1.0), "movement matches screen axes")
			runner.check(up.x * side < -0.99 if mode == CameraRig.CAM_SECOND_PERSON else up.x * side > 0.99, "up follows visible heading")
			var moved := CameraRig.personal_layout(mode, actor + Vector3(5, 0, 2), side)
			var moved_axes: Basis = moved["basis"]
			var moved_eye: Vector3 = moved["position"]
			runner.check(moved_axes.is_equal_approx(axes) and moved_eye.is_equal_approx(eye + Vector3(5, 0, 2)), "player motion cannot rotate controls")


func test_personal_camera_external_modes_frame_actor_and_near_ball() -> void:
	for side: float in [-1.0, 1.0]:
		var actor := Vector3.ZERO
		for mode: int in [CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON]:
			var layout := CameraRig.personal_layout(mode, actor, side)
			var axes: Basis = layout["basis"]
			var eye: Vector3 = layout["position"]
			var tangent := tan(deg_to_rad(float(layout["fov"])) * 0.5)
			for point: Vector3 in [actor, actor + Vector3.UP * CameraRig.PLAYER_HEIGHT, Vector3(side * 0.6, C.BALL_R, 0.0)]:
				var local := axes.transposed() * (point - eye)
				runner.check(local.z < 0.0 and absf(local.y) < -local.z * tangent and absf(local.x) < -local.z * tangent * 16.0 / 9.0, "whole player and adjacent ball visible")
		var first := CameraRig.personal_layout(CameraRig.CAM_FIRST_PERSON, actor, side)
		var first_axes: Basis = first["basis"]
		var first_eye: Vector3 = first["position"]
		var local := first_axes.transposed() * (Vector3(side * 0.6, C.BALL_R, 0.0) - first_eye)
		runner.check(local.z < 0.0 and absf(local.y) < -local.z * tan(deg_to_rad(float(first["fov"])) * 0.5), "first person sees forward foot touch")


func test_personal_camera_available_only_for_single_street_controller() -> void:
	runner.check(CameraRig.names_for(C.FIELD_STREET).size() == 11 and CameraRig.names_for(C.FIELD_COURT).size() == 8, "separate lists and four new references")
	for mode: int in [4, 5, 6]:
		runner.check(CameraRig.available_mode(C.FIELD_STREET, mode, 1) == mode, "single player can choose each personal view")
		runner.check(CameraRig.available_mode(C.FIELD_STREET, mode, 2) == 0 and CameraRig.available_mode(C.FIELD_STREET, mode, 0) == 0, "shared play and CPU use wide camera")
		runner.check(CameraRig.available_mode(C.FIELD_COURT, mode, 1) == 3, "court retains old camera range")
	runner.check(CameraRig.next_mode(C.FIELD_STREET, 3, 1) == 4 and CameraRig.next_mode(C.FIELD_STREET, 6, 1) == 7, "street cycle preserves original seven and adds references")
	runner.check(CameraRig.next_mode(C.FIELD_STREET, 3, 2) == 7 and CameraRig.next_mode(C.FIELD_COURT, 3, 1) == 7, "shared and court skip old street-only views")


func test_personal_camera_ball_behind_uses_correct_edge_direction() -> void:
	var area := Rect2(0, 0, 1280, 720)
	var left := PlayGuide.behind_indicator(area, Vector3(-3, -1, 5))
	var right := PlayGuide.behind_indicator(area, Vector3(3, -1, 5))
	var back := PlayGuide.behind_indicator(area, Vector3(0, 0, 5))
	runner.check(left["dir"].x < 0.0 and right["dir"].x > 0.0 and back["dir"].y > 0.99, "no mirrored arrow for behind-camera ball")


func test_reference_camera_catalog_in_both_fields() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		var modes := CameraRig.modes_for(field)
		for i in modes.size():
			var mode := CameraRig.mode_at(field, i)
			runner.check(CameraRig.mode_index(field, mode) == i and CameraRig.names_for(field)[i] == CameraRig.name_for(mode), "menu uses persistent ID rather than sparse index")
		for mode: int in [CameraRig.CAM_LONGITUDINAL, CameraRig.CAM_ORBIT, CameraRig.CAM_MOBILE, CameraRig.CAM_TACTICAL]:
			runner.check(modes.has(mode) and CameraRig.available_mode(field, mode, 1) == mode, "reference available in both fields")
		for count: int in [0, 2, 4]:
			runner.check(CameraRig.available_mode(field, CameraRig.CAM_ORBIT, count) == CameraRig.CAM_LONGITUDINAL and CameraRig.available_mode(field, CameraRig.CAM_MOBILE, count) == CameraRig.CAM_LONGITUDINAL, "shared fallback follows action")
			var shared := CameraRig.modes_for(field, count)
			runner.check(shared.size() == 6 and not shared.has(CameraRig.CAM_ORBIT) and not shared.has(CameraRig.CAM_MOBILE), "no personal view in shared camera cycle")
		var current := 0
		var seen := {}
		for i in modes.size():
			seen[current] = true
			current = CameraRig.next_mode(field, current, 1)
		runner.check(current == 0 and seen.size() == modes.size(), "complete camera cycle")


func test_reference_shared_camera_framing_and_orientation() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
			_check_fit(CameraRig.field_points(field), aspect, field, CameraRig.CAM_LONGITUDINAL)
			_check_fit(CameraRig.field_points(field), aspect, field, CameraRig.CAM_TACTICAL)
	for side: float in [-1.0, 1.0]:
		var longitudinal := CameraRig.camera_basis(CameraRig.CAM_LONGITUDINAL, side)
		var tactical := CameraRig.camera_basis(CameraRig.CAM_TACTICAL, side)
		runner.check(longitudinal.z.x * side < -0.6 and absf(longitudinal.z.z) < 0.001, "longitudinal follows attack axis")
		runner.check(tactical.z.y > longitudinal.z.y and absf(tactical.z.z) > 0.2, "distinct high angled tactical frame")
		runner.check(CameraRig.world_stick(longitudinal, Vector2.UP).x * side > 0.99, "longitudinal forward matches visible attacking side")


func test_reference_orbit_and_mobile_poses_and_controls() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		for side: float in [-1.0, 1.0]:
			var actor := Vector3(1, 0, 2)
			var orbit := CameraRig.personal_layout(CameraRig.CAM_ORBIT, actor, side, field)
			var mobile := CameraRig.personal_layout(CameraRig.CAM_MOBILE, actor, side, field)
			var eye_orbit: Vector3 = orbit["position"]
			var eye_mobile: Vector3 = mobile["position"]
			runner.check(eye_mobile.y > eye_orbit.y and absf(eye_mobile.x - actor.x) < absf(eye_orbit.x - actor.x), "mobile closer and steeper")
			var initial_axes: Basis = orbit["basis"]
			for yaw: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
				var layout := CameraRig.personal_layout(CameraRig.CAM_ORBIT, actor, side, field, yaw)
				var axes: Basis = layout["basis"]
				var eye: Vector3 = layout["position"]
				runner.check(is_equal_approx(eye.distance_to(actor), eye_orbit.distance_to(actor)) and axes.is_finite(), "orbit radius fixed without teleporting actor")
				var up := CameraRig.world_stick(axes, Vector2.UP)
				var right := CameraRig.world_stick(axes, Vector2.RIGHT)
				runner.check(absf(up.dot(right)) < 0.001 and is_equal_approx(up.length(), 1.0), "rotated view defines screen direction")
				var delta := axes.transposed() * (actor - eye)
				runner.check(delta.z < 0.0 and absf(delta.y) < -delta.z * tan(deg_to_rad(float(layout["fov"])) * 0.5), "orbit always frames athlete")
			var half := CameraRig.personal_layout(CameraRig.CAM_ORBIT, actor, side, field, PI)
			var half_axes: Basis = half["basis"]
			runner.check(CameraRig.world_stick(half_axes, Vector2.UP).dot(CameraRig.world_stick(initial_axes, Vector2.UP)) < -0.99, "half turn changes view and controls")
			var mobile_turned := CameraRig.personal_layout(CameraRig.CAM_MOBILE, actor, side, field, PI)
			var mobile_axes: Basis = mobile["basis"]
			var turned_axes: Basis = mobile_turned["basis"]
			runner.check(mobile_axes.is_equal_approx(turned_axes), "mobile orientation remains fixed")
	var camera := CameraRig.new()
	camera.turn_orbit(PI * 0.5)
	runner.check(is_equal_approx(camera.orbit_yaw, -PI * 0.5), "look right input turns right")
	camera.turn_orbit(INF)
	runner.check(is_equal_approx(camera.orbit_yaw, -PI * 0.5), "invalid look input ignored")
	camera.free()


func test_reference_touch_look_region_does_not_take_left_stick() -> void:
	var area := Rect2(20, 20, 1240, 680)
	runner.check(TouchControls.look_region(area, Vector2(1000, 190)), "blank upper right can look")
	runner.check(not TouchControls.look_region(area, Vector2(300, 190)), "left side reserved for movement")
	runner.check(not TouchControls.look_region(area, Vector2(1000, 600)), "lower action area not used for look")
	runner.check(not TouchControls.look_region(area, Vector2(1270, 200)), "safe area respected")


func _check_clear_personal_pose(field: int, mode: int, actor: Vector3, side: float, yaw: float) -> void:
	var anchor := CameraRig.safe_personal_anchor(field, actor)
	var layout := CameraRig.personal_layout(mode, anchor, side, field, yaw)
	var requested: Vector3 = layout["position"]
	var allowed := CameraRig.personal_clearance(field, anchor, requested)
	var safe := CameraRig.constrained_personal_layout(layout, anchor, allowed)
	var eye: Vector3 = safe["position"]
	var axes: Basis = safe["basis"]
	var original: Basis = layout["basis"]
	runner.check(CameraRig.personal_safe_point(field, eye) and eye.is_finite() and axes.is_finite(), "camera remains inside safe visual corridor")
	runner.check(allowed >= 0.0 and allowed <= 1.0 and is_equal_approx(eye.y, requested.y), "only horizontal arm retracts")
	runner.check(CameraRig.world_stick(axes, Vector2.UP).dot(CameraRig.world_stick(original, Vector2.UP)) > 0.999, "retraction preserves horizontal controls")
	if allowed < 0.999:
		runner.check(not CameraRig.personal_safe_point(field, anchor.lerp(requested, minf(1.0, allowed + 0.001))), "arm stops at boundary rather than arbitrary point")
	# At the boundary the external views must still see the full athlete.
	if mode != CameraRig.CAM_FIRST_PERSON:
		var tangent := tan(deg_to_rad(float(safe["fov"])) * 0.5)
		for point: Vector3 in [actor, actor + Vector3.UP * CameraRig.PLAYER_HEIGHT]:
			var local := axes.transposed() * (point - eye)
			runner.check(local.z < -0.1 and absf(local.y) <= -local.z * tangent + 0.001 and absf(local.x) <= -local.z * tangent * 4.0 / 3.0 + 0.001, "athlete visible at narrow aspect")


func test_personal_camera_clearance_at_ends_sides_and_rounded_corners() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		var hx := C.field_half_length(field)
		var hz := C.field_half_width(field)
		var actors := [Vector3.ZERO, Vector3(hx - C.PLAYER_R, 0, 0), Vector3(-hx + C.PLAYER_R, 0, 0),
			Vector3(0, 0, hz - C.PLAYER_R), Vector3(0, 0, -hz + C.PLAYER_R)]
		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				var offset := (C.CORNER_R - C.PLAYER_R) / sqrt(2.0)
				var corner := Vector3(sx * (hx - C.CORNER_R + offset), 0, sz * (hz - C.CORNER_R + offset)) if field == C.FIELD_COURT else Vector3(sx * (hx - C.PLAYER_R), 0, sz * (hz - C.PLAYER_R))
				actors.append(corner)
		for actor: Vector3 in actors:
			for side: float in [-1.0, 1.0]:
				for mode: int in [CameraRig.CAM_FIRST_PERSON, CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON, CameraRig.CAM_MOBILE]:
					_check_clear_personal_pose(field, mode, actor, side, 0.0)
				for i in 8:
					_check_clear_personal_pose(field, CameraRig.CAM_ORBIT, actor, side, float(i) * TAU / 8.0)


func test_personal_camera_arm_retracts_immediately_and_extends_smoothly() -> void:
	var retracted := CameraRig.advance_personal_arm(1.0, 0.35, C.TICK)
	runner.check(is_equal_approx(retracted, 0.35), "instant retraction")
	var first := CameraRig.advance_personal_arm(retracted, 1.0, C.TICK)
	runner.check(first > retracted and first < 0.5, "no sudden jump when clearance returns")
	var expanded := first
	for i in 120:
		expanded = CameraRig.advance_personal_arm(expanded, 1.0, C.TICK)
	runner.check(expanded > 0.99 and expanded <= 1.0, "restores full arm")
	runner.check(CameraRig.advance_personal_arm(expanded, 0.15, 0.0) == 0.15, "obstruction overrides recovery even at zero dt")
	runner.check(CameraRig.advance_personal_arm(0.15, 0.9, 0.0, true) == 0.9, "camera switch resets arm")
	runner.check(CameraRig.advance_personal_arm(0.15, 0.9, 0.0) == 0.15, "pause does not extend arm")


func test_personal_camera_center_unchanged_and_scenery_margins() -> void:
	var center := Vector3.ZERO
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		var mode := CameraRig.CAM_ORBIT
		var original := CameraRig.personal_layout(mode, center, 1.0, field)
		var eye: Vector3 = original["position"]
		runner.check(CameraRig.personal_clearance(field, center, eye) == 1.0, "center keeps original view")
		runner.check(CameraRig.constrained_personal_layout(original, center, 1.0) == original, "unobstructed layout unchanged")
	runner.check(CameraRig.personal_safe_point(C.FIELD_STREET, Vector3(0, 3, C.STREET_HZ + 1.4)), "empty sidewalk permitted")
	runner.check(not CameraRig.personal_safe_point(C.FIELD_STREET, Vector3(0, 3, C.STREET_HZ + 2.4)), "house frontage prohibited")
	runner.check(not CameraRig.personal_safe_point(C.FIELD_COURT, Vector3(C.HX - 0.3, 3, C.HZ - 0.3)), "rounded corner respected instead of rectangular clamp")


func test_personal_ball_lens_is_bounded_and_does_not_rotate() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		for side: float in [-1.0, 1.0]:
			for mode: int in [CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON, CameraRig.CAM_ORBIT, CameraRig.CAM_MOBILE]:
				var actor := Vector3.ZERO
				var layout := CameraRig.personal_layout(mode, actor, side, field)
				var axes: Basis = layout["basis"]
				var eye: Vector3 = layout["position"]
				var base := float(layout["fov"])
				var center := eye - axes.z * 4.0
				var edge := center + axes.x * (tan(deg_to_rad(base * 0.5)) * 4.0 * 1.4)
				var wanted := CameraRig.personal_ball_fov(mode, layout, actor, edge, 4.0 / 3.0, field)
				runner.check(wanted > base and wanted <= base + CameraRig.PERSONAL_EXTRA_FOV, "near lateral ball widens lens within cap")
				runner.check(CameraRig.personal_ball_fov(mode, layout, actor, eye + axes.z, 16.0 / 9.0, field) == base, "behind-camera ball does not force zoom")
				runner.check(CameraRig.personal_ball_fov(mode, layout, actor, actor + Vector3(40, 0, 0), 16.0 / 9.0, field) == base, "far ball uses guide instead")
				runner.check(CameraRig.personal_ball_fov(mode, layout, actor, Vector3.INF, 16.0 / 9.0, field) == base, "no ball restores base lens")
				runner.check(layout["basis"] == axes and layout["position"] == eye, "orientation and arm unchanged")
	var first := CameraRig.personal_layout(CameraRig.CAM_FIRST_PERSON, Vector3.ZERO, 1.0)
	runner.check(CameraRig.personal_ball_fov(CameraRig.CAM_FIRST_PERSON, first, Vector3.ZERO, Vector3(0, 2, 2), 1.0, C.FIELD_STREET) == 90.0, "first person remains stable")


func test_personal_lens_smooths_with_asymmetric_rates() -> void:
	var base := 68.0
	var expanded := CameraRig.advance_personal_fov(base, 82.0, base, C.TICK)
	var closing := CameraRig.advance_personal_fov(82.0, base, base, C.TICK)
	runner.check(expanded > base and expanded < 82.0 and expanded - base > 82.0 - closing, "opening faster than closing")
	runner.check(CameraRig.advance_personal_fov(expanded, base, base, 0.0) == expanded, "pause freezes lens")
	var current := 82.0
	for i in 240:
		current = CameraRig.advance_personal_fov(current, base, base, C.TICK)
	runner.check(current >= base and current - base < 0.002, "smooth return")
	runner.check(CameraRig.advance_personal_fov(90.0, 200.0, base, 0.0, true) == 82.0, "reset respects lens cap")


func test_camera_picker_catalog_and_responsive_size() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		for count: int in [0, 1, 2]:
			var modes := CameraRig.modes_for(field, count)
			for id in modes:
				runner.check(not CameraRig.description_for(int(id)).is_empty(), "every selectable view has explanation")
				runner.check(CameraRig.available_mode(field, int(id), count) == id, "menu offers only available modes")
			runner.check(modes.has(CameraRig.CAM_LONGITUDINAL) and modes.has(CameraRig.CAM_TACTICAL), "shared views always selectable")
	for size: Vector2 in [Vector2(640, 360), Vector2(960, 540), Vector2(1280, 720), Vector2(1600, 720)]:
		var area := MatchHud.safe_rect(size, Vector4(10, 4, 10, 4))
		var extent := MatchHud.camera_menu_extent(area)
		runner.check(extent.x <= area.size.x - 16.0 and extent.y <= area.size.y - 16.0 and extent.x <= 760.0 and extent.y <= 620.0, "camera menu fits usable display")


func test_pause_camera_picker_direct_ids_and_cancel() -> void:
	var hud := MatchHud.new()
	hud.root = Control.new()
	hud.add_child(hud.root)
	hud.root.size = Vector2(1280, 720)
	hud._build_pause()
	hud.pause_layer.show()
	var emitted := []
	hud.camera_selected.connect(func(mode): emitted.append(mode))
	var court := CameraRig.modes_for(C.FIELD_COURT, 1)
	hud.show_camera_menu(court, CameraRig.CAM_ORBIT)
	runner.check(hud.camera_menu_open() and not hud.pause_panel.visible and hud.camera_grid.get_child_count() == 8, "court menu contains eight direct choices")
	runner.check(hud.camera_grid.columns == 2 and hud.camera_current.text.ends_with(CameraRig.name_for(CameraRig.CAM_ORBIT)), "current mode identified")
	var orbit := hud.camera_grid.get_child(court.find(CameraRig.CAM_ORBIT)).get_child(0) as Button
	var tactical := hud.camera_grid.get_child(court.find(CameraRig.CAM_TACTICAL)).get_child(0) as Button
	runner.check(orbit.text.begins_with("• "), "active view marked")
	tactical.pressed.emit()
	runner.check(emitted == [CameraRig.CAM_TACTICAL], "button emits persistent sparse ID rather than row index")
	hud._select_camera(CameraRig.CAM_FIRST_PERSON)
	runner.check(emitted.size() == 1, "unavailable choice rejected")
	runner.check(hud.close_camera_menu() and hud.pause_layer.visible and hud.pause_panel.visible and not hud.camera_menu_open(), "back returns to pause without resuming")
	hud._select_camera(CameraRig.CAM_ORBIT)
	runner.check(emitted.size() == 1, "closed menu cannot change camera")
	hud.root.size = Vector2(640, 360)
	hud.show_camera_menu(CameraRig.modes_for(C.FIELD_STREET, 2), CameraRig.CAM_LONGITUDINAL)
	runner.check(hud.camera_grid.columns == 1 and hud.camera_grid.get_child_count() == 6, "small shared screen uses scroll and available modes only")
	hud.close_camera_menu()
	hud.free()


func test_orbital_recenter_short_path_and_manual_priority() -> void:
	var camera := CameraRig.new()
	for initial: float in [PI - 0.01, -PI + 0.01, 1.1, -0.8]:
		camera.orbit_yaw = initial
		camera.request_orbit_recenter()
		runner.check(camera.orbit_recentering and is_equal_approx(camera.orbit_yaw, initial), "request does not jump orientation")
		camera.advance_orbit_recenter(0.0)
		runner.check(is_equal_approx(camera.orbit_yaw, initial), "pause preserves orientation")
		var last := absf(camera.orbit_yaw)
		for i in 60:
			camera.advance_orbit_recenter(C.TICK)
			runner.check(absf(camera.orbit_yaw) <= last + 0.0001 and last - absf(camera.orbit_yaw) <= CameraRig.ORBIT_RECENTER_SPEED * C.TICK + 0.0001, "short path with bounded angular speed")
			last = absf(camera.orbit_yaw)
		runner.check(camera.orbit_yaw == 0.0 and not camera.orbit_recentering, "reaches attack orientation and stops")
		for side: float in [-1.0, 1.0]:
			var layout := CameraRig.personal_layout(CameraRig.CAM_ORBIT, Vector3.ZERO, side, C.FIELD_STREET, camera.orbit_yaw)
			var axes: Basis = layout["basis"]
			runner.check(CameraRig.world_stick(axes, Vector2.UP).x * side > 0.99, "recenter returns to own team's attack direction")
	camera.orbit_yaw = 1.0
	camera.request_orbit_recenter()
	camera.advance_orbit_recenter(C.TICK)
	var before := camera.orbit_yaw
	camera.turn_orbit(-0.1)
	runner.check(not camera.orbit_recentering and camera.orbit_yaw > before, "manual turn cancels reset")
	var manual := camera.orbit_yaw
	camera.advance_orbit_recenter(1.0)
	runner.check(camera.orbit_yaw == manual, "manual orientation persists")
	camera.free()


func test_orbit_recenter_gesture_hysteresis_and_taps() -> void:
	runner.check(not CameraRig.orbit_recenter_held(Vector2(0.9, 0.9), false), "diagonal rotation not reset")
	runner.check(not CameraRig.orbit_recenter_held(Vector2(0.1, 0.7), false), "stick drift cannot reset")
	runner.check(CameraRig.orbit_recenter_held(Vector2(0.1, 0.9), false), "deliberate down movement resets")
	runner.check(CameraRig.orbit_recenter_held(Vector2(0.1, 0.6), true), "hold hysteresis")
	runner.check(not CameraRig.orbit_recenter_held(Vector2(0.0, 0.3), true), "release rearms")
	runner.check(not CameraRig.orbit_recenter_held(Vector2.INF, true), "invalid input ignored")
	runner.check(TouchControls.valid_look_tap(100, 200, 5.0), "short stationary tap")
	runner.check(not TouchControls.valid_look_tap(100, 450, 0.0) and not TouchControls.valid_look_tap(100, 200, 25.0), "long hold or drag not tap")
	runner.check(not TouchControls.valid_look_tap(-1, 200, 0.0), "no prior press")
	var at := Vector2(800, 200)
	runner.check(TouchControls.paired_look_tap(100, at, 340, at + Vector2(12, 4)), "close quick taps")
	runner.check(not TouchControls.paired_look_tap(100, at, 500, at), "slow taps not double")
	runner.check(not TouchControls.paired_look_tap(100, at, 200, at + Vector2(80, 0)), "distant taps not double")
	var pad := TouchControls.new()
	pad.size = Vector2(1280, 720)
	var resets := []
	pad.camera_recenter.connect(func(): resets.append(true))
	pad.set_camera_look(true)
	pad.look_press_ms = 100
	pad._finish_look_tap(at, 150)
	runner.check(resets.is_empty(), "single tap does not recenter")
	pad.look_press_ms = 230
	pad._finish_look_tap(at, 280)
	runner.check(resets.size() == 1 and pad.last_look_tap_ms == -1, "double tap emits once and clears")
	pad.look_press_ms = 400
	pad._finish_look_tap(at, 450)
	pad.set_camera_look(false)
	pad.set_camera_look(true)
	pad.look_press_ms = 500
	pad._finish_look_tap(at, 550)
	runner.check(resets.size() == 1, "interruption clears prior tap")
	pad.look_press_ms = 580
	pad._finish_look_tap(at, 630, true)
	runner.check(resets.size() == 1 and pad.last_look_tap_ms == -1, "canceled touch clears gesture")
	pad.free()


func test_personal_transfer_smooths_nearby_switch_and_cuts_distant_switch() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		var near := Vector3(0.85, 0, 0.35)
		var distant := Vector3(8.0, 0, 0)
		for side: float in [-1.0, 1.0]:
			for mode: int in [CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON, CameraRig.CAM_ORBIT, CameraRig.CAM_MOBILE]:
				var previous := Vector3.ZERO
				var follow := CameraRig.personal_follow_layout(field, mode, previous, near, side, 0.0, 16.0 / 9.0, 1.0, C.TICK, false, true)
				var anchor: Vector3 = follow["anchor"]
				var layout: Dictionary = follow["layout"]
				runner.check(not follow["cut"] and anchor.distance_to(near) > 0.01 and anchor.distance_to(near) < previous.distance_to(near), "nearby transfer moves partway rather than snapping")
				runner.check(CameraRig.personal_actor_fits(layout, near, 16.0 / 9.0), "new subject visible")
				var axes: Basis = layout["basis"]
				var original := CameraRig.personal_layout(mode, Vector3.ZERO, side, field)
				var original_axes: Basis = original["basis"]
				runner.check(CameraRig.world_stick(axes, Vector2.UP).dot(CameraRig.world_stick(original_axes, Vector2.UP)) > 0.999, "subject transfer leaves horizontal controls unchanged")
				for i in 45:
					follow = CameraRig.personal_follow_layout(field, mode, anchor, near, side, 0.0, 16.0 / 9.0, float(follow["arm"]), C.TICK, false, false)
					anchor = follow["anchor"]
				runner.check(anchor.distance_to(near) < 0.002, "translation converges on current athlete")
				var far := CameraRig.personal_follow_layout(field, mode, anchor, distant, side, 0.0, 16.0 / 9.0, 1.0, C.TICK, false, true)
				runner.check(far["cut"] and far["anchor"] == distant, "distant switch immediately frames correct player")
				var paused := CameraRig.personal_follow_layout(field, mode, Vector3.ZERO, near, side, 0.0, 16.0 / 9.0, 1.0, 0.0, false, true)
				runner.check(paused["cut"] and paused["anchor"] == near, "paused switch cannot leave old subject")
		var first := CameraRig.personal_follow_layout(field, CameraRig.CAM_FIRST_PERSON, Vector3.ZERO, near, 1.0, 0.0, 16.0 / 9.0, 1.0, C.TICK, false, true)
		runner.check(first["cut"] and first["anchor"] == near, "first person remains attached to actual eyes")
		var reset := CameraRig.personal_follow_layout(field, CameraRig.CAM_ORBIT, Vector3.ZERO, near, 1.0, 0.0, 16.0 / 9.0, 1.0, C.TICK, true, true)
		runner.check(reset["cut"] and reset["anchor"] == near, "explicit camera change remains immediate")


func test_personal_transfer_near_boundaries_keeps_new_player_visible() -> void:
	for field: int in [C.FIELD_STREET, C.FIELD_COURT]:
		var hx := C.field_half_length(field)
		var hz := C.field_half_width(field)
		for side: float in [-1.0, 1.0]:
			var actor := Vector3(side * (hx - C.PLAYER_R), 0, 0)
			var previous := actor - Vector3(side * 2.2, 0, 0)
			for mode: int in [CameraRig.CAM_SECOND_PERSON, CameraRig.CAM_THIRD_PERSON, CameraRig.CAM_ORBIT, CameraRig.CAM_MOBILE]:
				for yaw: float in [0.0, PI / 2.0, PI, -PI / 2.0]:
					var follow := CameraRig.personal_follow_layout(field, mode, previous, actor, side, yaw, 4.0 / 3.0, 1.0, C.TICK, false, true)
					var layout: Dictionary = follow["layout"]
					var eye: Vector3 = layout["position"]
					var anchor: Vector3 = follow["anchor"]
					runner.check(CameraRig.personal_safe_point(field, eye), "new lens remains inside safe camera region")
					runner.check(CameraRig.personal_actor_fits(layout, actor, 4.0 / 3.0), "new player fits even with shortened arm")
					runner.check(anchor.distance_to(actor) <= (1.15 if field == C.FIELD_STREET else 1.6) + 0.001, "maximum lag bounded")
			var lateral := Vector3(0, 0, side * (hz - C.PLAYER_R))
			var cross := CameraRig.personal_follow_layout(field, CameraRig.CAM_ORBIT, lateral - Vector3(0, 0, side * 2.0), lateral, side, PI / 2.0, 4.0 / 3.0, 1.0, C.TICK, false, true)
			var cross_layout: Dictionary = cross["layout"]
			runner.check(CameraRig.personal_safe_point(field, cross_layout["position"]) and CameraRig.personal_actor_fits(cross_layout, lateral, 4.0 / 3.0), "lateral boundary transfer remains safe")


func test_traffic_district_camera_includes_junctions_and_rear_houses() -> void:
	var points := CameraRig.traffic_district_points()
	for point in CameraRig.field_points(C.FIELD_STREET, true):
		runner.check(points.has(point), "full original car and retreat envelope preserved")
	runner.check(points.has(Vector3(-29.0, 5.0, -35.0)) and points.has(Vector3(29.0, 5.0, -35.0)), "first rear block framed")
	for aspect: float in [4.0 / 3.0, 16.0 / 9.0, 20.0 / 9.0]:
		_check_fit(points, aspect, C.FIELD_STREET, CameraRig.CAM_TACTICAL)
