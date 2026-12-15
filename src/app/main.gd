extends Node
## Entry point.
## Debug: OP_AUTOPLAY=1 starts a CPU vs CPU match; OP_SCREEN=<name> opens a screen
## (menu, setup, practice, options, slots, new, hub, upgrade, squad, leaders, history, editor).


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--bk-smoke-menu"):
		_run_menu_smoke()
		return
	if args.has("--bk-smoke-street") or args.has("--bk-smoke-court"):
		_run_startup_smoke(C.FIELD_STREET if args.has("--bk-smoke-street") else C.FIELD_COURT, args.has("--bk-smoke-touch"))
		return
	if OS.get_environment("OP_AUTOPLAY") != "":
		var pair := TeamFactory.quick_pair(int(OS.get_environment("OP_SEED")) if OS.get_environment("OP_SEED") != "" else 3)
		var cam := int(OS.get_environment("OP_CAMERA")) if OS.get_environment("OP_CAMERA") != "" else 0
		var humans: Array = [{"id": 0, "team": 0, "device": OS.get_environment("OP_DEVICE") if OS.get_environment("OP_DEVICE") != "" else "kb1"}] if OS.get_environment("OP_HUMAN") != "" else []
		Game.play_match({"teams": pair, "humans": humans, "length": 120.0, "camera": cam, "seed": 5, "field_type": int(OS.get_environment("BK_FIELD"))}, func(_r): get_tree().quit())
		return
	var screen := OS.get_environment("OP_SCREEN")
	if screen != "":
		_debug_screen(screen)
		return
	Game.show_menu()


func _debug_screen(name: String) -> void:
	if name in ["hub", "upgrade", "squad", "leaders", "history", "editor", "rivalries"]:
		var c := Career.create(99)
		# play a few rounds so tables and stats have content
		for i in 4:
			var fx := c.next_user_fixture()
			var home: bool = fx[0] == c.user_team
			c.record_user_match({"score": [2, 1] if home else [1, 2], "pstats": []})
			if i < 3 or name != "upgrade":
				c.confirm_upgrades([])
		c.history.append({"season": 0, "champion": c.divisions[0][0], "champion_name": c.team(c.divisions[0][0]).name,
			"user_div": 3, "user_pos": 5, "user_playoff": "lost in the semi-final"})
		Game.career = c
		Game.career_slot = 2
	match name:
		"clips":
			_clip_sheet(OS.get_environment("OP_CLIP"))
		"careermatch":
			# full loop: hub -> match (CPU only, 15 s) -> record -> upgrade screen
			var c := Career.create(5, {"devices": [], "length": 15.0})
			Game.career = c
			Game.career_slot = 2
			var hub := CareerHub.new()
			Game.show_menu(hub)
			await get_tree().process_frame
			await get_tree().process_frame
			hub._play(c.next_user_fixture())
		"setup":
			Game.show_menu(MatchSetup.new())
		"practice":
			var s := MatchSetup.new()
			s.practice = true
			Game.show_menu(s)
		"options":
			Game.show_menu(OptionsScreen.new())
		"slots":
			Game.show_menu(CareerSlots.new())
		"new":
			Game.show_menu(NewCareer.new())
		"hub":
			Game.show_menu(CareerHub.new())
		"upgrade":
			Game.show_menu(UpgradeScreen.new())
		"squad":
			Game.show_menu(SquadScreen.new())
		"leaders":
			Game.show_menu(LeadersScreen.new())
		"history":
			Game.show_menu(HistoryScreen.new())
		"rivalries":
			Game.show_menu(CareerRivalriesScreen.new())
		"editor":
			var ed := TeamEditor.new()
			ed.team = Game.career.user()
			ed.first_time = true
			Game.show_menu(ed)
		_:
			Game.show_menu()


