extends RefCounted
var runner


func _bounds_outside_field(batch: MultiMeshInstance3D, half_width: float) -> bool:
	if batch == null:
		return false
	# All these batches are confined to a single side. An aggregate AABB
	# outside the field proves every uploaded piece is outside the field.
	if not batch.has_meta("scenery_bounds"):
		return false
	var box: AABB = batch.get_meta("scenery_bounds")
	if box.size.length_squared() <= 0.001:
		return false
	return box.end.z <= -half_width or box.position.z >= half_width


func test_scenery_batch_keeps_instance_geometry_and_color() -> void:
	var parent := Node3D.new()
	var batch := SceneryBatch.new()
	batch.add_piece(Vector3(1, 2, -8), Vector3(2, 1, 0.5), Color.RED)
	batch.add_piece(Vector3(2, 1, -10), Vector3.ONE, Color.BLUE)
	var view := batch.attach(parent, "TestDecor")
	runner.check(view != null and view.multimesh.instance_count == 2, "two pieces in one multimesh")
	runner.check(view.multimesh.use_colors and batch.colors[0] == Color.RED and batch.colors[1] == Color.BLUE, "source instance paints retained")
	if DisplayServer.get_name() != "headless":
		runner.check(view.multimesh.get_instance_color(0).is_equal_approx(Color.RED), "renderer instance paint retained")
		runner.check(view.multimesh.get_instance_transform(0).origin.is_equal_approx(batch.transforms[0].origin), "renderer transform retained")
	runner.check(_bounds_outside_field(view, 5.0), "batch respects road")
	var expected := (batch.transforms[0] * view.multimesh.mesh.get_aabb()).merge(batch.transforms[1] * view.multimesh.mesh.get_aabb())
	runner.check(view.multimesh.custom_aabb == expected and view.get_meta("scenery_bounds") == expected, "uploaded geometry and culling bounds agree")
	# Deliberately crossing into the field must still fail the guard.
	var bad := SceneryBatch.new()
	bad.add_piece(Vector3(0, 1, -5), Vector3(1, 1, 2), Color.WHITE)
	runner.check(not _bounds_outside_field(bad.attach(parent, "Crossing"), 5.0), "boundary violations still detected")
	parent.free()


func test_neighborhood_paint_preserves_original_mesh_and_material() -> void:
	runner.check(NeighborhoodModels.paint_region("Main") == "wall" and NeighborhoodModels.paint_region("RoofBricks") == "roof", "identify original MTL regions")
	runner.check(NeighborhoodModels.paint_region("Glass") == "", "windows untouched")
	var house := NeighborhoodModels.house(0, 6.5)
	var original := NeighborhoodModels.house(0, 6.5)
	runner.check(house != null and original != null, "licensed house loaded")
	if house != null and original != null:
		var old_bounds := NeighborhoodModels.bounds(house)
		var count := NeighborhoodModels.repaint_house(house, 2)
		runner.check(count > 0, "real imported house surfaces recolored")
		runner.check(NeighborhoodModels.bounds(house) == old_bounds, "facade paint does not modify geometry")
		var mesh := house.get_child(0).get_child(0) as MeshInstance3D
		var untouched := original.get_child(0).get_child(0) as MeshInstance3D
		if mesh != null and untouched != null:
			runner.check(mesh.mesh == untouched.mesh, "source geometry shared")
			var changed := false
			for s in mesh.mesh.get_surface_count():
				if mesh.get_surface_override_material(s) != null:
					changed = true
					runner.check(untouched.get_surface_override_material(s) == null, "original house has no override")
			runner.check(changed, "override only on selected instance")
		house.free()
		original.free()


func test_gozinho_identity_preserves_two_lane_street_and_improvised_goals() -> void:
	var pair := TeamFactory.quick_pair(502)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var arena := ArenaView.new()
		arena.build(pair[0], pair[1], true, C.FIELD_STREET, surface)
		runner.check(arena.street_identity != null and arena.court_identity == null, "street identity only")
		runner.check(arena.street_painted_surfaces > 0, "paint palette applied to real houses")
		runner.check(arena.street_identity.get_node_or_null("ShopSign_0") is Label3D, "Portuguese shop sign")
		var architecture := arena.street_identity.get_node_or_null("StreetArchitecture") as MultiMeshInstance3D
		var trees := arena.street_identity.get_node_or_null("StreetTrees") as MultiMeshInstance3D
		runner.check(_bounds_outside_field(architecture, C.STREET_HZ + 2.16), "street fixtures outside both lanes and sidewalk")
		runner.check(_bounds_outside_field(trees, C.STREET_HZ + 2.16), "vegetation outside sidewalk")
		runner.check(arena.hz == C.STREET_HZ and arena.hx == C.STREET_HX and arena.goal_markers.size() == 4 and arena.nets.is_empty(), "road and original markers unchanged")
		runner.check(not arena.neighborhood_near.visible, "foreground houses still hidden")
		arena.free()


