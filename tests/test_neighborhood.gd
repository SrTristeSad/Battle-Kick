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
