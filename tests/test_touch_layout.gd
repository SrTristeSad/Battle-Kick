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


func test_custom_touch_layout_moves_only_requested_action_and_reserves_hud_lane() -> void:
	var area := MatchHud.safe_rect(Vector2(1600, 720))
	var original := MatchLayout.buttons(area, 1.0, true)
	var switch_at: Vector2 = original[4]["at"]
	var r := MatchLayout.action_radius(area, 1.0, true)
	var result := MatchLayout.move_button(area, 1.0, true, MatchLayout.COMPACT, {}, "switch", switch_at - Vector2(r, 0))
	runner.check(result["ok"], "valid independent movement")
	var offsets: Dictionary = result["offsets"]
	var changed := MatchLayout.buttons(area, 1.0, true, MatchLayout.COMPACT, offsets)
	runner.check((changed[4]["at"] as Vector2).is_equal_approx(switch_at - Vector2(r, 0)), "button moved by one radius")
	runner.check(changed[0]["at"] == original[0]["at"] and changed[5]["at"] == original[5]["at"], "shoot and pause unchanged")
	runner.check(MatchLayout.hit_action(area, changed, changed[4]["at"]) == "switch", "hit test follows new center")
	var before := MatchLayout.bottom_lane(area, 1.0, true)
	var after := MatchLayout.bottom_lane(area, 1.0, true, MatchLayout.COMPACT, offsets)
	runner.check(after.size.x < before.size.x, "HUD lane follows custom button")


func test_custom_touch_rejects_overlap_reserved_regions_and_pause_movement() -> void:
	var area := MatchHud.safe_rect(Vector2(1600, 720))
	var regions := MatchLayout.buttons(area, 1.0, true)
	for point: Vector2 in [regions[1]["at"], area.position, area.get_center() - Vector2(120, 0)]:
		var result := MatchLayout.move_button(area, 1.0, true, MatchLayout.COMPACT, {}, "switch", point)
		runner.check(not result["ok"] and result["offsets"].is_empty(), "invalid destination rejected")
	runner.check(not MatchLayout.move_button(area, 1.0, true, MatchLayout.COMPACT, {}, "pause", area.get_center())["ok"], "pause remains fixed")
	var broken := {"shoot": [-2.2, 0.0]}
	runner.check(not MatchLayout.custom_fits(area, 1.0, true, MatchLayout.COMPACT, broken), "overlapping stored positions rejected")
	runner.check(MatchLayout.buttons(area, 1.0, true, MatchLayout.COMPACT, broken) == regions, "entire original preset restored for invalid geometry")


func test_custom_touch_offsets_survive_json_and_invalid_screen_without_mutation() -> void:
	var raw := {"compact": {"switch": [-1.0, 0.0], "pause": [1, 1], "shoot": [INF, 0], "unknown": [0, 1]}, "classic": {"lob": [0.1, -0.2]}}
	var clean := MatchLayout.sanitize_offsets(raw)
	runner.check(clean == {"compact": {"switch": [-1.0, 0.0]}, "classic": {"lob": [0.1, -0.2]}}, "only finite known independent preset positions")
	var decoded: Variant = JSON.parse_string(JSON.stringify(clean))
	runner.check(MatchLayout.sanitize_offsets(decoded) == clean, "JSON round trip")
	var narrow := MatchHud.safe_rect(Vector2(720, 540))
	var wide := MatchHud.safe_rect(Vector2(1600, 720))
	var saved := {"switch": [-4.0, 0.0]}
	var unchanged := saved.duplicate(true)
	runner.check(not MatchLayout.custom_fits(narrow, 1.4, true, MatchLayout.COMPACT, saved), "narrow screen rejects incompatible location")
	runner.check(MatchLayout.buttons(narrow, 1.4, true, MatchLayout.COMPACT, saved) == MatchLayout.buttons(narrow, 1.4, true), "safe fallback on narrow display")
	runner.check(saved == unchanged and MatchLayout.custom_fits(wide, 0.8, true, MatchLayout.COMPACT, saved), "fallback preserves portable preference")
	var pad := TouchControls.new()
	pad.size = Vector2(1600, 720)
	pad.street_combat = true
	var before := pad.button_regions()
	pad.button_offsets = clean["compact"]
	var after := pad.button_regions()
	runner.check(not is_same(before, after) and pad._hit(after[4]["at"]) == "switch", "custom geometry invalidates cache and shares hit test")
	pad.free()


