class_name NeighborhoodModels
extends RefCounted
## Reuses licensed original meshes, grounding and uniformly sizing each import.

const ROOT := "res://assets/neighborhood/"
const HOUSES := ["1Story_GableRoof_Mat.obj", "1Story_Mat.obj", "1Story_Sign_Mat.obj", "2Story_GableRoof_Mat.obj", "2Story_Balcony_Mat.obj"]
const CARS := ["sedan.glb", "hatchback-sports.glb", "truck.glb"]
const PROPS := ["BrickWall_1.gltf", "StreetLight.gltf", "TrashContainer.gltf", "MetalFence.gltf"]


static func _collect_bounds(node: Node3D, parent_transform: Transform3D, output: Array[AABB]) -> void:
	var current := parent_transform * node.transform
	if node is MeshInstance3D and node.mesh != null:
		output.append(current * node.get_aabb())
	for child in node.get_children():
		if child is Node3D:
			_collect_bounds(child, current, output)


static func bounds(node: Node3D) -> AABB:
	var pieces: Array[AABB] = []
	_collect_bounds(node, Transform3D.IDENTITY, pieces)
	if pieces.is_empty():
		return AABB()
	var result := pieces[0]
	for i in range(1, pieces.size()):
		result = result.merge(pieces[i])
	return result


static func instantiate(path: String, target: float, axis: int) -> Node3D:
	var resource := load(ROOT + path)
	var raw: Node3D
	if resource is PackedScene:
		raw = resource.instantiate() as Node3D
	elif resource is Mesh:
		var mesh := MeshInstance3D.new()
		mesh.mesh = resource
		raw = mesh
	if raw == null:
		push_error("Neighborhood model could not be loaded: " + path)
		return null
	var box := bounds(raw)
	if box.size[axis] <= 0.00001:
		raw.free()
		push_error("Neighborhood model has empty bounds: " + path)
		return null
	var factor := target / box.size[axis]
	var center := box.get_center()
	var origin := Vector3(center.x, box.position.y, center.z)
	var holder := Node3D.new()
	holder.set_meta("source_model", path)
	var pivot := Node3D.new()
	pivot.scale = Vector3.ONE * factor
	pivot.position = -origin * factor
	holder.add_child(pivot)
	pivot.add_child(raw)
	return holder


static func house(index: int, width: float) -> Node3D:
	return instantiate("buildings/" + HOUSES[posmod(index, HOUSES.size())], width, 0)


static func car(index: int, length: float = 4.0) -> Node3D:
	return instantiate("cars/" + CARS[posmod(index, CARS.size())], length, 2)


static func prop(index: int, size: float, axis: int) -> Node3D:
	return instantiate("props/" + PROPS[posmod(index, PROPS.size())], size, axis)