func _clip_sheet(clip: String) -> void:
	## Five frames of one animation clip side by side (OP_SCREEN=clips OP_CLIP=<name>).
	var root3 := Node3D.new()
	get_tree().root.add_child.call_deferred(root3)
	await get_tree().process_frame
	var cam := Camera3D.new()
	root3.add_child(cam)
	cam.fov = 40
	cam.look_at_from_position(Vector3(0, 1.3, 7.5), Vector3(0, 0.9, 0), Vector3.UP)
	var l := DirectionalLight3D.new()
	l.rotation = Vector3(deg_to_rad(-45), deg_to_rad(30), 0)
	l.shadow_enabled = true
	root3.add_child(l)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("1e293b")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	root3.add_child(env)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 10)
	fl.mesh = pm
	fl.material_override = Looks.mat(Color("2b6b35"))
	root3.add_child(fl)
	var pd := PlayerData.new()
	for i in 5:
		var v := PlayerView.new()
		root3.add_child(v)
		v.build(Color("d62828"), Color("f8fafc"), pd)
		v.position = Vector3((i - 2) * 1.5, 0, 0)
		v.rotation.y = deg_to_rad(60)
		var st := OS.get_environment("OP_STATE")
		if st == "dive":
			v.set_meta("dbg", [C.ST_DIVE, 1, C.GK_DIVE_TIME * (1.0 - i / 4.0)])
		elif st == "bicycle":
			v.set_meta("dbg", [C.ST_AERIAL, MatchSim.AER_BICYCLE, C.AERIAL_TIME * (1.0 - i / 4.0)])
		elif st == "down":
			v.set_meta("dbg", [C.ST_DOWN, 0, C.DOWN_TIME * (1.0 - i / 4.0)])
		else:
			v.freeze_clip(clip, i / 4.0)
	var lbl := Label3D.new()
	lbl.text = clip
	lbl.font_size = 64
	lbl.pixel_size = 0.005
	lbl.position = Vector3(0, 2.4, 0)
	root3.add_child(lbl)


func _process(_dt: float) -> void:
	for n in get_tree().root.get_children():
		for v in n.get_children():
			if v is PlayerView and v.has_meta("dbg"):
				var d: Array = v.get_meta("dbg")
				var pv := v as PlayerView
				var keep := pv.position
				pv.pose(Vector2(keep.x, keep.z), PI * 0.5 - (0.0 if d[0] == C.ST_DIVE else deg_to_rad(60)), d[0], d[1], 0.0, d[2], 0.016)
				if d[0] == C.ST_DIVE:
					continue
				var len := pv.anim.current_animation_length
				pv.anim.seek(len * clampf(1.0 - d[2] / maxf(_dur(d[0]), 0.01), 0.0, 1.0), true)
				pv.anim.speed_scale = 0.0


func _dur(st: int) -> float:
	match st:
		C.ST_DIVE:
			return C.GK_DIVE_TIME
		C.ST_AERIAL:
			return C.AERIAL_TIME
	return C.DOWN_TIME


