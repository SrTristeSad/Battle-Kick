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


func test_overlapping_shot_bindings_release_only_after_last_source() -> void:
	var old: Variant = Game.settings.get("pad_buttons", {})
	Game.settings["pad_buttons"] = InputRouter.remap_pad({}, "shoot", JOY_BUTTON_A)
	var router := InputRouter.new()
	var dev := "joy99"
	var convert := func(v: Vector2) -> Vector2: return v
	router.poll([dev])
	router.queue_joy_button(dev, JOY_BUTTON_A, true)
	var f := router.consume(dev, convert)
	runner.check(f.shoot_pressed and f.shoot_held and not f.shoot_released, "mapped button begins charge before render poll")
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.9)
	router.queue_joy_button(dev, JOY_BUTTON_A, false)
	f = router.consume(dev, convert)
	runner.check(f.shoot_held and not f.shoot_pressed and not f.shoot_released, "trigger preserves charge without a second shot")
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.1)
	f = router.consume(dev, convert)
	runner.check(f.shoot_released and not f.shoot_held, "last binding releases charge")
	router.poll([dev])
	f = router.consume(dev, convert)
	runner.check(not f.shoot_pressed and not f.shoot_released, "poll does not replay consumed edges")
	Game.settings["pad_buttons"] = old


func test_quick_trigger_and_menu_axis_events() -> void:
	var router := InputRouter.new()
	var dev := "joy99"
	var convert := func(v: Vector2) -> Vector2: return v
	router.poll([dev])
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.8)
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.95)
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var f := router.consume(dev, convert)
	runner.check(f.shoot_pressed and f.shoot_released and not f.shoot_held, "trigger tap between frames is retained")
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.9, false)
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT, 0.0, false)
	f = router.consume(dev, convert)
	runner.check(not f.shoot_pressed and not f.shoot_released, "triggers in menus do not queue shots")
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT, 0.9)
	f = router.consume(dev, convert)
	runner.check(f.block_held, "defense responds before next render poll")
	router.queue_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT, 0.0)
	f = router.consume(dev, convert)
	runner.check(not f.block_held, "defense releases immediately")


func test_overlapping_switch_bindings_and_device_reset() -> void:
	var old: Variant = Game.settings.get("pad_buttons", {})
	Game.settings["pad_buttons"] = InputRouter.default_pad_bindings()
	var router := InputRouter.new()
	var dev := "joy99"
	var convert := func(v: Vector2) -> Vector2: return v
	router.poll([dev])
	router.queue_joy_button(dev, JOY_BUTTON_RIGHT_SHOULDER, true)
	var f := router.consume(dev, convert)
	runner.check(f.switch_pressed and f.switch_held, "shoulder switches athlete")
	router.queue_joy_button(dev, JOY_BUTTON_TOUCHPAD, true)
	router.queue_joy_button(dev, JOY_BUTTON_RIGHT_SHOULDER, false)
	f = router.consume(dev, convert)
	runner.check(not f.switch_pressed and f.switch_held, "second switch binding does not repeat action")
	router.queue_joy_button(dev, JOY_BUTTON_TOUCHPAD, false)
	f = router.consume(dev, convert)
	runner.check(not f.switch_held, "last switch source releases")
	router.queue_joy_button(dev, JOY_BUTTON_TOUCHPAD, true)
	router.forget_device(dev)
	router.poll([dev])
	f = router.consume(dev, convert)
	runner.check(not f.switch_pressed and not f.switch_held, "disconnection clears aggregate source state")
	Game.settings["pad_buttons"] = old
