extends RefCounted
var runner


func test_fut_fight_surface_and_front_wall() -> void:
	var pair := TeamFactory.quick_pair(129)
	var arena := ArenaView.new()
	arena.build(pair[0], pair[1], true, C.FIELD_COURT)
	runner.check(arena.court_trim != null and arena.court_trim.get_child_count() >= 5, "court visual structure")
	runner.check(arena.nets.size() == 2, "original regulation goals preserved")
	runner.check(not arena.front_wall_sections.is_empty(), "camera-facing wall sections identified")
	for wall in arena.front_wall_sections:
		var shape := wall.mesh as BoxMesh
		runner.check(shape != null and shape.size.y <= ArenaView.FRONT_WALL_H + 0.001, "front wall cannot mask feet at normal distance")
	var pitch := arena.get_node("CourtSurface") as MeshInstance3D
	var mat := pitch.material_override as ShaderMaterial
	runner.check(mat.get_shader_parameter("court_main").is_equal_approx(ArenaView.COURT_BLUE), "court palette configured")
	runner.check(mat.get_shader_parameter("corner_radius") == C.CORNER_R, "paint boundary matches rounded court")
	arena.free()


func test_gozinho_new_detail_preserves_open_road() -> void:
	var pair := TeamFactory.quick_pair(129)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var arena := ArenaView.new()
		arena.build(pair[0], pair[1], true, C.FIELD_STREET, surface)
		runner.check(arena.surface_detail != null and arena.court_trim == null, "street has independent detail")
		runner.check(arena.goal_markers.size() == 4 and arena.nets.is_empty(), "only improvised goals")
		for child in arena.surface_detail.get_children():
			runner.check(not child is CollisionObject3D, "detail is decorative only")
			if child is MeshInstance3D:
				var box := NeighborhoodModels.bounds(child)
				runner.check(box.position.z >= C.STREET_HZ or box.end.z <= -C.STREET_HZ, "ground detail outside playing road")
			elif child is Label3D:
				runner.check(absf(child.position.x) > C.STREET_HX, "road warning beyond goal")
		arena.free()