func _run_startup_smoke(field: int, use_touch: bool = false) -> void:
	Game.settings["match_intro"] = true
	Game.settings["visual_fx"] = "auto"
	if use_touch:
		Game.settings["graphics"] = "low"
		Game.settings["steering"] = "stick"
		Game.apply_graphics()
	# Launch the real menu and use the actual exhibition transition. This also
	# runs from exported binaries, catching dependencies missing from the PCK.
	Game.show_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	if not Game._current is MainMenu or not Game._current.is_inside_tree():
		_smoke_fail("main menu did not initialize")
		return
	print("BK_SMOKE_MENU_OK")
	(Game._current as MainMenu).open_mode(field)
	await get_tree().process_frame
	await get_tree().process_frame
	var setup_screen := Game._current as MatchSetup
	if setup_screen == null or not setup_screen.is_inside_tree() or setup_screen.teams.size() < 2 or setup_screen.field_i != field:
		_smoke_fail("exhibition menu did not initialize")
		return
	setup_screen.cam_i = CameraRig.CAM_BROADCAST
	# Exercise the same real controller path as the selected target platform.
	setup_screen.assign.clear()
	setup_screen.assign["touch" if use_touch else "kb1"] = 1
	setup_screen._start()
	var deadline := Time.get_ticks_msec() + 100000
	var mv: MatchView = null
	var checked_intro := false
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if Game._current is MatchView:
			mv = Game._current as MatchView
			if not checked_intro and mv.loading_complete and mv._frame_no >= 8 and mv.match_intro != null:
				if mv.sim.tick_n != 0 or mv.sim.phase != C.PH_KICKOFF or mv.hud.root.visible or (mv.touch != null and mv.touch.visible):
					_smoke_fail("intro advanced simulation or exposed gameplay controls")
					return
				var saved_mode := mv.match_intro.saved_camera
				mv.handle_back_request()
				if mv.match_intro != null or mv.cam.mode != saved_mode or not mv.hud.root.visible or mv.sim.tick_n != 0:
					_smoke_fail("intro skip did not restore real kickoff")
					return
				for obj in mv.sim.players:
					var athlete := obj as SimPlayer
					if athlete.active and not (mv.views[athlete.index] as PlayerView).position.is_equal_approx(Vector3(athlete.pos.x, 0.0, athlete.pos.y)):
						_smoke_fail("intro pose leaked into match")
						return
				checked_intro = true
				print("BK_SMOKE_INTRO_OK")
			if mv.is_inside_tree() and mv.sim != null and mv._frame_no >= 8 and mv.sim.tick_n >= 90:
				break
	if mv == null or mv.sim == null or mv._frame_no < 8 or mv.sim.tick_n < 90:
		_smoke_fail("match failed to start or simulate")
		return
	if not checked_intro:
		_smoke_fail("intro not exercised")
		return
	if not mv.loading_complete or Game._loading_match:
		_smoke_fail("staged loading did not finish before gameplay")
		return
	if mv.sim.field_type != field or mv.hud == null or mv.ball_view == null or mv.cam == null:
		_smoke_fail("match scene is incomplete")
		return
	var expected := 3 if field == C.FIELD_STREET else 6
	for team in 2:
		if mv.sim.team_players(team).size() != expected:
			_smoke_fail("wrong active roster")
			return
		for obj in mv.sim.team_players(team):
			var p := obj as SimPlayer
			var view := mv.views[p.index] as PlayerView
			if view.model == null or view.skel == null or view.anim == null:
				_smoke_fail("active player model or animation missing")
				return
			var expected_outfit := Looks.outfit_for(field, p.team, p.slot, p.is_gk())
			if view.outfit != expected_outfit or view.kit_materials.is_empty() or int(view.kit_materials[0].get_shader_parameter("outfit")) != expected_outfit:
				_smoke_fail("active player outfit not applied")
				return
			if view.body_shape != p.data.body_shape or view.face_shape != p.data.face_shape:
				_smoke_fail("active player physique not applied")
				return
	if mv.hud.radar == null or mv.hud.play_guide == null or mv.hud.ability_card == null or mv.hud.resistance_bar == null or mv.ball_view.locator == null or mv.cam.projection != Camera3D.PROJECTION_PERSPECTIVE:
		_smoke_fail("new match presentation incomplete")
		return
	if field == C.FIELD_COURT and (mv.arena.court_trim == null or mv.arena.front_wall_sections.is_empty() or mv.arena.get_node_or_null("FutFightMuralArt") == null):
		_smoke_fail("court redesign missing")
		return
	if field == C.FIELD_COURT and (mv.arena.court_identity == null or mv.arena.court_identity.get_node_or_null("ArenaArchitecture") == null):
		_smoke_fail("court identity missing")
		return
	if field == C.FIELD_STREET and (mv.arena.street_identity == null or mv.arena.street_identity.get_node_or_null("StreetArchitecture") == null):
		_smoke_fail("street identity missing")
		return
	var audience := mv.arena.street_identity.get_node_or_null("NeighborhoodSpectators") as MultiMeshInstance3D if field == C.FIELD_STREET else mv.arena.court_identity.get_node_or_null("ArenaSpectators") as MultiMeshInstance3D
	if audience == null or audience.multimesh.instance_count <= 0 or not mv.arena.detailed_crowd:
		_smoke_fail("detailed spectators missing")
		return
	if field == C.FIELD_STREET and audience.multimesh.instance_count > (SpectatorBatch.STREET_LOW_BUDGET if use_touch else SpectatorBatch.STREET_BUDGET):
		_smoke_fail("street audience exceeds graphics budget")
		return
	if field == C.FIELD_STREET and (mv.arena.neighborhood_models.is_empty() or mv.traffic_car == null or mv.second_traffic_car == null or mv.arena.surface_detail == null):
		_smoke_fail("street presentation incomplete")
		return
	if not (mv.ball_view.mesh.mesh is ArrayMesh) or not mv.ball_view.ball_material.vertex_color_use_as_albedo:
		_smoke_fail("original football mesh missing")
		return
	if mv.effects == null or mv.effects.capacity != MatchFx.spark_budget(mv.fx_quality) or mv.ball_view.trail.size() != MatchFx.trail_budget(mv.fx_quality):
		_smoke_fail("visual effects pool or quality profile missing")
		return
	# Render actual pooled geometry in the exported scene, then clear it
	# so synthetic impact particles do not contaminate the match.
	mv.effects.burst(mv.sim.ball.pos + Vector3.UP * 0.15, MatchFx.TINT_FIRE, 12, 2.0, 3)
	mv.effects.pulse(mv.sim.ball.pos, MatchFx.TINT_FIRE, 1.0, 3)
	mv.effects.illuminate(mv.sim.ball.pos, MatchFx.TINT_FIRE, 0.5)
	mv.effects.advance(0.025)
	if mv.effects.particles.is_empty() or not mv.effects.spark_view.visible:
		_smoke_fail("impact particles failed to initialize")
		return
	await get_tree().process_frame
	mv.effects.clear()
	print("BK_SMOKE_FX_OK")
	if not _verify_arcade_camera(mv):
		_smoke_fail("arcade camera did not frame the play")
		return
	print("BK_SMOKE_ARCADE_CAMERA_OK")
	if use_touch:
		if mv.touch == null or not mv.touch.visible or not mv.devices.has("touch"):
			_smoke_fail("touch controls missing")
			return
		if not _verify_touch_controls(mv):
			_smoke_fail("touch controls did not accept button or stick input")
			return
		print("BK_SMOKE_TOUCH_OK")
		if not await _verify_match_lifecycle(mv):
			_smoke_fail("match pause/replay/results lifecycle failed")
			return
		print("BK_SMOKE_LIFECYCLE_OK")
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		if img == null or img.is_empty():
			_smoke_fail("rendered viewport unavailable")
			return
		var shot := OS.get_environment("BK_SMOKE_SCREENSHOT")
		if shot != "":
			if img.save_png(shot) != OK:
				_smoke_fail("cannot save smoke screenshot")
				return
	# Exercise a real final ceremony after the gameplay screenshot. Skipping
	# it must open results without issuing the career completion callback.
	Game.settings["match_finale"] = true
	mv.cfg["career_final"] = true
	mv.sim.phase = C.PH_FULLTIME
	mv.sim.score = [2, 1]
	var finale_tick := mv.sim.tick_n
	mv._show_fulltime()
	if mv.match_finale == null or not mv.done or mv.hud.root.visible:
		_smoke_fail("final ceremony did not initialize")
		return
	for i in 3:
		await get_tree().process_frame
	if mv.sim.tick_n != finale_tick or mv.result_emitted:
		_smoke_fail("final ceremony advanced or committed match")
		return
	mv.handle_back_request()
	if mv.match_finale != null or mv.hud.ft_panel == null or not mv.hud.root.visible or mv.result_emitted:
		_smoke_fail("final ceremony did not open report safely")
		return
	print("BK_SMOKE_FINALE_OK")
	print("BK_SMOKE_MATCH_OK field=%d ticks=%d frames=%d" % [field, mv.sim.tick_n, mv._frame_no])
	get_tree().quit(0)


