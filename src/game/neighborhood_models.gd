class_name NeighborhoodModels
extends RefCounted
## Reuses licensed original meshes, grounding and uniformly sizing each import.

const ROOT := "res://assets/neighborhood/"
const HOUSES := ["1Story_GableRoof_Mat.obj", "1Story_Mat.obj", "1Story_Sign_Mat.obj", "2Story_GableRoof_Mat.obj", "2Story_Balcony_Mat.obj"]
const CARS := ["sedan.glb", "hatchback-sports.glb", "truck.glb"]
const PROPS := ["BrickWall_1.gltf", "StreetLight.gltf", "TrashContainer.gltf", "MetalFence.gltf"]

# Painted plaster and clay tiles: a warmer neighborhood palette, applied
# only to the corresponding imported wall/roof materials.
const HOUSE_PAINT := [Color("d8b87e"), Color("8bb9aa"), Color("d19a83"), Color("92a9c3"), Color("e2d2b6"), Color("aeb583")]
const ROOF_PAINT := [Color("9e533e"), Color("b06d4b"), Color("815043")]
static var _house_materials := {}
const MAX_HOUSE_MATERIALS := 64


static func paint_region(material_name: String, surface_name: String = "") -> String:
	for label: String in [material_name.to_lower(), surface_name.to_lower()]:
		if label.begins_with("roofbricks"):
			return "roof"
		if label.begins_with("main"):
			return "wall"
		if label.begins_with("bricks"):
			return "brick"
		if label.begins_with("white"):
			return "trim"
	return ""


static func _paint_region_for(material: BaseMaterial3D, surface: String) -> String:
	var region := paint_region(material.resource_name, surface)
	if region != "":
		return region
	# OBJ importers may omit names. The original MTL files use these exact
	# distinct diffuse colors. Match narrowly in either color convention.
	var reference := {
		"wall": Color(0.092037, 0.171223, 0.143844),
		"brick": Color(0.132106, 0.247575, 0.209801),
		"roof": Color(0.041016, 0.069200, 0.067501),
		"trim": Color(0.467263, 0.467263, 0.467263),
	}
	var best := 0.009
	for key in reference:
		var color: Color = reference[key]
		for sample: Color in [color, color.linear_to_srgb()]:
			var d := Vector3(sample.r - material.albedo_color.r, sample.g - material.albedo_color.g, sample.b - material.albedo_color.b).length()
			if d < best:
				best = d
				region = key
	return region


static func _paint_material(source: BaseMaterial3D, region: String, palette: int) -> BaseMaterial3D:
	var key := "%d:%s:%d" % [source.get_instance_id(), region, palette]
	if not _house_materials.has(key):
		var material := source.duplicate() as BaseMaterial3D
		var plaster: Color = HOUSE_PAINT[palette]
		match region:
			"wall": material.albedo_color = plaster
			"brick": material.albedo_color = plaster.darkened(0.22)
			"roof": material.albedo_color = ROOF_PAINT[palette % ROOF_PAINT.size()]
			"trim": material.albedo_color = Color("e8dfce")
		material.roughness = 0.94
		Looks.remember_resource(_house_materials, key, material, MAX_HOUSE_MATERIALS)
	var cached := _house_materials[key] as BaseMaterial3D
	Looks.remember_resource(_house_materials, key, cached, MAX_HOUSE_MATERIALS)
	return cached


static func repaint_house(node: Node3D, palette_index: int) -> int:
	var palette := posmod(palette_index, HOUSE_PAINT.size())
	var painted := 0
	if node is MeshInstance3D:
		var instance := node as MeshInstance3D
		if instance.mesh != null:
			for s in instance.mesh.get_surface_count():
				var original := instance.get_active_material(s) as BaseMaterial3D
				if original == null:
					continue
				var surface: String = (instance.mesh as ArrayMesh).surface_get_name(s) if instance.mesh is ArrayMesh else ""
				var region := _paint_region_for(original, surface)
				if region == "":
					continue
				instance.set_surface_override_material(s, _paint_material(original, region, palette))
				painted += 1
	for child in node.get_children():
		if child is Node3D:
			painted += repaint_house(child, palette)
	return painted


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


# Imported background geometry can have many surfaces. Keep it visible
# but exclude it from the directional shadow pass; the distant district
# uses unshadowed batches as well.
static func disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		disable_shadows(child)
