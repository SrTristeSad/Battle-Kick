extends RefCounted
var runner

func test_street_arena_geometry_and_materials() -> void:
	var pair := TeamFactory.quick_pair(42)
	var arena := ArenaView.new()
	arena.build(pair[0], pair[1], true)
	runner.check(arena.street, "street court selected")
	runner.check(arena.near_stand != null, "near fence camera layer exists")
	runner.check(arena.nets.size() == 2, "two original goal nets")
	var floor := arena.get_node_or_null("CourtSurface") as MeshInstance3D
	runner.check(floor != null, "court surface exists")
	if floor != null:
		var plane := floor.mesh as PlaneMesh
		runner.check(is_equal_approx(plane.size.y, C.HZ * 2.0 + 0.4), "court width unchanged")
		runner.check(is_equal_approx(plane.size.x, C.HX * 2.0 + C.GOAL_DEPTH * 2.0 + 0.4), "court length unchanged")
		runner.check((floor.material_override as ShaderMaterial).get_shader_parameter("street") == true, "concrete shader selected")
	runner.check(arena.fence_mat != null and arena.city_mat != null, "urban shader materials created")
	var fence_count := 0
	for child in arena.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).material_override == arena.fence_mat:
			fence_count += 1
	for child in arena.near_stand.get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).material_override == arena.fence_mat:
			fence_count += 1
	runner.check(fence_count == 36, "all 36 fence segments exist")
	runner.check(arena.get_node_or_null("MuralWall") != null, "original mural wall exists")
	arena.free()
