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
		runner.check(buttons.size() == 10, "all ten buttons retained")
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


func test_touch_region_cache_updates_only_when_layout_changes() -> void:
	var pad := TouchControls.new()
	pad.size = Vector2(1280, 720)
	pad.street_combat = true
	var initial := pad.button_regions()
	runner.check(is_same(initial, pad.button_regions()), "unchanged layout shares cached array")
	pad.scale_k = 1.4
	var larger := pad.button_regions()
	runner.check(not is_same(initial, larger) and initial[0]["radius"] < larger[0]["radius"], "size setting invalidates geometry")
	pad.touch_preset = MatchLayout.CLASSIC
	runner.check(not is_same(larger, pad.button_regions()), "preset invalidates geometry")
	pad.street_combat = false
	runner.check(pad.button_regions().size() == 6, "combat setting invalidates geometry")
	pad.size = Vector2(960, 540)
	var resized := pad.button_regions()
	runner.check(pad._hit(resized[0]["at"]) == "shoot" and pad._hit(Vector2.ZERO) == "", "resized hit targets and safe-area rejection")
	pad.free()


func test_floating_stick_visual_stays_within_left_safe_area() -> void:
	var area := MatchHud.safe_rect(Vector2(960, 540), Vector4(30, 8, 20, 10))
	for multiplier: float in [0.8, 1.0, 1.4]:
		var sr := MatchLayout.stick_radius(area, multiplier)
		for raw: Vector2 in [Vector2(-100, -100), area.end + Vector2(300, 300), area.get_center()]:
			var at := MatchLayout.floating_visual_origin(area, multiplier, raw)
			var bounds := Rect2(at - Vector2.ONE * sr, Vector2.ONE * sr * 2.0)
			runner.check(area.encloses(bounds) and bounds.end.x <= area.get_center().x + 0.0001, "floating visual inside safe left half")


func test_hud_notices_and_captions_reserve_visible_hud_only() -> void:
	var area := MatchHud.safe_rect(Vector2(1280, 720))
	var notice := MatchLayout.notice_rect(area, area.position.y + 104.0, 520.0, 64.0)
	runner.check(notice.position.y >= area.position.y + 112.0 and area.encloses(notice), "event notice follows actual header")
	var lesson := MatchLayout.notice_rect(area, notice.end.y, 600.0, 86.0)
	runner.check(not notice.intersects(lesson) and area.encloses(lesson), "training follows event notice")
	var lane := MatchLayout.bottom_lane(area, 1.0, true)
	var with_radar := MatchLayout.caption_rect(area, lane, 84.0, true)
	var without_radar := MatchLayout.caption_rect(area, lane, 0.0, true)
	runner.check(without_radar.position.y - with_radar.position.y == 84.0, "disabled radar gives its space back to subtitles")
	var small := MatchHud.safe_rect(Vector2(720, 540), Vector4(18, 5, 12, 8))
	var narrow := MatchLayout.bottom_lane(small, 1.4, true)
	var small_notice := MatchLayout.notice_rect(small, small.position.y + 104.0, 520.0, 64.0)
	var caption := MatchLayout.caption_rect(small, narrow, 0.0, true, small_notice.end.y + 8.0)
	runner.check(small.encloses(caption) and not small_notice.intersects(caption), "compact caption stays after event banner")
