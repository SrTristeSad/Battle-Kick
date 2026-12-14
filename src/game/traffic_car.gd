class_name TrafficCar
extends Node3D
## Original low-poly compact car. Pure presentation; the match sim controls motion.

func build() -> void:
	name = "PassingCar"
	var paint := Looks.mat(Color("447c87"), 0.45)
	var dark := Looks.mat(Color("222a30"), 0.95)
	var glass := Looks.mat(Color("41596a"), 0.28)
	var trim := Looks.mat(Color("a4a8a9"), 0.55)
	var rubber := Looks.mat(Color("171c20"), 1.0)
	_box(Vector3(4.05, 0.62, 1.72), Vector3(0, 0.64, 0), paint)
	_box(Vector3(1.95, 0.58, 1.51), Vector3(-0.22, 1.19, 0), glass)
	_box(Vector3(1.62, 0.12, 1.55), Vector3(-0.23, 1.54, 0), paint)
	for x: float in [-1.13, 0.69]:
		_box(Vector3(0.12, 0.58, 1.54), Vector3(x, 1.18, 0), paint)
	for z: float in [-0.77, 0.77]:
		_box(Vector3(0.10, 0.55, 0.07), Vector3(-0.22, 1.19, z), paint)
		_box(Vector3(0.25, 0.13, 0.18), Vector3(0.75, 1.07, z * 1.25), dark)
		for x: float in [-1.26, 1.26]:
			var wheel := CylinderMesh.new()
			wheel.top_radius = 0.37
			wheel.bottom_radius = 0.37
			wheel.height = 0.24
			wheel.radial_segments = 14
			var tire := _mesh(wheel, Vector3(x, 0.37, z * 1.10), rubber)
			tire.rotation.x = PI * 0.5
			var hub := CylinderMesh.new()
			hub.top_radius = 0.19
			hub.bottom_radius = 0.19
			hub.height = 0.04
			hub.radial_segments = 10
			var cap := _mesh(hub, Vector3(x, 0.37, z * 1.27), trim)
			cap.rotation.x = PI * 0.5
	_box(Vector3(0.20, 0.18, 1.76), Vector3(2.03, 0.46, 0), dark)
	_box(Vector3(0.20, 0.18, 1.76), Vector3(-2.03, 0.46, 0), dark)
	var light := Looks.unshaded(Color("fff0bc"))
	var tail := Looks.unshaded(Color("e04438"))
	for side: float in [-1.0, 1.0]:
		_box(Vector3(0.045, 0.20, 0.37), Vector3(2.04, 0.79, side * 0.59), light)
		_box(Vector3(0.045, 0.19, 0.30), Vector3(-2.04, 0.79, side * 0.62), tail)
	_box(Vector3(0.045, 0.17, 0.42), Vector3(-2.06, 0.62, 0), Looks.mat(Color("e6e7df")))
	hide()


func _mesh(mesh: Mesh, at: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	add_child(node)
	return node


func _box(size: Vector3, at: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_mesh(mesh, at, material)
