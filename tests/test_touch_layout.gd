extends RefCounted
var runner


func test_safe_hud_rect_respects_phone_insets() -> void:
	var area := MatchHud.safe_rect(Vector2(1600, 720), Vector4(42, 12, 36, 8))
	runner.check(area.position == Vector2(56, 22), "left/top safe margins")
	runner.check(area.end == Vector2(1550, 702), "right/bottom safe margins")


func test_touch_button_centres_and_bounds_for_landscape_sizes() -> void:
	for dims: Vector2 in [Vector2(1280, 720), Vector2(1600, 720), Vector2(960, 720), Vector2(720, 540)]:
		var pad := TouchControls.new()
		pad.size = dims
		pad.street_combat = true
		pad.scale_k = 1.8
		var safe := pad._safe_area()
		var buttons := pad.button_regions()
		runner.check(buttons.size() == 9, "all nine buttons retained")
		for region in buttons:
			var at: Vector2 = region["at"]
			var radius: float = region["radius"]
			runner.check(safe.encloses(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)), "button inside safe area")
			runner.check(pad._hit(at) == region["id"], "centre selects intended button")
		pad.free()


func test_touch_reset_clears_held_inputs() -> void:
	var pad := TouchControls.new()
	pad.device = "touch_test"
	pad.fingers[4] = "shoot"
	pad.stick_finger = 7
	VirtualPads.set_button(pad.device, "shoot", true)
	VirtualPads.set_button(pad.device, "block", true)
	VirtualPads.set_move(pad.device, Vector2.RIGHT)
	pad.reset_input()
	runner.check(pad.fingers.is_empty() and pad.stick_finger == -1, "finger tracking reset")
	var state := VirtualPads.get_pad(pad.device)
	runner.check(not state["shoot"] and not state["block"] and state["move"] == Vector2.ZERO, "no held action survives interruption")
	VirtualPads.pads.erase(pad.device)
	pad.free()
