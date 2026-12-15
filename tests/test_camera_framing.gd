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
	runner.check(CameraRig.names_for(C.FIELD_STREET).size() == 7 and CameraRig.names_for(C.FIELD_COURT).size() == 4, "separate lists")
	for mode: int in [4, 5, 6]:
		runner.check(CameraRig.available_mode(C.FIELD_STREET, mode, 1) == mode, "single player can choose each personal view")
		runner.check(CameraRig.available_mode(C.FIELD_STREET, mode, 2) == 0 and CameraRig.available_mode(C.FIELD_STREET, mode, 0) == 0, "shared play and CPU use wide camera")
		runner.check(CameraRig.available_mode(C.FIELD_COURT, mode, 1) == 3, "court retains old camera range")
	runner.check(CameraRig.next_mode(C.FIELD_STREET, 3, 1) == 4 and CameraRig.next_mode(C.FIELD_STREET, 6, 1) == 0, "street cycle includes all seven")
	runner.check(CameraRig.next_mode(C.FIELD_STREET, 3, 2) == 0 and CameraRig.next_mode(C.FIELD_COURT, 3, 1) == 0, "shared and court cycle excludes personal views")


func test_personal_camera_ball_behind_uses_correct_edge_direction() -> void:
	var area := Rect2(0, 0, 1280, 720)
	var left := PlayGuide.behind_indicator(area, Vector3(-3, -1, 5))
	var right := PlayGuide.behind_indicator(area, Vector3(3, -1, 5))
	var back := PlayGuide.behind_indicator(area, Vector3(0, 0, 5))
	runner.check(left["dir"].x < 0.0 and right["dir"].x > 0.0 and back["dir"].y > 0.99, "no mirrored arrow for behind-camera ball")
