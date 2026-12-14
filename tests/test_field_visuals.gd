extends RefCounted
var runner

func test_open_fields_have_four_markers_no_nets() -> void:
	var pair := TeamFactory.quick_pair(7)
	for field in [C.FIELD_SANDALS, C.FIELD_STONES]:
		var arena := ArenaView.new()
		arena.build(pair[0], pair[1], true, field)
		runner.check(arena.field_type == field, "field selection applied")
		runner.check(arena.goal_markers.size() == 4, "two markers at each end")
		runner.check(arena.nets.is_empty(), "no formal goal nets")
		runner.check(arena.fence_mat == null, "no enclosing rebound fence")
		for marker in arena.goal_markers:
			runner.check(is_equal_approx(absf(marker.position.x), C.HX), "marker on end line")
			runner.check(is_equal_approx(absf(marker.position.z), C.IMPROVISED_GOAL_HW), "marker width matches rules")
			runner.check(marker.get_child_count() > 0, "visible marker model")
		arena.free()