func test_fut_fight_identity_preserves_board_and_crowd_budget() -> void:
	var pair := TeamFactory.quick_pair(502)
	var arena := ArenaView.new()
	arena.build(pair[0], pair[1], true, C.FIELD_COURT)
	runner.check(arena.court_identity != null and arena.street_identity == null, "court identity only")
	var architecture := arena.court_identity.get_node_or_null("ArenaArchitecture") as MultiMeshInstance3D
	runner.check(_bounds_outside_field(architecture, C.HZ), "stands and structures outside court")
	runner.check(arena.court_identity.get_node_or_null("TeamBanner_0") is Label3D and arena.court_identity.get_node_or_null("TeamBanner_1") is Label3D, "both teams represented")
	runner.check(arena.court_spectators > 0 and arena.court_spectators <= 78, "small bounded crowd")
	runner.check(arena.nets.size() == 2 and arena.hx == C.HX and arena.hz == C.HZ, "original dimensions and nets")
	arena.cheer(1.0)
	arena._process(0.1)
	runner.check(arena.crowd_mat != null and float(arena.crowd_mat.get_shader_parameter("excite")) > 0.0, "spectators react to match")
	arena.free()


func test_material_batch_preserves_local_scale_and_original_material() -> void:
	var parent := Node3D.new()
	var batch := SceneryBatch.new()
	var material := Looks.mat(Color.RED, 0.6)
	batch.add_piece(Vector3(2, 1, -10), Vector3(4, 2, 1), Color.WHITE, PI * 0.5)
	var view := batch.attach(parent, "Rotated", null, material, true)
	var expected := Vector3(1, 2, 4)
	var bounds: AABB = view.get_meta("scenery_bounds")
	runner.check(bounds.size.is_equal_approx(expected), "rotate local dimensions before world transform")
	runner.check(view.material_override == material and not view.multimesh.use_colors, "original material not replaced by vertex paint")
	runner.check(view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON, "full-profile shadows preserved")
	parent.free()


func test_court_background_batches_preserve_all_pieces() -> void:
	var arena := ArenaView.new()
	arena._street_surroundings()
	var expected := {"CityRoofCaps": 9, "CourtBenchSeats": 8, "CourtSteelSupports": 11, "CourtLampHousings": 3, "CourtLampPanels": 3}
	var total := 0
	for id in expected:
		var view := arena.get_node_or_null(NodePath(id)) as MultiMeshInstance3D
		runner.check(view != null, "static court batch exists: " + id)
		if view != null:
			total += view.multimesh.instance_count
			runner.check(view.multimesh.instance_count == expected[id], "all original pieces retained: " + id)
			runner.check(_bounds_outside_field(view, C.HZ), "background remains outside court")
	var lamps := arena.get_node("CourtLampPanels") as MultiMeshInstance3D
	runner.check((lamps.material_override as StandardMaterial3D).emission_enabled, "original emissive lamps")
	runner.check(total == 34 and arena.get_node_or_null("MuralWall") != null, "34 pieces in five groups, mural retained")
	arena.free()


func test_street_ground_batches_preserve_clear_road() -> void:
	var arena := ArenaView.new()
	arena.field_type = C.FIELD_STREET
	arena.hz = C.STREET_HZ
	arena.hx = C.STREET_HX
	arena._low = true
	arena.surface_type = C.SURFACE_ASPHALT
	arena._build_street_detail()
	for id in ["DrainCoversFar", "DrainCoversNear"]:
		var view := arena.surface_detail.get_node_or_null(NodePath(id)) as MultiMeshInstance3D
		runner.check(view != null and view.multimesh.instance_count == 4, "four covers per sidewalk")
		runner.check(_bounds_outside_field(view, C.STREET_HZ), "separate sidewalk bounds")
	arena._dirt_surroundings()
	for id in ["DirtTreeTrunks", "DirtTreeCrowns", "DirtFence"]:
		var view := arena.get_node_or_null(NodePath(id)) as MultiMeshInstance3D
		runner.check(view != null and view.multimesh.instance_count == (20 if id == "DirtFence" else 12), "all dirt scenery retained")
		runner.check(_bounds_outside_field(view, C.STREET_HZ), "distant scenery remains off road")
		runner.check(view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "compact scenery skips shadows")
	arena.free()