func _smoke_fail(reason: String) -> void:
	push_error("BK_SMOKE_FAILED: " + reason)
	get_tree().quit(1)


func _run_menu_smoke() -> void:
	Game.show_menu()
	for i in 8:
		await get_tree().process_frame
	var menu := Game._current as MainMenu
	if menu == null or menu.content == null:
		_smoke_fail("compact main menu missing")
		return
	var first := menu.content.get_child(0) as Button
	var second := menu.content.get_child(1) as Button
	if first == null or second == null or int(first.get_meta("mode_field", -1)) != C.FIELD_COURT or int(second.get_meta("mode_field", -1)) != C.FIELD_STREET:
		_smoke_fail("primary menu order or names incorrect")
		return
	var viewport_rect := get_viewport().get_visible_rect()
	for button in [first, second]:
		if button.size.y < 58.0 or not viewport_rect.encloses(button.get_global_rect()):
			_smoke_fail("primary menu button clipped or too small")
			return
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		menu.open_mode(field)
		for i in 8:
			await get_tree().process_frame
		var setup_screen := Game._current as MatchSetup
		if setup_screen == null or setup_screen.field_i != field:
			_smoke_fail("mode selection failed")
			return
		if setup_screen.home_picker == null or setup_screen.away_picker == null or setup_screen.home_picker.item_count != setup_screen.teams.size() or setup_screen.surface_row.visible != (field == C.FIELD_STREET):
			_smoke_fail("team picker or street surface selection missing")
			return
		var old_home := setup_screen.home_i
		var old_away := setup_screen.away_i
		setup_screen._swap_teams()
		if setup_screen.home_i != old_away or setup_screen.away_i != old_home:
			_smoke_fail("team swap failed")
			return
		setup_screen._swap_teams()
		var back_button := setup_screen.footer.get_child(0) as Button
		var play_button := setup_screen.footer.get_child(1) as Button
		if back_button == null or play_button == null or back_button.text != "Voltar" or play_button.text != "Jogar":
			_smoke_fail("setup footer incorrect")
			return
		if not viewport_rect.encloses(play_button.get_global_rect()) or not viewport_rect.encloses(back_button.get_global_rect()):
			_smoke_fail("setup footer clipped")
			return
		setup_screen.back()
		for i in 8:
			await get_tree().process_frame
		menu = Game._current as MainMenu
		if menu == null:
			_smoke_fail("back navigation failed")
			return
	menu._open_practice()
	for i in 8:
		await get_tree().process_frame
	var training_menu := Game._current as TrainingMenu
	if training_menu == null:
		_smoke_fail("training menu missing")
		return
	training_menu._open(C.FIELD_COURT, true)
	for i in 8:
		await get_tree().process_frame
	var training := Game._current as MatchSetup
	if training == null or not training.practice or not training.guided_practice or training.field_i != C.FIELD_COURT or training.roleplay_row == null:
		_smoke_fail("guided court practice setup missing")
		return
	training.guided_practice = true
	training.assign = {}
	training._refresh()
	if not training.play_button.disabled or training.roleplay_row.visible:
		_smoke_fail("guided practice accepted zero human controllers")
		return
	training.assign = {"kb1": 1}
	training._refresh()
	if training.play_button.disabled:
		_smoke_fail("guided practice rejected one human controller")
		return
	training.guided_practice = false
	training.assign = {}
	training._refresh()
	if training.play_button.disabled or not training.roleplay_row.visible:
		_smoke_fail("free practice no longer supports CPU-only")
		return
	# Exercise both new entry routes rather than merely setting the flag.
	for field: int in [C.FIELD_STREET, -1]:
		Game.show_menu(TrainingMenu.new())
		for i in 8:
			await get_tree().process_frame
		training_menu = Game._current as TrainingMenu
		if training_menu == null:
			_smoke_fail("training menu navigation failed")
			return
		training_menu._open(field, field >= 0)
		for i in 8:
			await get_tree().process_frame
		training = Game._current as MatchSetup
		if training == null or not training.practice or training.guided_practice != (field >= 0) or (field >= 0 and training.field_i != field):
			_smoke_fail("training entry route incorrect")
			return
	print("BK_SMOKE_COMPACT_MENU_OK")
	get_tree().quit(0)


