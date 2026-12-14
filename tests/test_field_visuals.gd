extends RefCounted
var runner

func test_open_fields_have_four_markers_no_nets() -> void:
	var pair := TeamFactory.quick_pair(7)
	for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		for layout in [C.SANDALS_LEFT, C.STONES_LEFT]:
			var markers := C.marker_layout(7, layout)
			var arena := ArenaView.new()
			arena.build(pair[0], pair[1], true, C.FIELD_STREET, surface, markers)
			runner.check(arena.field_type == C.FIELD_STREET and arena.surface_type == surface, "street field and independent surface")
			runner.check(arena.goal_markers.size() == 4, "two markers at each end")
			runner.check(arena.nets.is_empty(), "no formal goal nets")
			runner.check(arena.fence_mat == null, "no enclosing rebound fence")
			var floor := arena.get_node("CourtSurface") as MeshInstance3D
			runner.check(is_equal_approx((floor.mesh as PlaneMesh).size.y, C.STREET_HZ * 2.0 + 0.18), "road width matches playable street")
			for i in arena.goal_markers.size():
				var marker := arena.goal_markers[i]
				runner.check(is_equal_approx(absf(marker.position.x), C.STREET_HX), "marker on end line")
				runner.check(is_equal_approx(absf(marker.position.z), C.IMPROVISED_GOAL_HW), "marker width matches rules")
				runner.check(marker.get_child_count() > 0 and marker.get_meta("marker_kind") == markers[i], "correct visible marker model")
			arena.free()
