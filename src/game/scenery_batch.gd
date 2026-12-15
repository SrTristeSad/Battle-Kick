class_name SceneryBatch
extends RefCounted
## One draw group for repeated, static decoration. No collision or game logic.

var transforms: Array[Transform3D] = []
var colors: Array[Color] = []


func add_piece(at: Vector3, size: Vector3, color: Color, yaw: float = 0.0) -> void:
	transforms.append(Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(size), at))
	colors.append(color)


func attach(parent: Node3D, id: String, source: Mesh = null, original_material: Material = null, casts_shadow: bool = false) -> MultiMeshInstance3D:
	if transforms.is_empty():
		return null
	var mesh := source if source != null else BoxMesh.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = original_material == null
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var bounds := AABB()
	for i in transforms.size():
		mm.set_instance_transform(i, transforms[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
		var piece := transforms[i] * mesh.get_aabb()
		bounds = piece if i == 0 else bounds.merge(piece)
	mm.custom_aabb = bounds
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.roughness = 0.93
	var view := MultiMeshInstance3D.new()
	view.name = id
	view.multimesh = mm
	# CPU-side aggregate of exactly the transforms sent to RenderingServer.
	# The headless dummy backend does not implement per-instance readback.
	view.set_meta("scenery_bounds", bounds)
	view.material_override = original_material if original_material != null else material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if casts_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)
	return view