func _verify_touch_controls(mv: MatchView) -> bool:
	# Synthetic events go through the actual TouchControls input handler.
	# This is a desktop render/layout test, not a physical Android device test.
	var pad := mv.touch
	var safe := pad._safe_area()
	var regions := pad.button_regions()
	if regions.size() != 10:
		return false
	for region in regions:
		var at: Vector2 = region["at"]
		var r: float = region["radius"]
		if not safe.encloses(Rect2(at - Vector2.ONE * r, Vector2.ONE * r * 2.0)):
			return false
		if pad._hit(at) != region["id"]:
			return false
	# Verify a very short pass tap (both edges before the next poll).
	var press := InputEventScreenTouch.new()
	press.index = 5
	press.position = pad._button_center(1)
	press.pressed = true
	pad._input(press)
	var release := InputEventScreenTouch.new()
	release.index = 5
	release.position = press.position
	release.pressed = false
	pad._input(release)
	mv.router.poll(["touch"])
	var frame := mv.router.consume("touch", mv.cam.screen_to_world)
	if not frame.pass_pressed or frame.pass_held:
		return false
	# Verify the floating stick and release, with a second finger index.
	var stick := InputEventScreenTouch.new()
	stick.index = 7
	stick.position = pad._stick_home()
	stick.pressed = true
	pad._input(stick)
	var drag := InputEventScreenDrag.new()
	drag.index = stick.index
	drag.position = stick.position + Vector2(pad._stick_radius() * 0.7, 0)
	pad._input(drag)
	var movement: Vector2 = VirtualPads.get_pad("touch")["move"]
	if movement.x < 0.5 or absf(movement.y) > 0.05:
		return false
	# Every action is reachable while the first finger holds the stick.
	for region in regions:
		var action: String = region["id"]
		if action == "pause":
			continue
		var tap := InputEventScreenTouch.new()
		tap.index = 8
		tap.position = region["at"]
		tap.pressed = true
		pad._input(tap)
		if not VirtualPads.get_pad("touch").get(action, false) or VirtualPads.get_pad("touch")["move"].x < 0.5:
			return false
		tap.pressed = false
		pad._input(tap)
		if VirtualPads.get_pad("touch").get(action, false):
			return false
	stick.pressed = false
	pad._input(stick)
	if VirtualPads.get_pad("touch")["move"] != Vector2.ZERO:
		return false
	# Fixed stick uses the same real input events and accepts a second finger.
	pad.fixed_stick = true
	stick.position = pad._stick_home()
	stick.pressed = true
	pad._input(stick)
	drag.position = stick.position + Vector2(0, -pad._stick_radius() * 0.8)
	pad._input(drag)
	if VirtualPads.get_pad("touch")["move"].y > -0.65:
		return false
	stick.pressed = false
	pad._input(stick)
	pad.fixed_stick = false
	pad.reset_input()
	mv.router.discard_actions(["touch"])
	print("BK_SMOKE_MULTITOUCH_OK")
	return true


