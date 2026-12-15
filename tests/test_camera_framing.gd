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
