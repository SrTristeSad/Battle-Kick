extends RefCounted
var runner


func test_neighborhood_original_assets_load() -> void:
	for i in NeighborhoodModels.HOUSES.size():
		var house := NeighborhoodModels.house(i, 6.5)
		runner.check(house != null, "original house imported")
		if house != null:
			var box := NeighborhoodModels.bounds(house)
			runner.check(is_equal_approx(box.size.x, 6.5) and absf(box.position.y) < 0.01, "house scaled and grounded")
			house.free()
	for i in NeighborhoodModels.CARS.size():
		var car := NeighborhoodModels.car(i, 4.0)
		runner.check(car != null, "original car imported")
		if car != null:
			runner.check(is_equal_approx(NeighborhoodModels.bounds(car).size.z, 4.0), "car length normalized")
			car.free()
	for i in NeighborhoodModels.PROPS.size():
		var prop := NeighborhoodModels.prop(i, 2.0, 1)
		runner.check(prop != null, "original prop imported")
		if prop != null:
			prop.free()


func test_street_neighborhood_keeps_playable_road_clear() -> void:
	var pair := TeamFactory.quick_pair(12)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var arena := ArenaView.new()
		arena.build(pair[0], pair[1], true, C.FIELD_STREET, surface)
		runner.check(arena.neighborhood_near != null and not arena.neighborhood_near.visible, "camera-safe near neighborhood")
		runner.check(arena.neighborhood_models.size() >= 26, "both sides populated with actual assets")
		var cars := 0
		for model in arena.neighborhood_models:
			var box := NeighborhoodModels.bounds(model)
			if String(model.name).begins_with("ParkedCar"):
				cars += 1
				runner.check(box.position.x > C.STREET_HX or box.end.x < -C.STREET_HX, "parked car beyond end line")
			else:
				runner.check(box.position.z > C.STREET_HZ or box.end.z < -C.STREET_HZ, "decor stays outside playable road")
		runner.check(cars == 0 and arena.goal_markers.size() == 4 and arena.nets.is_empty(), "unobstructed road and improvised goals")
		arena.free()


func test_street_district_has_three_rows_and_connected_junctions() -> void:
	var pair := TeamFactory.quick_pair(18)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var arena := ArenaView.new()
		arena.build(pair[0], pair[1], true, C.FIELD_STREET, surface)
		runner.check(arena.district_house_count == 32, "two extra rows of eight houses per side")
		runner.check(arena.district_batches.size() == 6, "32 distant houses use six static draw groups")
		runner.check(arena.district_roads != null and arena.district_roads.get_meta("cross_streets") == 2 and arena.district_roads.get_meta("parallel_streets") == 4, "connected road network")
		for batch in arena.district_batches:
			runner.check(batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "distant geometry never renders in shadow pass")
			var bounds: AABB = batch.get_meta("scenery_bounds")
			runner.check(bounds.position.z > C.STREET_HZ or bounds.end.z < -C.STREET_HZ, "background buildings outside game and traffic")
		for model in arena.neighborhood_models:
			if String(model.name).begins_with("House_"):
				var bounds := NeighborhoodModels.bounds(model)
				for x: float in [-ArenaView.DISTRICT_CROSS_X, ArenaView.DISTRICT_CROSS_X]:
					runner.check(bounds.end.x <= x - ArenaView.DISTRICT_ROAD_WIDTH * 0.5 or bounds.position.x >= x + ArenaView.DISTRICT_ROAD_WIDTH * 0.5, "detailed houses leave intersections open")
				var raw := model.get_child(0).get_child(0) as GeometryInstance3D
				if raw != null:
					runner.check(raw.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "front houses skip shadow pass")
		var segments := ArenaView.sidewalk_segments()
		runner.check(segments.size() == 3 and is_equal_approx(segments[1].x - segments[0].y, ArenaView.DISTRICT_ROAD_WIDTH) and is_equal_approx(segments[2].x - segments[1].y, ArenaView.DISTRICT_ROAD_WIDTH), "sidewalk has two junction openings")
		var pitch := arena.get_node("CourtSurface") as MeshInstance3D
		var plane := pitch.mesh as PlaneMesh
		runner.check(plane.size.x == ArenaView.DISTRICT_HALF_LENGTH * 2.0 and plane.size.y >= C.STREET_HZ * 2.0, "road continues beyond the old scene")
		runner.check((pitch.material_override as ShaderMaterial).get_shader_parameter("ground_tex") == ArenaView.street_surface_texture(surface), "cached street texture used by actual arena")
		arena.set_personal_camera_scenery(true)
		runner.check(arena.neighborhood_near.visible and arena.neighborhood_near.get_node_or_null("DistrictWalls") != null, "near side contains rear rows")
		arena.free()


func test_street_surface_textures_are_shared_and_distinct() -> void:
	var asphalt := ArenaView.street_surface_texture(C.SURFACE_ASPHALT)
	var dirt := ArenaView.street_surface_texture(C.SURFACE_DIRT)
	runner.check(asphalt != null and dirt != null and asphalt != dirt, "two independent textures")
	runner.check(asphalt == ArenaView.street_surface_texture(C.SURFACE_ASPHALT) and dirt == ArenaView.street_surface_texture(C.SURFACE_DIRT), "same textures across matches")
	runner.check(asphalt.get_width() == 128 and asphalt.get_height() == 128 and dirt.get_width() == 128, "small baked detail maps")