func _verify_match_lifecycle(mv: MatchView) -> bool:
	var start_tick := mv.sim.tick_n
	mv.pause_from_app()
	if not mv.paused or not mv.hud.pause_layer.visible or mv.touch.visible:
		return false
	for i in 6:
		await get_tree().physics_frame
	if mv.sim.tick_n != start_tick:
		return false
	# Back resumes exactly once; the app never resumes automatically.
	mv.handle_back_request()
	if mv.paused or mv.hud.pause_layer.visible:
		return false
	mv.pause_from_app()
	var frames := mv.sim.replay_frames(6.0)
	if frames.size() < 30:
		return false
	mv._manual_replay()
	await get_tree().process_frame
	await get_tree().process_frame
	if not mv.in_replay or not mv.hud.interruption_btn.visible:
		return false
	mv.handle_back_request()
	if mv.in_replay or not mv.paused or not mv.hud.pause_layer.visible:
		return false
	# A background notification while a replay is playing must stop it.
	mv._manual_replay()
	mv.pause_from_app()
	if mv.in_replay or not mv.paused:
		return false
	# A long scorer list must scroll rather than push Continue off the screen.
	var prior_goals := mv.sim.goals_log.duplicate(true)
	for i in 25:
		mv.sim.goals_log.append({"scorer": 1, "team": 0, "own": false, "assist": 2})
	mv.hud.show_pause(false, "")
	mv.hud.show_fulltime(mv.sim)
	for i in 8:
		await get_tree().process_frame
	var area := mv.hud._safe_area()
	if mv.hud.ft_continue == null or not area.encloses(mv.hud.ft_continue.get_global_rect()):
		return false
	if mv.hud.ft_scroll.get_v_scroll_bar().max_value <= mv.hud.ft_scroll.get_v_scroll_bar().page:
		return false
	mv.hud.ft_layer.queue_free()
	mv.hud.ft_panel = null
	mv.hud.ft_layer = null
	mv.hud.ft_scroll = null
	mv.hud.ft_continue = null
	mv.sim.goals_log = prior_goals
	mv.handle_back_request()
	return not mv.paused and not mv.in_replay


func _verify_arcade_camera(mv: MatchView) -> bool:
	var camera := mv.cam
	var original := camera.mode
	var rect := get_viewport().get_visible_rect()
	var bp := mv.ball_view.mesh.position
	for which in CameraRig.NAMES.size():
		camera.mode = which
		var points := mv._camera_points(bp, false)
		camera.frame_action(points, 0.0, true)
		var expected := Camera3D.PROJECTION_ORTHOGONAL if which == CameraRig.CAM_TOP else Camera3D.PROJECTION_PERSPECTIVE
		if camera.projection != expected:
			return false
		for point in points:
			if camera.is_position_behind(point) or not rect.grow(1.0).has_point(camera.unproject_position(point)):
				return false
		if which == CameraRig.CAM_BROADCAST:
			var angle := rad_to_deg(asin(camera.global_basis.z.y))
			if angle < 33.0 or angle > 37.0:
				return false
			# A sideline camera must preserve left-to-right ground movement.
			if camera.screen_to_world(Vector2.RIGHT).dot(Vector2.RIGHT) < 0.99:
				return false
	camera.mode = original
	camera.frame_action(mv._camera_points(bp, false), 0.0, true)
	return true
