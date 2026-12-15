class_name TrafficCar
extends Node3D
## Original Kenney Car Kit vehicle, animated by the deterministic traffic phase.

var model: Node3D
var wheels: Array[Node3D] = []
var last_x := 0.0
var moving := false
var wheel_angle := 0.0


func build(model_index: int = 0) -> void:
	name = "PassingCar"
	model = NeighborhoodModels.car(model_index, 4.0)
	if model != null:
		model.name = "VehicleModel"
		# Kenney front faces +Z; traffic simulation uses +X.
		model.rotation.y = PI * 0.5
		add_child(model)
		_find_wheels(model)
	hide()


func _find_wheels(node: Node3D) -> void:
	if String(node.name).to_lower().begins_with("wheel"):
		wheels.append(node)
	for child in node.get_children():
		if child is Node3D:
			_find_wheels(child)


func present(active: bool, at_x: float, direction: float, lane_z: float = 0.0) -> void:
	visible = active
	if not active:
		moving = false
		return
	if moving:
		# Wheel radius ~0.47 m after fitting the model to a four metre car.
		wheel_angle += absf(at_x - last_x) / 0.47
	else:
		wheel_angle = 0.0
	position = Vector3(at_x, 0.02, lane_z)
	rotation.y = 0.0 if direction > 0.0 else PI
	for wheel in wheels:
		wheel.rotation.x = wheel_angle
	last_x = at_x
	moving = true
