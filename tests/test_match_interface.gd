extends RefCounted
var runner


func test_both_touch_layouts_keep_all_actions_and_hit_targets() -> void:
	for extent: Vector2 in [Vector2(640, 360), Vector2(720, 540), Vector2(960, 720), Vector2(1280, 720), Vector2(1600, 720), Vector2(1920, 1080)]:
		var area := MatchHud.safe_rect(extent, Vector4(12, 8, 12, 8))
		for mode: String in [MatchLayout.COMPACT, MatchLayout.CLASSIC]:
			for scale_value: float in [0.8, 1.0, 1.4, 1.8]:
				for combat: bool in [false, true]:
					var regions := MatchLayout.buttons(area, scale_value, combat, mode)
					runner.check(regions.size() == (10 if combat else 6), "all actions retained")
					var ids := {}
					for region in regions:
						var at: Vector2 = region["at"]
						var radius: float = region["radius"]
						runner.check(area.encloses(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)), "touch region within safe display")
						runner.check(not ids.has(region["id"]), "unique actions")
						ids[region["id"]] = true
					runner.check(ids.has("shoot") and ids.has("pass") and ids.has("pause") and ids.has("switch"), "essential actions present")


func test_compact_primary_buttons_are_larger_and_centres_select_correctly() -> void:
	var pad := TouchControls.new()
	pad.size = Vector2(1280, 720)
	pad.street_combat = true
	pad.touch_preset = MatchLayout.COMPACT
	var regions := pad.button_regions()
	var primary := float(regions[0]["radius"])
	runner.check(primary == float(regions[1]["radius"]) and primary > float(regions[2]["radius"]), "pass and shoot prioritized")
	for region in regions:
		runner.check(pad._hit(region["at"]) == region["id"], "hit region matches drawing")
	var compact := primary
	pad.touch_preset = MatchLayout.CLASSIC
	runner.check(compact >= float(pad.button_regions()[0]["radius"]), "compact primary touch target at least classic size")
	pad.free()


func test_radar_and_caption_keep_clear_of_thumb_regions() -> void:
	for extent: Vector2 in [Vector2(720, 540), Vector2(960, 720), Vector2(1280, 720), Vector2(1600, 720)]:
		var area := MatchHud.safe_rect(extent, Vector4(20, 12, 20, 12))
		for mode: String in [MatchLayout.COMPACT, MatchLayout.CLASSIC]:
			for scale_value: float in [0.8, 1.0, 1.8]:
				var lane := MatchLayout.bottom_lane(area, scale_value, true, mode)
				var radar_size := MatchLayout.radar_size(lane, MatchRadar.PANEL_SIZE)
				runner.check(lane.size.x >= 0.0, "free lane never negative")
				if radar_size.x >= 100.0:
					var radar := Rect2(Vector2(lane.get_center().x - radar_size.x * 0.5, area.end.y - radar_size.y), radar_size)
					runner.check(area.encloses(radar), "radar fits safe display")
					for region in MatchLayout.buttons(area, scale_value, true, mode):
						if region["id"] == "pause":
							continue
						var at: Vector2 = region["at"]
						var radius := float(region["radius"]) * 1.12
						runner.check(not radar.intersects(Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)), "radar clear of action targets")
				var caption := MatchLayout.caption_rect(area, lane, radar_size.y, true)
				runner.check(area.encloses(caption) and caption.size.x >= 200.0, "subtitles readable and within safe area")


func test_touch_meters_are_visual_and_reset_with_input() -> void:
	var pad := TouchControls.new()
	pad.device = "feedback_test"
	pad.set_feedback(0.56, 0.82, true)
	runner.check(pad.charge_percent == 56 and pad.energy_percent == 82 and pad.power_ready, "meters reflect normalized real state")
	pad.set_feedback(4.0, 1.8, false)
	runner.check(pad.charge_percent == 100 and pad.energy_percent == 100 and not pad.power_ready, "feedback bounded")
	runner.check(not VirtualPads.get_pad(pad.device)["shoot"] and not VirtualPads.get_pad(pad.device)["power"], "feedback cannot trigger actions")
	pad.reset_input()
	runner.check(pad.charge_percent == -1 and pad.energy_percent == -1 and not pad.power_ready, "interruption clears feedback")
	VirtualPads.pads.erase(pad.device)
	pad.free()
