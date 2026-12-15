extends RefCounted
var runner


func test_analog_deadzone_and_full_range() -> void:
	runner.check(InputRouter.controller_stick(Vector2(0.12, 0.09), 0.2) == Vector2.ZERO, "radial drift filtered")
	runner.check(is_equal_approx(InputRouter.controller_stick(Vector2(0.6, 0), 0.2).x, 0.5), "remaining travel remapped")
	runner.check(is_equal_approx(InputRouter.controller_stick(Vector2(1, 1), 0.2).length(), 1.0), "diagonal capped")
	runner.check(InputRouter.controller_stick(Vector2.UP, 0.35) == Vector2.UP, "full range preserved")


func test_controller_button_edges_and_safe_reassignment() -> void:
	var router := InputRouter.new()
	var convert := func(v: Vector2) -> Vector2: return v
	router.queue_joy_button("joy99", JOY_BUTTON_A, true)
	router.queue_joy_button("joy99", JOY_BUTTON_A, false)
	router.queue_joy_button("joy99", JOY_BUTTON_LEFT_SHOULDER, true)
	router.poll(["joy99"])
	var f := router.consume("joy99", convert)
	runner.check(f.pass_pressed and f.skill_pressed and not f.pass_held, "short physical button edges preserved")
	router.poll(["joy99"])
	f = router.consume("joy99", convert)
	runner.check(not f.pass_pressed and not f.skill_pressed, "no repeated button edges")
	router.queue_joy_button("joy99", JOY_BUTTON_B, true, false)
	router.poll(["joy99"])
	f = router.consume("joy99", convert)
	runner.check(not f.shoot_pressed, "menu presses not queued as gameplay")
	router.forget_device("joy99")
	runner.check(InputRouter.replacement_device(["kb1", "joy2", "touch"], ["kb1"], true) == "touch", "mobile fallback")
	runner.check(InputRouter.replacement_device(["kb1", "joy2"], ["kb1"], false) == "joy2", "do not steal another player's keyboard")
	runner.check(InputRouter.replacement_device(["joy2"], ["joy2"], false) == "", "no duplicate assignment")


func test_fixed_touch_stick_and_menu_space() -> void:
	var pad := TouchControls.new()
	pad.size = Vector2(1280, 720)
	pad.fixed_stick = true
	runner.check(pad.stick_can_start(pad._stick_home()), "fixed joystick reachable")
	runner.check(not pad.stick_can_start(Vector2(30, 30)), "top menu remains interactive")
	runner.check(not pad.stick_can_start(Vector2(600, 350)), "fixed stick has limited activation area")
	pad.fixed_stick = false
	runner.check(pad.stick_can_start(Vector2(400, 500)), "floating stick in left action area")
	pad.free()


func test_full_remote_controller_mask_and_disconnect() -> void:
	var dev := "remote3"
	VirtualPads.release_all(dev)
	var pad := VirtualPads.blank()
	pad["attack"] = true
	pad["block"] = true
	pad["power"] = true
	var mask := RemoteLink.button_mask(pad, {"skill_p": true})
	runner.check(mask > 255, "full 16-bit packet")
	RemoteLink.apply_button_mask(dev, mask)
	var actual := VirtualPads.get_pad(dev)
	runner.check(actual["attack"] and actual["block"] and actual["power"] and actual["skill"], "all combat actions received")
	VirtualPads.remote_seen[dev] = Time.get_ticks_msec() - 900
	var router := InputRouter.new()
	router.poll([dev])
	var frame := router.consume(dev, func(v: Vector2) -> Vector2: return v)
	runner.check(not frame.attack_pressed and not frame.block_held and not frame.power_pressed and not frame.skill_pressed and frame.move == Vector2.ZERO, "stale remote commands discarded")
	RemoteLink.apply_button_mask(dev, 1)
	runner.check(VirtualPads.get_pad(dev)["pass"] and not VirtualPads.get_pad(dev)["power"], "legacy mask clears new controls")
	VirtualPads.release_all(dev)
	VirtualPads.remote_seen.erase(dev)


func test_custom_layout_swaps_actions_and_routes_button_edges() -> void:
	var old: Variant = Game.settings.get("pad_buttons", {})
	var bindings := InputRouter.remap_pad({}, "pass", JOY_BUTTON_B)
	runner.check(bindings["pass"] == JOY_BUTTON_B and bindings["shoot"] == JOY_BUTTON_A, "remap swaps occupied buttons")
	runner.check(InputRouter.pad_bindings({"pass": JOY_BUTTON_START}) == InputRouter.default_pad_bindings(), "invalid incomplete layout restores defaults")
	var bad := InputRouter.default_pad_bindings()
	bad["shoot"] = bad["pass"]
	runner.check(InputRouter.pad_bindings(bad) == InputRouter.default_pad_bindings(), "duplicate buttons rejected")
	Game.settings["pad_buttons"] = bindings
	var router := InputRouter.new()
	router.queue_joy_button("joy99", JOY_BUTTON_B, true)
	router.queue_joy_button("joy99", JOY_BUTTON_B, false)
	router.poll(["joy99"])
	var f := router.consume("joy99", func(v: Vector2) -> Vector2: return v)
	runner.check(f.pass_pressed and not f.shoot_pressed, "event path uses customized layout")
	router.queue_joy_button("joy99", JOY_BUTTON_START, true)
	runner.check(router.pause_pressed("joy99"), "pause remains available")
	Game.settings["pad_buttons"] = old
