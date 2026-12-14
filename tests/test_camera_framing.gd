extends RefCounted
var runner


func _check_fit(points: PackedVector3Array, aspect: float, field: int, mode: int) -> void:
	var layout := CameraRig.fit_layout(points, aspect, field, mode)
	var center: Vector3 = layout["center"]
	var axes: Basis = layout["basis"]
	var height: float = layout["size"]
	for point in points:
		var delta := point - center
		runner.check(absf(axes.x.dot(delta)) <= height * aspect * CameraRig.SAFE_WIDTH * 0.5 + 0.001, "point inside horizontal safe area")
		runner.check(absf(axes.y.dot(delta)) <= height * CameraRig.SAFE_HEIGHT * 0.5 + 0.001, "point inside vertical safe area")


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
	runner.check(float(b["size"]) > float(a["size"]), "traffic expands view")
	_check_fit(traffic, 16.0 / 9.0, C.FIELD_STREET, CameraRig.CAM_BROADCAST)


func test_action_frame_includes_ball_and_remote_human() -> void:
	var points := PackedVector3Array([Vector3(-18, 3.5, 5), Vector3(-20, 0, 4), Vector3(12, 2.2, -8)])
	_check_fit(points, 16.0 / 9.0, C.FIELD_COURT, CameraRig.CAM_BROADCAST)