func test_individual_touch_size_and_opacity_preserve_geometry_and_hit_test() -> void:
	var area := MatchHud.safe_rect(Vector2(1600, 720))
	var original := MatchLayout.buttons(area, 1.0, true)
	var offsets := {"switch": [-1.0, 0.0]}
	var styles := {"switch": {"opacity": 0.3}}
	var resized := MatchLayout.resize_button(area, 1.0, true, MatchLayout.COMPACT, offsets, styles, "switch", 1.25)
	runner.check(resized["ok"], "room for enlarged relocated switch")
	var result := MatchLayout.buttons(area, 1.0, true, MatchLayout.COMPACT, offsets, resized["styles"])
	runner.check(is_equal_approx(float(result[4]["radius"]), float(original[4]["radius"]) * 1.25), "individual radius applied")
	runner.check(result[0] == original[0] and result[5] == original[5], "other buttons and pause unchanged")
	runner.check(is_equal_approx(MatchLayout.button_opacity(result[4], 0.85), 0.3), "individual opacity overrides global")
	runner.check(is_equal_approx(MatchLayout.button_opacity(result[0], 0.85), 0.85), "unmodified action inherits global")
	runner.check(MatchLayout.hit_action(area, result, result[4]["at"]) == "switch", "resized action shares hit region")
	var restored := MatchLayout.resize_button(area, 1.0, true, MatchLayout.COMPACT, offsets, resized["styles"], "switch", 1.0)
	runner.check(restored["ok"] and restored["styles"] == styles, "size reset preserves opacity")


func test_invalid_touch_resize_falls_back_without_losing_opacity() -> void:
	var area := MatchHud.safe_rect(Vector2(720, 540))
	var original := MatchLayout.buttons(area, 1.0, true)
	var rejected := MatchLayout.resize_button(area, 1.0, true, MatchLayout.COMPACT, {}, {}, "shoot", 1.4)
	runner.check(not rejected["ok"], "oversized primary conflicts with boundary or neighbor")
	var saved := {"shoot": {"scale": 1.4, "opacity": 0.45}}
	var effective := MatchLayout.buttons(area, 1.0, true, MatchLayout.COMPACT, {}, saved)
	runner.check(effective[0]["radius"] == original[0]["radius"] and effective[0]["at"] == original[0]["at"], "unsafe geometry reverts")
	runner.check(is_equal_approx(MatchLayout.button_opacity(effective[0], 0.85), 0.45) and saved["shoot"]["scale"] == 1.4, "opacity and saved preference survive fallback")
	var clean := MatchLayout.sanitize_style_profiles({"classic": {"pass": {"scale": INF, "opacity": 0.45}}, "compact": {"shoot": {"scale": 0.85, "opacity": 0.99}, "pause": {"scale": 1.25}}})
	runner.check(clean == {"classic": {"pass": {"opacity": 0.45}}, "compact": {"shoot": {"scale": 0.85}}}, "invalid style fields and reserved actions ignored")
	runner.check(MatchLayout.sanitize_style_profiles(JSON.parse_string(JSON.stringify(clean))) == clean, "styles survive JSON")


func test_touch_confirmation_follows_real_actions_and_switches() -> void:
	var events := [
		{"type": "kick", "kind": "pass", "by": 2},
		{"type": "kick", "kind": "shot", "by": 9},
		{"type": "switch", "human": 7, "from": 2, "to": 3, "reason": "auto"},
		{"type": "kick", "kind": "lob", "by": 2},
		{"type": "skill", "by": 3},
		{"type": "switch", "human": 7, "from": 3, "to": 4, "reason": "manual"},
		{"type": "combat_hit", "by": 9, "victim": 4, "blocked": true},
		{"type": "kick", "kind": "flick", "by": 4},
	]
	var actions := TouchControls.confirmed_actions(events, 7, 2)
	runner.check(actions == ["pass", "skill", "switch", "block", "aerial"], "actual events attributed in sequence without CPU actions")
	var pad := TouchControls.new()
	pad.confirm_actions(actions)
	runner.check(pad.confirmed.size() == 5 and pad.advance_feedback(0.1), "short confirmation pulses")
	runner.check(pad.advance_feedback(TouchControls.CONFIRM_SECONDS) and pad.confirmed.is_empty(), "pulses expire")
	runner.check(not pad.advance_feedback(0.1), "no redraw needed after expiration")
	pad.confirm_actions(actions)
	pad.reset_input()
	runner.check(pad.confirmed.is_empty(), "pause or reset clears confirmation")
	pad.free()
