extends RefCounted
var runner


func test_street_groups_are_bounded_deterministic_and_casual() -> void:
	var teams := TeamFactory.quick_pair(966)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var normal := SpectatorBatch.street_entries(teams[0], teams[1], C.STREET_HZ, false, surface)
		var low := SpectatorBatch.street_entries(teams[0], teams[1], C.STREET_HZ, true, surface)
		runner.check(normal.size() == SpectatorBatch.STREET_BUDGET and low.size() == SpectatorBatch.STREET_LOW_BUDGET, "bounded graphics budgets")
		runner.check(normal == SpectatorBatch.street_entries(teams[0], teams[1], C.STREET_HZ, false, surface), "independent seeded presentation")
		var groups := {}
		for row in normal:
			var pos: Vector3 = row["position"]
			groups[int(row["team"])] = true
			runner.check(pos.z < -C.TRAFFIC_CLEAR_RADIUS and absf(pos.x) < C.STREET_HX, "outside traffic retreat and alongside the pitch")
			runner.check(float(row["skin"]) >= 0.0 and float(row["skin"]) <= 1.0, "normalized custom data")
		runner.check(groups.size() == 3, "both teams and neutral neighbors")
		var low_groups := {}
		for row in low:
			low_groups[int(row["team"])] = true
		runner.check(low_groups.size() == 3, "light profile still represents both teams")


func test_spectator_mesh_regions_and_quality_budget() -> void:
	for standing in [true, false]:
		var high := SpectatorBatch.geometry(standing, false)
		var low := SpectatorBatch.geometry(standing, true)
		runner.check(high != null and high.get_surface_count() == 1 and low.get_surface_count() == 1, "one surface per mesh")
		var arrays := high.surface_get_arrays(0)
		var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var regions := {}
		for v in uv:
			regions[int(v.x)] = true
		runner.check(regions.size() == 9, "all body and arm regions")
		runner.check(low.surface_get_array_len(0) < high.surface_get_array_len(0), "light profile reduces geometry")
		runner.check(SpectatorBatch.geometry(standing, false) == high, "mesh reused")


func test_street_spectators_keep_expanded_bounds_outside_traffic() -> void:
	var teams := TeamFactory.quick_pair(967)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var arena := ArenaView.new()
		arena.build(teams[0], teams[1], true, C.FIELD_STREET, surface)
		var view := arena.street_identity.get_node_or_null("NeighborhoodSpectators") as MultiMeshInstance3D
		runner.check(view != null and arena.street_spectators == SpectatorBatch.STREET_BUDGET, "actual street crowd")
		if view != null:
			var bounds: AABB = view.get_meta("scenery_bounds")
			runner.check(bounds.size.length_squared() > 0.0 and bounds.end.z < -C.TRAFFIC_CLEAR_RADIUS, "all animated geometry outside retreat zone")
			runner.check(view.multimesh.custom_aabb == bounds and bool(view.get_meta("standing")), "standing mesh and explicit culling bounds")
			runner.check(view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "no spectator shadows")
		runner.check(arena.goal_markers.size() == 4 and arena.nets.is_empty(), "street rules unchanged")
		arena.free()


func test_court_sections_react_independently_and_pause() -> void:
	var teams := TeamFactory.quick_pair(968)
	var arena := ArenaView.new()
	arena.build(teams[0], teams[1], true, C.FIELD_COURT)
	var view := arena.court_identity.get_node_or_null("ArenaSpectators") as MultiMeshInstance3D
	runner.check(view != null and not bool(view.get_meta("standing")), "seated court audience")
	if view != null:
		var entries: Array = view.get_meta("spectators")
		var groups := {}
		for row in entries:
			groups[int(row["team"])] = true
		runner.check(groups.has(0) and groups.has(1), "two supporter sections")
	arena.cheer(1.0, 0)
	runner.check(arena.crowd_reactions.x == 1.0 and arena.crowd_reactions.y <= 0.16, "scoring supporters react")
	arena.cheer(1.0, 1)
	runner.check(arena.crowd_reactions.y == 1.0 and arena.crowd_reactions.x <= 0.16, "other goal reverses reaction")
	arena._process(0.2)
	var before := arena.crowd_reactions
	var clock := arena.crowd_time
	runner.check(before.y < 1.0 and clock > 0.0, "reaction decays")
	arena.set_crowd_context(true, false)
	arena._process(0.5)
	runner.check(arena.crowd_reactions == before and arena.crowd_time == clock, "pause freezes crowd clock")
	arena.set_crowd_context(false, true)
	arena._process(0.1)
	runner.check(arena.crowd_time > clock and arena.crowd_mat.get_shader_parameter("traffic") == 1.0, "traffic calms animation")
	arena.set_crowd_context(false, false)
	runner.check(arena.crowd_mat.get_shader_parameter("traffic") == 0.0, "normal animation resumes")
	arena.free()
