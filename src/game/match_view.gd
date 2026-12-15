class_name MatchView
extends Node3D
## Runs a MatchSim at 60 Hz and presents it: 3D scene, camera, HUD, sound, replays.
## Config keys: teams [TeamData, TeamData], humans [{id, team, device}], length, difficulty [a, b],
## needs_winner, practice, roleplay, seed, camera, replays, title, quit_text.

signal finished(result: Dictionary)
signal loading_progress(message: String, fraction: float)
var loading_complete := false

var cfg: Dictionary = {}
var sim: MatchSim
var arena: ArenaView
var ball_view: BallView
var effects: MatchFx
var fx_quality := MatchFx.FULL
var views: Array = []
var cam: CameraRig
var hud: MatchHud
var sfx: Sfx
var commentary: MatchCommentary
var practice_coach: PracticeCoach
var career_drill: CareerDrill
var precision_target: Node3D
var precision_cursor: MeshInstance3D
var passing_marker: MeshInstance3D
var passing_cursor: MeshInstance3D
var defense_marker: MeshInstance3D
var agility_gate_meshes: Array[MeshInstance3D] = []
var agility_cone_meshes: Array[MeshInstance3D] = []
var agility_marker_step := -1
var match_intro: MatchIntro
var _intro_offsets := {}
var match_finale: MatchFinale
var highlights := MatchHighlights.new()
var highlight_replaying := false
var highlight_hold := 0.0
var _commentary_started := false
var router := InputRouter.new()
var rumble := PadRumble.new()
var _rumble_player_teams := {}
var _rumble_human_teams := {}
var touch: TouchControls
var devices: Array = []
var human_device := {}       # human id -> device
var _device_check_t := 0.0
var _available_devices: Array = []

var paused := false
var in_replay := false
var replay_frames: Array = []
var replay_pos := 0.0
const REPLAY_SPEED := 0.6
var replay_pending := false
var replay_cam_saved := 0
var done := false
var result_emitted := false

var kits: Array = []          # per team [shirt, shorts, keeper shirt]
var prev_ball := Vector3.ZERO
var fire_touch := -1
var traffic_car: TrafficCar
var second_traffic_car: TrafficCar
var prev_pos: Array = []
var prev_pose: Array[Vector4] = [] # angle, speed, state timer, state
var prev_phase := -1


func setup(config: Dictionary) -> void:
	cfg = config


var _prof := {}     # debug timings (ms), logged on phones in debug builds
var _profiling := false


func _mark(key: String, t0: int) -> int:
	var t1 := Time.get_ticks_usec()
	if _profiling:
		_prof[key] = float(_prof.get(key, 0.0)) + (t1 - t0) / 1000.0
	return t1


func _ready() -> void:
	# The normal menu transition has an opaque loading layer. Yield between
	# expensive groups there, never run gameplay against a half-built scene.
	var staged: bool = cfg.get("staged_loading", false)
	loading_complete = false
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	loading_progress.emit("Preparando a partida…", 0.05)
	_profiling = OS.is_debug_build() and OS.has_feature("mobile")
	var t0 := Time.get_ticks_usec()
	sim = MatchSim.new()
	var humans: Array = []
	for h in cfg.get("humans", []):
		humans.append({"id": h["id"], "team": h["team"]})
		human_device[int(h["id"])] = h["device"]
		devices.append(h["device"])
	_rebuild_devices()
	var sim_options := {
		"seed": cfg.get("seed", randi()),
		"length": cfg.get("length", 180.0),
		"difficulty": cfg.get("difficulty", [1, 1]),
		"needs_winner": cfg.get("needs_winner", false),
		"practice": cfg.get("practice", false),
		"roleplay": cfg.get("roleplay", false),
		"auto_switch": Game.settings.get("auto_switch", true),
		"fouls": Game.settings.get("fouls", true),
		"street_combat": cfg.get("street_combat", true),
		"field_type": cfg.get("field_type", C.FIELD_COURT),
		"traffic": cfg.get("traffic", true),
		"humans": humans,
		"kickoff": cfg.get("kickoff", 0),
		"drill_slot": cfg.get("drill_slot", -1),
		"career_opponent": cfg.get("career_opponent", -1),
		"career_user_style": cfg.get("career_user_style", ClubTactics.BALANCED),
		"career_user_orders": cfg.get("career_user_orders", []),
	}
	if cfg.has("surface_type"):
		sim_options["surface_type"] = cfg["surface_type"]
	if cfg.has("marker_layout"):
		sim_options["marker_layout"] = cfg["marker_layout"]
	sim.setup(cfg["teams"][0], cfg["teams"][1], sim_options)
	if cfg.has("career_drill"):
		career_drill = CareerDrill.new()
		if not career_drill.configure(sim, cfg["career_drill"]):
			career_drill = null
	if bool(cfg.get("guided_practice", false)):
		var coach := PracticeCoach.new()
		if coach.configure(sim):
			practice_coach = coach
			sim.roleplay = false
	for p in sim.players:
		_rumble_player_teams[p.index] = p.team
	for h in sim.humans:
		_rumble_human_teams[h["id"]] = h["team"]
	t0 = _mark("load_sim", t0)
	loading_progress.emit("Montando o campo…", 0.18)
	if staged:
		await get_tree().process_frame
		t0 = Time.get_ticks_usec()
	arena = ArenaView.new()
	add_child(arena)
	arena.build(cfg["teams"][0], cfg["teams"][1], true, sim.field_type, sim.surface_type, sim.goal_marker_types)
	if career_drill != null and career_drill.precision:
		_build_precision_target()
	if career_drill != null and career_drill.passing:
		passing_marker = _make_pass_marker(Color("facc15"), 0.22)
		passing_cursor = _make_pass_marker(Color("67e8f9"), 0.14)
	if career_drill != null and career_drill.defending:
		defense_marker = _make_pass_marker(Color("fb923c"), 0.20)
	if career_drill != null and career_drill.agility:
		_build_agility_course()
	if sim.traffic_enabled:
		traffic_car = TrafficCar.new()
		add_child(traffic_car)
		traffic_car.build()
		second_traffic_car = TrafficCar.new()
		add_child(second_traffic_car)
		second_traffic_car.build(1)
		second_traffic_car.name = "PassingCarOpposite"
	t0 = _mark("load_arena", t0)
	loading_progress.emit("Preparando os jogadores…", 0.38)
	if staged:
		await get_tree().process_frame
		t0 = Time.get_ticks_usec()
	fx_quality = MatchFx.profile(Game.settings, Game.low_graphics())
	effects = MatchFx.new()
	add_child(effects)
	effects.build(fx_quality, sim.half_length(), sim.half_width())
	ball_view = BallView.new()
	add_child(ball_view)
	ball_view.build(sim.field_type, fx_quality)
	_pick_kits()
	var active_count := 0
	for obj in sim.players:
		var athlete := obj as SimPlayer
		if sim.field_type != C.FIELD_STREET or athlete.active:
			active_count += 1
	var built := 0
	for sp in sim.players:
		var p := sp as SimPlayer
		var v := PlayerView.new()
		add_child(v)
		prev_pose.append(Vector4(p.facing.angle(), p.vel.length(), p.state_t, float(p.state)))
		# Preserve roster indices without loading unused street bench/keeper rigs.
		if sim.field_type == C.FIELD_STREET and not p.active:
			v.hide()
			views.append(v)
			prev_pos.append(p.pos)
			continue
		var k: Array = kits[p.team]
		var style := p.power_kind if sim.field_type == C.FIELD_STREET else -1
		var outfit := Looks.outfit_for(sim.field_type, p.team, p.slot, p.is_gk())
		v.build(k[0], k[1], p.data, k[2] if p.is_gk() else Color(0, 0, 0, 0), style, outfit)
		if sim.street_combat:
			v.build_power_fx(p.power_kind, sim.field_type == C.FIELD_STREET, fx_quality)
		v.team_color = k[0]
		v.team_marker = Game.settings.get("markers", "all") == "all"
		if Game.dbg("no_players"):
			v.model.visible = false
		v.visible = p.active
		views.append(v)
		prev_pos.append(p.pos)
		built += 1
		loading_progress.emit("Preparando jogadores %d/%d…" % [built, active_count], 0.38 + 0.42 * float(built) / maxf(float(active_count), 1.0))
		if staged and built % 2 == 0 and built < active_count:
			await get_tree().process_frame
	t0 = _mark("load_players", t0)
	loading_progress.emit("Carregando interface e som…", 0.85)
	if staged:
		await get_tree().process_frame
		t0 = Time.get_ticks_usec()
	cam = CameraRig.new()
	cam.impact_scale = CameraRig.impact_profile(fx_quality, bool(Game.settings.get("camera_impacts", true)))
	cam.field_type = sim.field_type
	add_child(cam)
	cam.mode = CameraRig.available_mode(sim.field_type, int(cfg.get("camera", CameraRig.STREET_DEFAULT if sim.field_type == C.FIELD_STREET else 0)), _camera_human_count())
	cam.end_dir = -1.0 if (humans.size() > 0 and humans[0]["team"] == 1) else 1.0
	cam.current = true
	cam.keeper_view = career_drill != null and (career_drill.sequence or career_drill.precision or career_drill.passing)
	cam.snap_to(sim.ball.pos)
	if cam.keeper_view:
		cam.frame_action(_camera_points(sim.ball.pos, false), 0.0, true)
	elif CameraRig.personal_mode(cam.mode):
		var subject := _personal_subject()
		if subject >= 0:
			var athlete := sim.players[subject] as SimPlayer
			cam.frame_personal(cam.mode, C.v3(athlete.pos), sim.attack_dir(athlete.team), subject, 0.0, true)
	hud = MatchHud.new()
	add_child(hud)
	hud.build(sim, cfg.get("title", "Partida"), [kits[0][0], kits[1][0]], VirtualPads.touch_available() or devices.has("touch"))
	if cfg.has("quit_text"):
		hud.set_quit_text(cfg["quit_text"])
	hud.resume_requested.connect(_toggle_pause)
	hud.device_requested.connect(_cycle_device)
	hud.interruption_requested.connect(handle_back_request)
	hud.replay_requested.connect(_manual_replay)
	if practice_coach != null:
		hud.configure_training()
		hud.training_reset_requested.connect(_request_training_ball)
	elif career_drill != null:
		hud.configure_training(false)
	hud.camera_requested.connect(_open_camera_menu)
	hud.camera_selected.connect(_select_camera_mode)
	hud.tactic_requested.connect(_cycle_career_tactic)
	hud.set_career_tactic_choice(sim.can_change_career_tactic(), sim.career_user_style)
	hud.quit_requested.connect(_quit)
	hud.continue_requested.connect(_continue)
	hud.highlight_requested.connect(_play_highlight)
	if VirtualPads.touch_available() or devices.has("touch"):
		var layer := CanvasLayer.new()
		layer.layer = 5
		add_child(layer)
		touch = TouchControls.new()
		touch.device = "touch"
		touch.street_combat = sim.street_combat
		touch.camera_drag.connect(_orbit_drag)
		touch.camera_recenter.connect(_recenter_orbit)
		layer.add_child(touch)
		touch.pause_pressed.connect(func():
			if in_replay:
				_end_replay()
			elif not done:
				_toggle_pause())
		touch.visible = human_device.values().has("touch")
	_available_devices = InputRouter.connected_devices()
	_update_device_button()
	sfx = Sfx.new()
	sfx.configure(sim.field_type, sim.surface_type)
	add_child(sfx)
	var audio_settings: Dictionary = Game.settings if Game else {}
	sfx.set_volume(float(audio_settings.get("volume", 0.8)), float(audio_settings.get("effects_volume", 1.0)), float(audio_settings.get("crowd_volume", 1.0)), float(audio_settings.get("ambience_volume", 0.8)))
	commentary = MatchCommentary.new()
	commentary.configure(sim.field_type, int(cfg.get("seed", 12345)), audio_settings)
	if practice_coach != null or career_drill != null:
		# Keep the lesson text clear of commentary, without changing the
		# user's global narration preference or regular free practice.
		commentary.director.enabled = false
	add_child(commentary)
	prev_ball = sim.ball.pos
	t0 = _mark("load_rest", t0)
	if OS.is_debug_build() and OS.has_feature("mobile"):
		print("OPBX load ms ", _prof)
		_prof.clear()
	if OS.get_environment("OP_INPUT_BOT") != "":
		var bot := InputBot.new()
		bot.view = self
		add_child(bot)
	if not cam.keeper_view and not (career_drill != null and (career_drill.defending or career_drill.agility)) and MatchIntroPlan.enabled(sim, Game.settings, cfg):
		_begin_match_intro()
	else:
		hud.flash("INÍCIO", "", 1.2)
	loading_complete = true
	loading_progress.emit("Finalizando…", 1.0)
	set_process_input(true)
	set_physics_process(true)
	set_process(true)


func _begin_match_intro() -> void:
	match_intro = MatchIntro.new()
	match_intro.saved_camera = cam.mode
	add_child(match_intro)
	match_intro.build(sim, cfg, [kits[0][0], kits[1][0]])
	_intro_offsets = MatchIntroPlan.entry_offsets(sim)
	match_intro.skip_requested.connect(_finish_match_intro)
	cam.mode = CameraRig.CAM_BROADCAST
	hud.root.hide()
	if touch != null:
		touch.hide()
	_clear_gameplay_inputs()
	var amount := 0.85 if MatchIntroPlan.feature(cfg) != "PARTIDA" else 0.38
	arena.cheer(amount)
	sfx.intro_reaction(amount)
	_present_match_intro(0.0)


func _present_match_intro(dt: float) -> void:
	if match_intro == null:
		return
	if match_intro.step(dt):
		_finish_match_intro()
		return
	match_intro.layout(hud._safe_area())
	var shot := MatchIntroPlan.shot_team(match_intro.elapsed, match_intro.duration)
	var points := PackedVector3Array()
	ball_view.show_at(sim.ball.pos, Vector3.ZERO, 0.0)
	for obj in sim.players:
		var p := obj as SimPlayer
		var view := views[p.index] as PlayerView
		if not p.active or view.model == null:
			continue
		var offset: Vector2 = _intro_offsets.get(p.index, Vector2.ZERO)
		var sample := MatchIntroPlan.entry_sample(p.pos, offset, match_intro.elapsed, match_intro.duration)
		var angle := Vector2(sim.attack_dir(p.team), 0.0).angle() if sample.z > 0.1 else p.facing.angle()
		view.pose(Vector2(sample.x, sample.y), angle, C.ST_RUN, 0, sample.z, 0.0, clampf(dt, 0.0, 0.1))
		view.team_marker = false
		view.set_controller(-1)
		if shot == p.team and not p.is_gk():
			points.append(view.position)
			points.append(view.position + Vector3.UP * CameraRig.PLAYER_HEIGHT)
	if shot < 0 or points.is_empty():
		points = CameraRig.field_points(sim.field_type)
		cam.mode = CameraRig.CAM_BROADCAST
	else:
		cam.mode = CameraRig.CAM_LOW
	cam.frame_action(points, dt, shot != match_intro.last_shot)
	match_intro.last_shot = shot
	if arena.near_stand != null:
		arena.near_stand.hide()
	if arena.neighborhood_near != null:
		arena.neighborhood_near.hide()
	sfx.update_environment(sim, dt, false, false, false)
	router.discard_actions(devices)


func _finish_match_intro() -> void:
	if match_intro == null:
		return
	var previous_camera := match_intro.saved_camera
	match_intro.hide()
	match_intro.queue_free()
	match_intro = null
	_intro_offsets.clear()
	cam.mode = previous_camera
	_clear_gameplay_inputs()
	# Restore the real kickoff exactly. No intro position entered MatchSim.
	sfx.reset_footsteps()
	for obj in views:
		var view := obj as PlayerView
		if view.model != null:
			view.team_marker = Game.settings.get("markers", "all") == "all"
			view.reset_presentation()
	_pose_from_sim(1.0, 0.0)
	_frame_live_camera(sim.ball.pos, false, 0.0, true)
	_update_mouse_anchor()
	hud.root.show()
	hud.flash("INÍCIO", "", 1.2)
	if touch != null:
		touch.visible = human_device.values().has("touch") and not paused


static func color_dist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


func _pick_kits() -> void:
	## Away team switches to its second kit (or white/black) when shirts clash.
	var t0: TeamData = sim.teams[0]
	var t1: TeamData = sim.teams[1]
	var a1 := t1.color1
	var a2 := t1.color2
	if color_dist(t0.color1, a1) < 0.6:
		a1 = t1.color2
		a2 = t1.color1
		if color_dist(t0.color1, a1) < 0.6:
			a1 = Color("f8fafc") if t0.color1.get_luminance() < 0.6 else Color("111827")
	kits = [[t0.color1, t0.color2], [a1, a2]]
	var gk_options := [Color("22c55e"), Color("a855f7"), Color("f97316"), Color("0ea5e9"), Color("111827"), Color("fde047")]
	var used: Array = [t0.color1, a1]
	for t in 2:
		var best: Color = gk_options[0]
		var bd := -1.0
		for c in gk_options:
			var d := 99.0
			for u in used:
				d = minf(d, color_dist(c, u))
			if d > bd:
				bd = d
				best = c
		used.append(best)
		kits[t].append(best)


func _hint_text(dev: String) -> String:
	if dev == "kb1":
		return "WASD mover · E passe · Espaço chute · X passe alto · V voleio · Shift finta · Q trocar · Esc pausa"
	if dev == "kb2":
		return "Setas mover · , passe · . chute · / passe alto · ; voleio · ' trocar"
	if dev == "touch":
		return "Direcional para mover · segure CHUTE para carregar"
	if dev == "mouse":
		return "Aponte para mover · esquerdo passe · direito chute · roda passe alto · Shift voleio · Tab trocar · Esc pausa"
	if dev.begins_with("remote"):
		return "Controle remoto: mover · passe · chute · alto · voleio · trocar"
	return "A passe · B chute · Y passe alto · X voleio · LB/RB trocar · Start pausa · Back câmera"


func _physics_process(_delta: float) -> void:
	if not loading_complete or paused or in_replay or done or match_intro != null or MatchIntroPlan.covered(bool(cfg.get("staged_loading", false)), _frame_no):
		return
	var pt0 := Time.get_ticks_usec() if _profiling else 0
	_physics_body()
	if _profiling:
		_mark("sim", pt0)


func _physics_body() -> void:
	if practice_coach != null and practice_coach.take_reset_request():
		_reset_training_ball()
	if career_drill != null:
		career_drill.prepare_tick(sim)
	prev_ball = sim.ball.pos
	prev_phase = sim.phase
	for i in sim.players.size():
		var p := sim.players[i] as SimPlayer
		prev_pos[i] = p.pos
		prev_pose[i] = Vector4(p.facing.angle(), p.vel.length(), p.state_t, float(p.state))
	var inputs := {}
	for h in sim.humans:
		var dev: String = human_device[h["id"]]
		inputs[h["id"]] = router.consume(dev, cam.screen_to_world)
	# celebration choice
	if sim.phase == C.PH_GOAL and sim.phase_t > C.GOAL_PAUSE - 1.2 and not sim.goals_log.is_empty():
		var team: int = sim.goals_log.back()["team"]
		for h in sim.humans:
			if h["team"] != team:
				continue
			var f: InputFrame = inputs[h["id"]]
			if f.pass_pressed:
				sim.set_celebration(0)
			elif f.shoot_pressed:
				sim.set_celebration(1)
			elif f.lob_pressed:
				sim.set_celebration(2)
			elif f.aerial_pressed:
				sim.set_celebration(C.CELEBRATE_ARMS)
			elif f.switch_pressed:
				sim.set_celebration(C.CELEBRATE_FIST)
	var before_phase := sim.phase
	var intensity := clampf(float(Game.settings.get("pad_vibration", PadRumble.DEFAULT_INTENSITY)), 0.0, 1.0)
	var owners := {}
	var has_pad := false
	if intensity > 0.0:
		for h in sim.humans:
			if h["player"] >= 0:
				owners[h["player"]] = h["id"]
			if PadRumble.joy_id(str(human_device.get(h["id"], ""))) >= 0:
				has_pad = true
	var touch_human := -1
	var touch_actor := -1
	if touch != null and touch.visible and before_phase == C.PH_PLAY:
		for h in sim.humans:
			if human_device.get(h["id"], "") == "touch":
				touch_human = int(h["id"])
				touch_actor = int(h["player"])
				break
	if practice_coach != null:
		practice_coach.before_tick(sim, inputs)
	if career_drill != null:
		career_drill.before_tick(sim)
	var opponent_changes_before := sim.career_opponent_changes
	sim.tick(inputs)
	if career_drill != null:
		career_drill.after_tick(sim)
	if MatchHighlights.enabled(sim, cfg):
		highlights.observe(sim)
	if touch_human >= 0 and not sim.events.is_empty():
		touch.confirm_actions(TouchControls.confirmed_actions(sim.events, touch_human, touch_actor))
	if practice_coach != null:
		var was_completed := practice_coach.completed()
		practice_coach.after_tick(sim)
		if not was_completed and practice_coach.completed() and sim.street_combat:
			Game.record_training_completion(sim.field_type)
	if not _commentary_started and before_phase == C.PH_KICKOFF and sim.phase == C.PH_PLAY:
		_commentary_started = true
		commentary.offer("start")
	commentary.offer_events(sim.events, sim.score)
	if has_pad and not sim.events.is_empty():
		rumble.dispatch(PadRumble.collect(sim.events, owners, human_device, _rumble_human_teams, _rumble_player_teams), intensity)
	elif intensity <= 0.0:
		rumble.stop_all()
	if before_phase == C.PH_TRAFFIC and sim.phase != C.PH_TRAFFIC:
		_clear_gameplay_inputs()
	_handle_events()
	if not done and sim.career_opponent_changes != opponent_changes_before and hud.banner_t <= 0.0:
		hud.flash("", "Adversário: " + ClubTactics.title(sim.career_opponent_style), 1.8)
	sfx.update_footsteps(sim, C.TICK)
	if replay_pending and sim.phase == C.PH_GOAL and sim.phase_t <= C.GOAL_PAUSE - 1.3:
		replay_pending = false
		_start_replay(sim.replay_frames(4.6))


func _handle_events() -> void:
	effects.present_events(sim.events, sim)
	sfx.present_events(sim.events, sim)
	cam.shake = maxf(cam.shake, CameraRig.event_impulse(sim.events, sim))
	var crowd := MatchFx.crowd_cue(sim.events, sim)
	if float(crowd["amount"]) > 0.0:
		arena.cheer(float(crowd["amount"]), int(crowd["team"]))
	if Game.dbg("log_events"):
		for e in sim.events:
			if e.has("by") and (sim.players[e["by"]] as SimPlayer).human >= 0:
				print("OPBX human ", e)
		for h in sim.humans:
			if sim.tick_n % 60 == 0 and h["player"] >= 0:
				var hp := sim.players[h["player"]] as SimPlayer
				print("OPBX human pos %.1f %.1f vel %.1f" % [hp.pos.x, hp.pos.y, hp.vel.length()])
	for e in sim.events:
		match e["type"]:
			"netsfx":
				pass
			"street_restart":
				var restart_name := "LATERAL"
				match int(e["kind"]):
					C.RESTART_CLEARANCE:
						restart_name = "TIRO DE META"
					C.RESTART_CORNER:
						restart_name = "ESCANTEIO"
				var team_name: String = (sim.teams[int(e["team"])] as TeamData).name
				hud.flash(restart_name, team_name, 1.6)
			"traffic_begin":
				cam.shake = 0.0
				_clear_gameplay_inputs()
				hud.flash("", "", 0.0)
			"traffic_end":
				hud.flash("JOGO!", "", 1.0)
			"power_activate":
				var p := sim.players[e["by"]] as SimPlayer
				_combat_popup(p.pos, C.POWER_NAMES[p.power_kind], Looks.power_color(p.power_kind))
			"fire_shot":
				fire_touch = int(e["touch_id"])
			"cross":
				var passer := sim.players[int(e["by"])] as SimPlayer
				if sim.team_has_human(passer.team):
					_combat_popup(passer.pos, "CRUZAMENTO", Color("a5e9f3"))
			"aerial":
				var athlete := sim.players[int(e["by"])] as SimPlayer
				if sim.team_has_human(athlete.team):
					_combat_popup(athlete.pos, AerialPlay.name_for(int(e["kind"])) if bool(e.get("shot", false)) else "CORTE AÉREO", Color("ffe8b4"))
			"receive":
				(views[e["by"]] as PlayerView).begin_receive(float(e["height"]), float(e["speed"]), float(e["side"]), int(bool(e.get("chest", float(e["height"]) > 0.85))))
			"skill":
				var p := sim.players[e["by"]] as SimPlayer
				var kind := int(e.get("technique", SkillTechnique.LEGACY))
				(views[p.index] as PlayerView).begin_feint(float(e.get("side", 0.0)), bool(e["dribble"]), kind)
				if p.human >= 0 and bool(e["dribble"]):
					_combat_popup(p.pos, SkillTechnique.name_for(kind).to_upper(), Color("a5e9f3"))
			"combination":
				var receiver := sim.players[int(e["by"])] as SimPlayer
				if sim.team_has_human(receiver.team):
					_combat_popup(receiver.pos, "TABELINHA", Color("a5e9f3"))
			"shot_block":
				var defender := sim.players[int(e["by"])] as SimPlayer
				if sim.team_has_human(defender.team):
					_combat_popup(defender.pos, "CHUTE BLOQUEADO", Color("a5e9f3"))
			"tackle":
				if bool(e.get("won_ball", true)):
					var defender := sim.players[int(e["by"])] as SimPlayer
					if defender.human >= 0:
						_combat_popup(defender.pos, "DESARME", Color("a5e9f3"))
			"combat_attack":
				(views[e["by"]] as PlayerView).begin_combat_swing(bool(e.get("contact", false)))
			"combat_hit":
				var victim := sim.players[e["victim"]] as SimPlayer
				var blocked: bool = e["blocked"]
				if blocked:
					(views[victim.index] as PlayerView).begin_guard_recoil()
				_combat_popup(victim.pos, "DEFESA" if blocked else "-%d" % roundi(e["damage"]), Color("67e8f9") if blocked else Color("fbbf24"))
			"combat_stagger":
				var victim := sim.players[e["victim"]] as SimPlayer
				if bool(e["interrupted"]):
					_combat_popup(victim.pos + Vector2(0, 0.45), "INTERROMPIDO!", Color("ffb36c"))
			"combat_down":
				var victim := sim.players[e["victim"]] as SimPlayer
				_combat_popup(victim.pos + Vector2(0, 0.45), "DERRUBADO", Color("fb7185"))
			"catch":
				(views[e["by"]] as PlayerView).catch_low = sim.ball.pos.y < 0.8 or prev_ball.y < 0.6
			"foul":
				var off := sim.players[e["by"]] as SimPlayer
				var sub := ""
				match e["card"]:
					"yellow":
						sub = "Cartão amarelo — " + off.data.name
					"second_yellow":
						sub = "Segundo amarelo, expulso — " + off.data.name
					"red":
						sub = "Cartão vermelho — " + off.data.name
				hud.flash("PÊNALTI!" if e["penalty"] else "FALTA", sub, 2.2)
			"overtime":
				hud.flash("GOL DE OURO", "", 2.5)
			"net":
				arena.net_hit(sim.ball.pos, clampf(e["speed"] / 20.0, 0.2, 1.0))
			"goal":
				arena.net_hit(sim.ball.pos, 1.0)
				var team: int = e["team"]
				var sc: int = e["scorer"]
				var who := ""
				if sc >= 0:
					who = (sim.players[sc] as SimPlayer).data.name
					if e["own"]:
						who += " (gol contra)"
				var headline := "GOL CONTRA" if bool(e["own"]) else ("GOL DE OURO!" if bool(e.get("overtime", false)) else ("GOL DECISIVO!" if bool(e.get("late_lead", false)) else "GOL!"))
				hud.flash(headline, "%s — %s" % [who, (sim.teams[team] as TeamData).name], 2.6)
				replay_pending = practice_coach == null and bool(cfg.get("replays", true))
			"fulltime":
				rumble.stop_all()
				hud.flash("FIM DE JOGO", "", 1.5)
				_show_fulltime()


func _show_fulltime() -> void:
	if done:
		return
	done = true
	effects.clear()
	_clear_gameplay_inputs()
	if touch != null:
		touch.hide()
	if (career_drill != null and (career_drill.sequence or career_drill.precision or career_drill.passing or career_drill.defending or career_drill.agility)) or not MatchCelebration.finale_enabled(sim, Game.settings, cfg):
		_finish_fulltime_presentation()
		return
	match_finale = MatchFinale.new()
	match_finale.saved_camera = cam.mode
	add_child(match_finale)
	match_finale.build(sim, cfg)
	match_finale.skip_requested.connect(_finish_fulltime_presentation)
	hud.root.hide()
	var amount := 1.0 if MatchCelebration.champion(sim, cfg) else (0.65 if sim.winner() >= 0 else 0.20)
	arena.cheer(amount, sim.winner())
	sfx.intro_reaction(amount)
	_present_match_finale(0.0)


func _present_match_finale(dt: float) -> void:
	if match_finale == null:
		return
	if match_finale.step(dt):
		_finish_fulltime_presentation()
		return
	match_finale.layout(hud._safe_area())
	var winner := sim.winner()
	var remaining := C.GOAL_PAUSE * (1.0 - match_finale.elapsed / match_finale.duration)
	var points := PackedVector3Array()
	var focus: SimPlayer = null
	if winner >= 0:
		for obj in sim.players:
			var p := obj as SimPlayer
			if p.active and p.team == winner and p.state != C.ST_DOWN and not p.is_gk():
				if focus == null or p.pos.length_squared() < focus.pos.length_squared():
					focus = p
	ball_view.show_at(sim.ball.pos, Vector3.ZERO, 0.0)
	ball_view.set_fire(false)
	for obj in sim.players:
		var p := obj as SimPlayer
		var view := views[p.index] as PlayerView
		if not p.active or view.model == null:
			continue
		view.show()
		view.clear_transient_pose()
		view.set_power_visual(false)
		var reaction := MatchCelebration.finale_reaction(p, winner)
		if reaction >= 0 and p.state != C.ST_DOWN:
			view.pose(p.pos, p.facing.angle(), C.ST_CELEBRATE, reaction, 0.0, remaining, clampf(dt, 0.0, 0.1))
		else:
			view.pose(p.pos, p.facing.angle(), p.state if p.state == C.ST_DOWN else C.ST_RUN, p.anim if p.state == C.ST_DOWN else 0, 0.0, p.state_t, 0.0)
		view.team_marker = false
		view.set_controller(-1)
		if focus != null and p.team == winner and p.pos.distance_to(focus.pos) <= 6.0:
			points.append(view.position)
			points.append(view.position + Vector3.UP * CameraRig.PLAYER_HEIGHT)
	cam.mode = CameraRig.CAM_LOW if not points.is_empty() else CameraRig.CAM_BROADCAST
	if points.is_empty():
		points = CameraRig.field_points(sim.field_type)
	cam.frame_action(points, dt)
	if arena.near_stand != null:
		arena.near_stand.hide()
	if arena.neighborhood_near != null:
		arena.neighborhood_near.hide()
	if commentary != null:
		commentary.update(dt)
		sfx.set_commentary_duck(commentary.speaking(), dt)
	sfx.update_environment(sim, dt, false, false, true)
	router.discard_actions(devices)


func _finish_fulltime_presentation() -> void:
	if hud.ft_panel != null or result_emitted:
		return
	if match_finale != null:
		cam.mode = match_finale.saved_camera
		match_finale.hide()
		match_finale.queue_free()
		match_finale = null
		for obj in views:
			var view := obj as PlayerView
			if view.model != null:
				view.team_marker = Game.settings.get("markers", "all") == "all"
				view.reset_presentation()
		_pose_from_sim(1.0, 0.0)
		cam.frame_action(_camera_points(sim.ball.pos, false), 0.0, true)
	_clear_gameplay_inputs()
	hud.root.show()
	hud.banner.text = ""
	hud.sub_banner.text = ""
	var note := str(cfg.get("fulltime_note", ""))
	if career_drill != null and (career_drill.sequence or career_drill.precision or career_drill.passing or career_drill.defending or career_drill.agility):
		note = career_drill.summary_text()
	if MatchCelebration.champion(sim, cfg):
		var team := sim.teams[sim.winner()] as TeamData
		note = MatchCelebration.finale_title(sim, cfg) + " · " + team.name + ("\n" + note if note != "" else "")
	hud.show_fulltime(sim, note, highlights.summary())
	if OS.get_environment("OP_AUTOCONTINUE") != "":
		_continue()
	if OS.get_environment("OP_SHOT_ON") == "fulltime":
		Game.capture_in(60)


var _prof_t := 0.0
var _prof_n := 0


var _frame_no := 0


signal first_frame


func _combat_popup(at: Vector2, message: String, tint: Color) -> void:
	var label := Label3D.new()
	label.text = message
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 54
	label.pixel_size = 0.006
	label.outline_size = 8
	label.modulate = tint
	label.no_depth_test = true
	add_child(label)
	label.position = C.v3(at, 1.75)
	var tween := create_tween().set_parallel(true)
	tween.tween_property(label, "position:y", 2.75, 0.65)
	tween.tween_property(label, "modulate:a", 0.0, 0.65)
	tween.chain().tween_callback(label.queue_free)


func _process(dt: float) -> void:
	if not loading_complete:
		return
	_frame_no += 1
	if _frame_no == 3:
		first_frame.emit()
	if _frame_no <= 4 and OS.is_debug_build() and OS.has_feature("mobile"):
		print("OPBX match frame %d dt %.0f ms" % [_frame_no, dt * 1000.0])
	var t0 := Time.get_ticks_usec() if _profiling else 0
	_process_body(dt)
	if _frame_no <= 2 and OS.is_debug_build() and OS.has_feature("mobile"):
		print("OPBX match frame %d script %.0f ms" % [_frame_no, (Time.get_ticks_usec() - t0) / 1000.0])
	if not _profiling:
		return
	_mark("view", t0)
	_prof_n += 1
	_prof_t += dt
	if _prof_t > 5.0:
		var line := "OPBX per frame ms:"
		for k in _prof:
			line += " %s %.1f" % [k, float(_prof[k]) / _prof_n]
		print(line)
		_prof.clear()
		_prof_t = 0.0
		_prof_n = 0


func _rebuild_devices() -> void:
	devices.clear()
	for dev in human_device.values():
		if dev != "" and not devices.has(dev):
			devices.append(dev)
	if not OS.has_feature("mobile") and not devices.has("kb1"):
		devices.append("kb1") # Escape remains available as an emergency pause.


func _update_device_button() -> void:
	if hud == null:
		return
	var single := human_device.size() == 1
	var current: String = str(human_device.values()[0]) if single else ""
	hud.set_device_choice(current, single, _available_devices.size() > 1)


func _bind_device(human_id: int, next: String) -> void:
	var old: String = human_device.get(human_id, "")
	if old == next:
		return
	rumble.stop_device(PadRumble.joy_id(old))
	router.forget_device(old)
	human_device[human_id] = next
	router.forget_device(next)
	_rebuild_devices()
	_clear_gameplay_inputs()
	if touch != null:
		touch.visible = not paused and not done and human_device.values().has("touch") and sim.phase != C.PH_TRAFFIC
	_update_device_button()


func _cycle_device() -> void:
	if not paused or done or human_device.size() != 1:
		return
	_available_devices = InputRouter.connected_devices()
	if _available_devices.is_empty():
		return
	var id: int = int(human_device.keys()[0])
	var current: String = human_device[id]
	var index := _available_devices.find(current)
	var next: String = str(_available_devices[(index + 1) % _available_devices.size()])
	_bind_device(id, next)


func _refresh_devices() -> void:
	var available := InputRouter.connected_devices()
	if available == _available_devices:
		return
	_available_devices = available
	var changed := false
	for id in human_device.keys():
		var current: String = human_device[id]
		if available.has(current):
			continue
		var occupied := human_device.values()
		occupied.erase(current)
		var next := InputRouter.replacement_device(available, occupied, OS.has_feature("mobile"))
		if current != next:
			_bind_device(int(id), next)
			changed = true
	_update_device_button()
	if changed:
		pause_from_app()
		hud.flash("", "Controle alterado. Continue quando estiver pronto.", 2.0)


func _input(event: InputEvent) -> void:
	if not loading_complete:
		return
	var gameplay := not paused and not done and not in_replay and sim != null and sim.phase != C.PH_TRAFFIC and match_intro == null
	if event is InputEventJoypadButton:
		var joy := event as InputEventJoypadButton
		var dev := "joy%d" % joy.device
		if devices.has(dev):
			router.queue_joy_button(dev, joy.button_index, joy.pressed, gameplay)
	elif event is InputEventJoypadMotion:
		var motion := event as InputEventJoypadMotion
		var dev := "joy%d" % motion.device
		if devices.has(dev):
			router.queue_joy_axis(dev, motion.axis, motion.axis_value, gameplay)


func _process_body(dt: float) -> void:
	arena.set_crowd_context(paused or in_replay, sim.phase == C.PH_TRAFFIC and not in_replay)
	if not paused and not done and not in_replay and match_intro == null and match_finale == null and sim.phase in [C.PH_PLAY, C.PH_GOAL]:
		effects.advance(dt)
	else:
		effects.clear()
	_device_check_t -= dt
	if _device_check_t <= 0.0:
		_device_check_t = 0.35
		if not done:
			_refresh_devices()
	router.poll(devices)
	# The first two staged frames warm the real scene under the loading
	# cover. Neither the introduction nor the match clock may advance.
	if MatchIntroPlan.covered(bool(cfg.get("staged_loading", false)), _frame_no):
		if match_intro != null:
			_present_match_intro(0.0)
		else:
			_pose_from_sim(1.0, 0.0)
		router.discard_actions(devices)
		return
	var pause_edge := false
	for dev in devices:
		if router.pause_pressed(dev):
			pause_edge = true
	if match_intro != null:
		# Do not route a skip into the first kick or a pause command.
		if pause_edge or Input.is_action_just_pressed("ui_cancel") or router.any_button_pressed(devices):
			_finish_match_intro()
		else:
			_present_match_intro(dt)
		return
	if match_finale != null:
		if pause_edge or Input.is_action_just_pressed("ui_cancel") or router.any_button_pressed(devices):
			_finish_fulltime_presentation()
		else:
			_present_match_finale(dt)
		return
	if highlight_replaying:
		_present_highlight(dt, pause_edge or Input.is_action_just_pressed("ui_cancel"))
		return
	# Escape can also be ui_cancel. Resolve both as a single pause request.
	if not done and (pause_edge or (paused and Input.is_action_just_pressed("ui_cancel"))):
		if in_replay:
			_end_replay()
		else:
			_toggle_pause()
	if not paused and not done and not in_replay and _camera_key():
		_cycle_camera()
	if in_replay:
		replay_pos += dt * 60.0 * REPLAY_SPEED
		if router.any_button_pressed(devices) and replay_pos > 30.0:
			_end_replay()
		elif replay_pos >= replay_frames.size() - 1:
			_end_replay()
		else:
			var index := int(replay_pos)
			var frame := MatchSim.interpolate_replay(replay_frames[index], replay_frames[index + 1], replay_pos - float(index), views.size())
			_pose_from_snapshot(frame, dt * REPLAY_SPEED)
	else:
		var f := Engine.get_physics_interpolation_fraction() if not (paused or done) else 1.0
		var tp := Time.get_ticks_usec() if _profiling else 0
		_pose_from_sim(f, dt)
		if _profiling:
			_mark("pose", tp)
	# Camera-facing decorative barriers must not obscure the field.
	if arena.near_stand != null:
		arena.near_stand.hide()
	var bp := ball_view.mesh.position
	var traffic_now := sim.phase == C.PH_TRAFFIC and not in_replay
	if touch:
		touch.visible = human_device.values().has("touch") and not paused and not done and not in_replay and not traffic_now
		touch.set_camera_look(_orbit_active())
	hud.set_touch_controls_active(touch != null and touch.visible)
	if touch != null and touch.visible:
		_update_touch_feedback()
	if paused or done or in_replay or traffic_now:
		router.discard_actions(devices)
	hud.update_interruption(in_replay and not done, traffic_now and not paused and not done)
	if traffic_car != null:
		traffic_car.present(traffic_now, sim.traffic_car_x(0), sim.traffic_vehicle_direction(0), sim.traffic_car_z(0))
	if second_traffic_car != null:
		second_traffic_car.present(traffic_now and sim.traffic_count == 2, sim.traffic_car_x(1), sim.traffic_vehicle_direction(1), sim.traffic_car_z(1))
	if arena.neighborhood_near != null:
		arena.neighborhood_near.hide()
	_update_orbit_look(dt)
	_frame_live_camera(bp, traffic_now, dt if in_replay or (not paused and not done) else 0.0)
	_update_mouse_anchor()
	var cp := OS.get_environment("OP_CAMPOS")
	if cp != "":
		var v := cp.split_floats(",")
		cam.look_at_from_position(Vector3(v[0], v[1], v[2]), Vector3(v[3], v[4], v[5]), Vector3.UP)
	if commentary != null:
		if not paused or (in_replay and not commentary.director.active.is_empty()):
			commentary.update(dt)
		hud.show_commentary(commentary.caption() if not paused or in_replay else "")
		sfx.set_commentary_duck(commentary.speaking(), dt)
	sfx.update_environment(sim, dt, paused, in_replay, done)
	hud.update_hud(sim, dt)
	if practice_coach != null:
		var dev := str(human_device.get(practice_coach.human_id, ""))
		var show_lesson := not paused and not done and not in_replay and (not practice_coach.completed() or practice_coach.completion_time > 0.0)
		hud.show_training(practice_coach.heading(), practice_coach.instruction(sim, dev, Game.settings), show_lesson, practice_coach.completed() or practice_coach.success_time > 0.0)
	elif career_drill != null:
		hud.show_training(career_drill.heading(), career_drill.instruction(sim), not paused and not done and not in_replay, career_drill.completed())
		if career_drill.precision:
			_update_precision_target()
		if career_drill.passing:
			_update_pass_markers()
		if career_drill.defending:
			_update_defense_marker()
		if career_drill.agility:
			_update_agility_course()
	hud.update_traffic(sim, not paused and not done and not in_replay)
	_update_power()
	hud.update_combat(sim, cam, views, not in_replay and not paused and not done and not traffic_now)
	hud.update_ability(sim, not in_replay and not paused and not done and not traffic_now)
	hud.update_radar(sim, not in_replay and not paused and not done and not traffic_now and bool(Game.settings.get("radar_visible", true)), dt, cam)
	hud.update_play_guide(sim, cam, views, bp, not in_replay and not paused and not done and not traffic_now and sim.phase == C.PH_PLAY and not sim.humans.is_empty(), Game.settings.get("pass_indicator", true))
	if not in_replay:
		ball_view.set_fire(not paused and not done and sim.phase == C.PH_PLAY and sim.shot_live and sim.ball.owner < 0 and fire_touch == sim.touch_id, dt)


var _cam_key_prev := false


func _camera_key() -> bool:
	var down := Input.is_physical_key_pressed(KEY_C)
	for j in Input.get_connected_joypads():
		if Input.is_joy_button_pressed(j, JOY_BUTTON_BACK):
			down = true
	var edge := down and not _cam_key_prev
	_cam_key_prev = down
	return edge


func _pose_from_sim(f: float, dt: float) -> void:
	if sim.phase == C.PH_TRAFFIC:
		_pose_traffic(dt)
		return
	var continuous := prev_phase == sim.phase
	var bp := KickPresentation.live_ball_position(prev_ball, sim.ball.pos, f, continuous)
	var held := false
	for i in sim.players.size():
		var p := sim.players[i] as SimPlayer
		var v := views[i] as PlayerView
		v.visible = p.active
		if not p.active:
			continue
		var old_position: Vector2 = prev_pos[i]
		var blend := KickPresentation.player_blend(old_position, p.pos, f, continuous)
		var pos := old_position.lerp(p.pos, blend)
		if sim.phase != C.PH_PLAY:
			v.clear_transient_pose()
		v.combat_blocking = sim.phase == C.PH_PLAY and sim.street_combat and p.blocking
		v.set_feint_sample(p.skill_t if sim.phase == C.PH_PLAY and p.state == C.ST_RUN else 0.0, p.skill_kind, p.skill_side, p.skill_dribble)
		var winding_fire := p.power_kind == C.POWER_FIRE and p.state == C.ST_KICK and p.kick_t > 0.0 and p.pending_kind == "fire_shot" and sim.ball.owner == p.index
		var ability_on := p.power_t > 0.0 or winding_fire
		var before: Vector4 = prev_pose[i]
		var facing := lerp_angle(before.x, p.facing.angle(), blend)
		var speed := lerpf(before.y, p.vel.length(), blend)
		var state_time := KickPresentation.state_time(before, p.state, p.state_t, blend)
		var contact_ball := bp if sim.phase == C.PH_PLAY and sim.ball.owner == i and p.state == C.ST_RUN else Vector3.INF
		v.pose(pos, facing, p.state, p.anim, speed, state_time, 0.0 if paused or done else dt, contact_ball)
		v.set_power_visual(sim.street_combat and sim.phase == C.PH_PLAY and ability_on and not paused and not done, speed, dt)
		var slot := -1
		if p.human >= 0:
			slot = _human_slot(p.human)
		v.set_controller(slot)
		if sim.ball.owner == i and p.state == C.ST_HOLD:
			bp = v.hands_pos()
			held = true
	ball_view.show_at(bp, sim.ball.vel, 0.0 if paused or done else dt, held)


func _human_slot(id: int) -> int:
	for i in sim.humans.size():
		if sim.humans[i]["id"] == id:
			return int(sim.humans[i]["id"])
	return -1


func _pose_traffic(dt: float) -> void:
	var elapsed := sim.traffic_elapsed()
	var moving_aside := elapsed < C.TRAFFIC_CLEAR_TIME
	var coming_back := elapsed >= C.TRAFFIC_CLEAR_TIME + C.TRAFFIC_DRIVE_TIME
	for i in sim.players.size():
		var p := sim.players[i] as SimPlayer
		var v := views[i] as PlayerView
		v.visible = p.active
		if not p.active:
			continue
		var display_pos := sim.traffic_player_position(p.pos)
		var side := -1.0 if p.pos.y < 0.0 else 1.0
		var walking := (moving_aside or coming_back) and absf(p.pos.y) < C.TRAFFIC_CLEAR_RADIUS
		var face := Vector2(0.0, -side if coming_back else side).angle() if walking else p.facing.angle()
		v.clear_transient_pose()
		v.set_power_visual(false)
		v.pose(display_pos, face, C.ST_RUN, 0, 2.5 if walking else 0.0, 0.0, 0.0 if paused else dt)
		v.set_controller(_human_slot(p.human) if p.human >= 0 else -1)
	var bp := sim.ball.pos
	if sim.ball.owner >= 0:
		var p := sim.players[sim.ball.owner] as SimPlayer
		var shifted := sim.traffic_player_position(p.pos) - p.pos
		bp += C.v3(shifted)
	else:
		var ball_ground := Vector2(bp.x, bp.z)
		bp += C.v3(sim.traffic_player_position(ball_ground) - ball_ground)
	ball_view.show_at(bp, Vector3.ZERO, 0.0)


func _pose_from_snapshot(s: PackedFloat32Array, dt: float) -> void:
	var bp := Vector3(s[0], s[1], s[2])
	var effect_offset := MatchSim.replay_effect_offset(views.size())
	var effects := MatchSim.replay_has_effects(s, views.size())
	var skills := MatchSim.replay_has_skills(s, views.size())
	var skill_offset := MatchSim.replay_skill_offset(views.size())
	var velocity := Vector3.ZERO
	var owner := -1
	var held := false
	var fire := false
	if effects:
		fire = s[effect_offset] > 0.5
		owner = int(s[effect_offset + 1])
		velocity = Vector3(s[effect_offset + 2], s[effect_offset + 3], s[effect_offset + 4])
	var i := MatchSim.REPLAY_HEADER
	for k in views.size():
		var v := views[k] as PlayerView
		var e := effect_offset + MatchSim.REPLAY_EFFECT_HEADER + k * MatchSim.REPLAY_EFFECT_STRIDE
		v.visible = v.model != null and (s[e] > 0.5 if effects else (sim.players[k] as SimPlayer).active)
		if v.visible:
			v.combat_blocking = effects and s[e + 2] > 0.5
			if skills:
				var skill := skill_offset + k * MatchSim.REPLAY_SKILL_STRIDE
				v.set_feint_sample(s[skill], int(s[skill + 1]), s[skill + 2], s[skill + 3] > 0.5)
			else:
				v.set_feint_sample(0.0, SkillTechnique.LEGACY, 1.0, false)
			var contact_ball := bp if owner == k and int(s[i + 3]) == C.ST_RUN else Vector3.INF
			v.pose(Vector2(s[i], s[i + 1]), s[i + 2], int(s[i + 3]), int(s[i + 4]), s[i + 5], s[i + 6], dt, contact_ball)
			v.set_power_visual(effects and s[e + 1] > 0.5, s[i + 5], dt)
			v.set_controller(-1)
			if owner == k and int(s[i + 3]) == C.ST_HOLD:
				bp = v.hands_pos()
				held = true
		i += MatchSim.REPLAY_PLAYER_STRIDE
	ball_view.show_at(bp, velocity, dt, held)
	ball_view.set_fire(fire, dt)


func _reset_replay_presentation() -> void:
	if effects != null:
		effects.clear()
	ball_view.reset_motion()
	ball_view.set_fire(false)
	cam.shake = 0.0
	for obj in views:
		var v := obj as PlayerView
		if v.model != null:
			v.reset_presentation()


func _build_precision_target() -> void:
	precision_target = Node3D.new()
	add_child(precision_target)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = Color("facc15")
	for i in 4:
		var bar := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.035, 0.06 if i >= 2 else 1.95, 2.0 if i >= 2 else 0.06)
		bar.mesh = mesh
		bar.material_override = material
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		precision_target.add_child(bar)
		bar.position = Vector3(0.0, 0.12 if i == 2 else (2.07 if i == 3 else 1.095), -1.0 if i == 0 else (1.0 if i == 1 else 0.0))
	precision_cursor = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.13
	sphere.height = 0.26
	precision_cursor.mesh = sphere
	var cursor_material := StandardMaterial3D.new()
	cursor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cursor_material.albedo_color = Color("67e8f9")
	precision_cursor.material_override = cursor_material
	precision_cursor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(precision_cursor)
	precision_target.hide()
	precision_cursor.hide()


func _update_precision_target() -> void:
	if precision_target == null or precision_cursor == null:
		return
	var active := career_drill.prepared and not done and not paused
	precision_target.visible = active
	precision_cursor.visible = active and not career_drill.released
	if not active:
		return
	var profile := CareerDrill.finishing_profile(career_drill.outcomes.size(), career_drill.difficulty)
	precision_target.position = Vector3(sim.goal_pos(0).x + 0.04, 0.0, float(profile["target_z"]))
	precision_target.scale = Vector3(1.0, 1.0, float(profile["half_width"]))
	precision_cursor.position = Vector3(sim.goal_pos(0).x - 0.15, 0.25, sim.finishing_aim_z)


func _make_pass_marker(color: Color, radius: float) -> MeshInstance3D:
	var marker := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	marker.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	marker.material_override = material
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	marker.hide()
	return marker


func _update_pass_markers() -> void:
	var active := career_drill.prepared and not paused and not done
	passing_marker.visible = active and sim.passing_receiver >= 0
	passing_cursor.visible = active and not career_drill.released and sim.passing_choice >= 0
	if passing_marker.visible:
		passing_marker.position = (views[sim.passing_receiver] as PlayerView).position + Vector3.UP * 2.6
	if passing_cursor.visible:
		passing_cursor.position = (views[sim.passing_choice] as PlayerView).position + Vector3.UP * 3.1


func _update_defense_marker() -> void:
	if defense_marker == null:
		return
	defense_marker.visible = career_drill.prepared and not paused and not done
	if defense_marker.visible:
		var target := sim.defense_receiver if career_drill.released else sim.defense_carrier
		defense_marker.position = (views[target] as PlayerView).position + Vector3.UP * 2.6


func _agility_mesh(at: Vector2, radius: float, height: float, top: float, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.bottom_radius = radius
	mesh.top_radius = top
	mesh.height = height
	mesh.radial_segments = 20
	node.mesh = mesh
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	node.position = C.v3(at, 0.025 + height * 0.5)
	node.hide()
	return node


func _build_agility_course() -> void:
	var keeper := career_drill.slot == 0
	var radius := CareerDrill.agility_radius(career_drill.difficulty)
	for gate in CareerDrill.agility_gates(keeper):
		agility_gate_meshes.append(_agility_mesh(gate, radius, 0.025, radius, Color("67e8f9")))
	for cone in CareerDrill.agility_cones(keeper):
		agility_cone_meshes.append(_agility_mesh(cone, CareerDrill.AGILITY_CONE_R, 0.65, 0.04, Color("fb923c")))


func _update_agility_course() -> void:
	var active := career_drill.prepared and not paused and not done
	var step := int(career_drill.progress)
	for i in agility_gate_meshes.size():
		var node := agility_gate_meshes[i]
		node.visible = active
		if agility_marker_step != step:
			var material := node.material_override as StandardMaterial3D
			material.albedo_color = Color("86efac") if i < step else (Color("facc15") if i == step else Color("67e8f9"))
	agility_marker_step = step
	for i in agility_cone_meshes.size():
		var node := agility_cone_meshes[i]
		node.visible = active
		var material := node.material_override as StandardMaterial3D
		var color := Color("b91c1c") if career_drill.agility_contacts.has(i) else Color("fb923c")
		if material.albedo_color != color:
			material.albedo_color = color


func _camera_human_count() -> int:
	# Specialist career drills retain their dedicated framing.
	return 0 if career_drill != null else sim.humans.size()


func _orbit_active() -> bool:
	return cam != null and cam.mode == CameraRig.CAM_ORBIT and _camera_human_count() == 1 and sim.phase != C.PH_TRAFFIC and not paused and not done and not in_replay and match_intro == null and match_finale == null and _personal_subject() >= 0


func _orbit_drag(amount: float) -> void:
	if _orbit_active():
		cam.turn_orbit(amount)


var _orbit_reset_held := false
var _orbit_reset_device := ""


func _recenter_orbit() -> void:
	if _orbit_active():
		cam.request_orbit_recenter()


func _update_orbit_look(dt: float) -> void:
	# Sample reset even in the pause/shared view. Holding a reset control
	# when entering the orbital view must not create an artificial edge.
	var device := str(human_device.get(sim.humans[0]["id"], "")) if _camera_human_count() == 1 else ""
	var same_device := device == _orbit_reset_device
	var held := false
	var amount := 0.0
	if device.begins_with("joy"):
		var id := int(device.substr(3))
		if Input.get_connected_joypads().has(id):
			var raw := Vector2(Input.get_joy_axis(id, JOY_AXIS_RIGHT_X), Input.get_joy_axis(id, JOY_AXIS_RIGHT_Y))
			held = CameraRig.orbit_recenter_held(raw, same_device and _orbit_reset_held)
			amount = InputRouter.controller_stick(Vector2(raw.x, 0.0), float(Game.settings.get("pad_deadzone", 0.2))).x
			if held:
				amount = 0.0
	elif device in ["kb1", "kb2", "mouse"]:
		held = Input.is_physical_key_pressed(KEY_H)
		amount = float(Input.is_physical_key_pressed(KEY_M)) - float(Input.is_physical_key_pressed(KEY_N))
	var reset_edge := same_device and held and not _orbit_reset_held
	_orbit_reset_held = held
	_orbit_reset_device = device
	if not _orbit_active():
		return
	if amount != 0.0:
		cam.turn_orbit(amount * 2.6 * clampf(dt, 0.0, 0.1))
	elif reset_edge:
		cam.request_orbit_recenter()
	cam.advance_orbit_recenter(dt)


func _personal_subject() -> int:
	if _camera_human_count() != 1:
		return -1
	var index := int(sim.humans[0]["player"])
	if index < 0 or index >= sim.players.size():
		return -1
	var athlete := sim.players[index] as SimPlayer
	return index if athlete.active and athlete.human == int(sim.humans[0]["id"]) else -1


func _frame_live_camera(bp: Vector3, traffic_now: bool, dt: float, immediate: bool = false) -> void:
	var subject := -1
	if CameraRig.personal_mode(cam.mode) and not cam.keeper_view and not in_replay and not done and not traffic_now and match_intro == null and match_finale == null:
		subject = _personal_subject()
	if subject >= 0:
		var athlete := sim.players[subject] as SimPlayer
		var view := views[subject] as PlayerView
		cam.frame_personal(cam.mode, view.global_position, sim.attack_dir(athlete.team), subject, dt, immediate, bp if sim.phase == C.PH_PLAY else Vector3.INF)
		arena.set_personal_camera_scenery(CameraRig.personal_safe_point(sim.field_type, cam.global_position))
		# The next live/replay pose restores active visibility on every sample.
		if cam.mode == CameraRig.CAM_FIRST_PERSON:
			view.hide()
		return
	var framing_mode := CameraRig.CAM_TACTICAL if traffic_now else (CameraRig.CAM_BROADCAST if CameraRig.personal_mode(cam.mode) else -1)
	cam.frame_action(_camera_points(bp, traffic_now), dt, immediate, framing_mode)
	arena.set_personal_camera_scenery(false)


func _camera_points(bp: Vector3, traffic_now: bool) -> PackedVector3Array:
	if career_drill != null and career_drill.agility and career_drill.prepared and not in_replay:
		var keeper := career_drill.slot == 0
		var runner := sim.players[career_drill.slot] as SimPlayer
		var points := PackedVector3Array([C.v3(runner.pos, 0.0), C.v3(runner.pos, 2.4)])
		for gate in CareerDrill.agility_gates(keeper):
			points.append(C.v3(gate + Vector2(-1.2, -1.2), 0.0))
			points.append(C.v3(gate + Vector2(1.2, 1.2), 1.8))
		points.append(C.v3(CareerDrill.agility_start(keeper), 0.0))
		if not keeper:
			points.append(bp)
		return points
	if career_drill != null and career_drill.defending and career_drill.prepared and not in_replay and cam.mode != CameraRig.CAM_TOP:
		var points := PackedVector3Array([bp])
		var actors := [career_drill.slot, sim.defense_carrier]
		if sim.defense_pass_trial:
			actors.append(sim.defense_receiver)
		for i in actors:
			var athlete := sim.players[i] as SimPlayer
			for z: float in [-1.5, 1.5]:
				points.append(C.v3(athlete.pos + Vector2(0.0, z), 0.0))
				points.append(C.v3(athlete.pos + Vector2(0.0, z), 3.0))
		return points
	if career_drill != null and career_drill.passing and sim.passing_receiver >= 0 and not in_replay:
		var points := PackedVector3Array([bp, C.v3(sim.passing_origin, 0.0)])
		for i in [career_drill.slot, sim.passing_receiver, sim.passing_decoy, sim.passing_defender]:
			if i < 0:
				continue
			var athlete := sim.players[i] as SimPlayer
			points.append(C.v3(athlete.pos, 0.0))
			points.append(C.v3(athlete.pos, 3.4))
		for z: float in [-5.5, 5.5]:
			points.append(C.v3(sim.passing_origin + Vector2(0.0, z), 0.0))
			points.append(C.v3(sim.passing_origin + Vector2(sim.passing_distance + 2.0, z), 0.0))
		return points
	if cam.keeper_view and career_drill != null and career_drill.precision:
		return CameraRig.finishing_points(sim.goal_pos(0), (sim.players[career_drill.slot] as SimPlayer).pos, bp)
	if cam.keeper_view and career_drill != null and career_drill.passing:
		return PackedVector3Array([bp, bp + Vector3(10.0, 2.2, 5.0), bp + Vector3(10.0, 0.0, -5.0)])
	if cam.keeper_view:
		return CameraRig.keeper_points(sim.own_goal(0), sim.keeper(0).pos, bp)
	if traffic_now or cam.mode in [CameraRig.CAM_TOP, CameraRig.CAM_TACTICAL]:
		var full := CameraRig.traffic_district_points() if traffic_now and sim.field_type == C.FIELD_STREET else CameraRig.field_points(sim.field_type, traffic_now)
		full.append(bp)
		return full
	var points := PackedVector3Array([bp, Vector3(bp.x, 0, bp.z)])
	if not in_replay and not paused and not done:
		var interest := CameraRig.shot_interest(sim)
		if interest.is_finite():
			points.append(interest)
			points.append(Vector3(interest.x, 0.0, interest.z))
	var street := sim.field_type == C.FIELD_STREET
	var close := cam.mode == CameraRig.CAM_LOW
	var x_radius := 4.0 if close else (4.8 if street else 6.0)
	var z_radius := 2.2 if street else (2.7 if close else 3.4)
	if cam.mode == CameraRig.CAM_LONGITUDINAL:
		x_radius = 6.5 if street else 8.5
		z_radius = 3.8 if street else 6.0
	# Frame the local play rather than a large fixed block of the field.
	# Lead the rolling ball slightly, keeping the actual ball in frame.
	var lead := Vector2.ZERO
	if not in_replay and sim.phase == C.PH_PLAY:
		lead = Vector2(sim.ball.vel.x, sim.ball.vel.z) * 0.13
		lead.x = clampf(lead.x, -2.0, 2.0)
		lead.y = clampf(lead.y, -0.85, 0.85)
		if sim.ball.owner >= 0:
			lead *= 0.6
	for dx: float in [-x_radius, x_radius]:
		for dz: float in [-z_radius, z_radius]:
			points.append(Vector3(clampf(bp.x + lead.x + dx, -sim.half_length(), sim.half_length()), 0.0, clampf(bp.z + lead.y + dz, -sim.half_width(), sim.half_width())))
	var nearby: Array = []
	for i in views.size():
		var v := views[i] as PlayerView
		if not v.visible:
			continue
		var pos := v.position
		var p := sim.players[i] as SimPlayer
		# Never lose the controlled player or the ball, including in individual
		# play. An unusually distant controlled player may require a wider shot.
		if not in_replay and p.human >= 0:
			points.append(pos)
			points.append(pos + Vector3.UP * CameraRig.PLAYER_HEIGHT)
		var distance := Vector2(pos.x - bp.x, pos.z - bp.z).length_squared()
		nearby.append([distance, pos, p.team])
	nearby.sort_custom(func(a, b): return a[0] < b[0])
	var local_count := 0
	var included_teams := []
	var limit := (6.0 if close else (7.5 if street else 9.0))
	if cam.mode == CameraRig.CAM_LONGITUDINAL:
		limit = 10.0 if street else 12.0
	for item in nearby:
		var dist: float = item[0]
		if dist > limit * limit:
			break
		var team: int = item[2]
		if local_count >= (3 if close else 4) and included_teams.has(team):
			continue
		var pos: Vector3 = item[1]
		points.append(pos)
		points.append(pos + Vector3.UP * CameraRig.PLAYER_HEIGHT)
		local_count += 1
		if not included_teams.has(team):
			included_teams.append(team)
		if local_count >= 5:
			break
	# A real pass receiver near the play should be visible before the handoff.
	if not in_replay:
		var receiver := sim.visible_pass_receiver()
		if receiver >= 0 and receiver < views.size():
			var v := views[receiver] as PlayerView
			if v.visible and Vector2(v.position.x - bp.x, v.position.z - bp.z).length() <= limit + 2.0:
				points.append(v.position)
				points.append(v.position + Vector3.UP * CameraRig.PLAYER_HEIGHT)
	for side: float in [-1.0, 1.0]:
		if absf(bp.x - side * sim.half_length()) < x_radius + 1.0:
			var depth := 0.0 if street else C.GOAL_DEPTH
			var width := C.goal_half_width(sim.field_type)
			for z: float in [-width, width]:
				points.append(Vector3(side * sim.half_length(), 0.0, z))
				points.append(Vector3(side * sim.half_length(), C.goal_height(sim.field_type), z))
				points.append(Vector3(side * (sim.half_length() + depth), C.goal_height(sim.field_type), z))
	return points


func _update_touch_feedback() -> void:
	if touch == null:
		return
	for human in sim.humans:
		if human_device.get(human["id"], "") != "touch" or int(human["player"]) < 0:
			continue
		var p := sim.players[int(human["player"])] as SimPlayer
		var charge := clampf(p.charge_t / C.SHOT_CHARGE_TIME, 0.0, 1.0) if p.charge_t >= 0.0 else -1.0
		var energy := p.power_energy / C.POWER_MAX if sim.street_combat else -1.0
		var ready := sim.power_status(p) == "ready"
		touch.set_feedback(charge, energy, ready)
		return
	touch.set_feedback(-1.0, -1.0, false)


func _update_power() -> void:
	if sim.phase == C.PH_TRAFFIC or paused or done or in_replay:
		hud.show_power(Vector2.ZERO, -1.0)
		return
	var shown := false
	for h in sim.humans:
		var idx: int = h["player"]
		if idx < 0:
			continue
		var p := sim.players[idx] as SimPlayer
		if p.charge_t >= 0.0 and not in_replay:
			var point: Vector3 = views[idx].position + Vector3(0, 2.3, 0)
			var sp := cam.unproject_position(point)
			if cam.player_subject == idx and (cam.mode == CameraRig.CAM_FIRST_PERSON or cam.is_position_behind(point) or not hud._safe_area().grow(-60.0).has_point(sp)):
				var safe := hud._safe_area()
				sp = Vector2(safe.get_center().x, safe.get_center().y + safe.size.y * 0.22)
			hud.show_power(sp, minf(p.charge_t / C.SHOT_CHARGE_TIME, 1.0))
			shown = true
	if not shown:
		hud.show_power(Vector2.ZERO, -1.0)


func _play_highlight(id: int) -> void:
	if not done or result_emitted or in_replay or match_finale != null or hud.ft_panel == null:
		return
	var frames := highlights.frames_for(id)
	if frames.size() < MatchHighlights.MIN_FRAMES:
		return
	var title := "Melhor momento"
	for row in highlights.summary():
		if int(row["id"]) == id:
			title = "%s · %s" % [MatchReport.time_text(float(row["time"])), row["title"]]
			break
	highlight_replaying = true
	highlight_hold = 0.0
	_start_replay(frames)
	hud.show_highlight_replay(true, title)
	if commentary != null:
		commentary.stop_lines()


func _present_highlight(dt: float, cancel: bool) -> void:
	if cancel or (replay_pos > 30.0 and router.any_button_pressed(devices)):
		_end_replay()
		return
	var step := clampf(dt, 0.0, 0.1)
	replay_pos = minf(float(replay_frames.size() - 1), replay_pos + step * 60.0 * REPLAY_SPEED)
	var index := mini(int(replay_pos), replay_frames.size() - 2)
	var frame := MatchSim.interpolate_replay(replay_frames[index], replay_frames[index + 1], replay_pos - float(index), views.size())
	_pose_from_snapshot(frame, step * REPLAY_SPEED if replay_pos < replay_frames.size() - 1 else 0.0)
	cam.frame_action(_camera_points(ball_view.mesh.position, false), step)
	router.discard_actions(devices)
	if replay_pos >= replay_frames.size() - 1:
		highlight_hold += step
		if highlight_hold >= 0.65:
			_end_replay()


func _start_replay(frames: Array) -> void:
	if frames.size() < 30:
		return
	_clear_gameplay_inputs()
	if touch != null:
		touch.hide()
	replay_frames = frames
	replay_pos = 0.0
	in_replay = true
	sfx.reset_footsteps()
	if commentary != null:
		commentary.begin_replay(not paused)
	hud.replay_lbl.visible = true
	replay_cam_saved = cam.mode
	cam.mode = CameraRig.CAM_LOW if cam.mode != CameraRig.CAM_LOW else CameraRig.CAM_BROADCAST
	_reset_replay_presentation()
	var s: PackedFloat32Array = frames[0]
	_pose_from_snapshot(s, 0.0)
	cam.snap_to(Vector3(s[0], 0, s[2]))
	cam.frame_action(_camera_points(ball_view.mesh.position, false), 0.0, true)
	arena.set_personal_camera_scenery(false)
	if OS.get_environment("OP_SHOT_ON") == "replay":
		Game.capture_in(90)


func _end_replay() -> void:
	var was_highlight := highlight_replaying
	highlight_replaying = false
	highlight_hold = 0.0
	_clear_gameplay_inputs()
	in_replay = false
	sfx.reset_footsteps()
	hud.replay_lbl.visible = false
	cam.mode = replay_cam_saved
	if commentary != null:
		commentary.stop_lines()
	replay_frames.clear()
	_reset_replay_presentation()
	_pose_from_sim(1.0, 0.0)
	cam.snap_to(sim.ball.pos)
	_frame_live_camera(ball_view.mesh.position, sim.phase == C.PH_TRAFFIC, 0.0, true)
	hud.update_interruption(false, false)
	if was_highlight:
		hud.show_highlight_replay(false)
		hud.show_commentary("")
		arena.set_crowd_context(false, false)
	elif paused:
		hud.show_pause(true, _camera_name())


func _manual_replay() -> void:
	var frames := sim.replay_frames(6.0)
	if frames.size() < 30:
		return
	hud.show_pause(false, "")
	_start_replay(frames)


func _request_training_ball() -> void:
	if practice_coach == null or done or not paused:
		return
	practice_coach.request_ball_reset()
	_toggle_pause()


func _reset_training_ball() -> void:
	# Only guided practice requests this reset. Use the original kickoff
	# pipeline to return possession to the practicing team. No resource
	# refill, score change, teleport command in a normal match, or RNG roll.
	_clear_gameplay_inputs()
	sim.start_kickoff(0)
	replay_pending = false
	fire_touch = -1
	_reset_replay_presentation()
	hud.flash("REPOSIÇÃO", "", 0.9)
	cam.snap_to(sim.ball.pos)


func _clear_gameplay_inputs() -> void:
	rumble.stop_all()
	if touch != null:
		touch.reset_input()
	router.discard_actions(devices)
	sim.clear_human_commands()


func _toggle_pause() -> void:
	if match_intro != null:
		_finish_match_intro()
		return
	if done:
		return
	if in_replay:
		_end_replay()
		return
	if paused and hud.close_camera_menu():
		_clear_gameplay_inputs()
		return
	if paused and human_device.values().has(""):
		hud.flash("", "Conecte um controle para continuar.", 2.0)
		return
	paused = not paused
	if paused:
		effects.clear()
		cam.shake = 0.0
	if sfx != null:
		sfx.pause_audio(paused)
	if paused and commentary != null:
		commentary.stop_lines()
	_clear_gameplay_inputs()
	if touch != null:
		touch.visible = human_device.values().has("touch") and not paused and sim.phase != C.PH_TRAFFIC
	hud.show_pause(paused, _camera_name())


func _cycle_career_tactic() -> void:
	if sim == null or hud == null or not paused or done or in_replay or match_intro != null or match_finale != null:
		return
	var next := (sim.career_user_style + 1) % ClubTactics.NAMES.size()
	if sim.change_career_tactic(next):
		_clear_gameplay_inputs()
		hud.set_career_tactic_choice(sim.can_change_career_tactic(), sim.career_user_style)
		# Keep the menu and its focus intact. The saved pre-match preference
		# remains unchanged; this instruction lasts only for this fixture.


func _camera_name() -> String:
	if cam.keeper_view and career_drill != null and career_drill.passing:
		return "Atrás do passador"
	return ("Atrás do cobrador" if career_drill != null and career_drill.precision else "Atrás do goleiro") if cam.keeper_view else CameraRig.name_for(cam.mode)


func _special_camera_drill() -> bool:
	return career_drill != null and (career_drill.sequence or career_drill.precision or career_drill.passing)


func _open_camera_menu() -> void:
	if not paused or in_replay or done or match_intro != null or match_finale != null:
		return
	if _special_camera_drill():
		_cycle_camera()
		return
	_clear_gameplay_inputs()
	hud.show_camera_menu(CameraRig.modes_for(sim.field_type, _camera_human_count()), cam.mode)


func _select_camera_mode(mode: int) -> void:
	if not paused or not hud.camera_menu_open() or in_replay or done or match_intro != null or match_finale != null or _special_camera_drill():
		return
	if not CameraRig.modes_for(sim.field_type, _camera_human_count()).has(mode):
		return
	hud.close_camera_menu()
	if mode != cam.mode:
		_apply_camera_mode(mode)


func _cycle_camera() -> void:
	if in_replay or done or match_intro != null or match_finale != null:
		return
	if _special_camera_drill():
		cam.keeper_view = not cam.keeper_view
		cam.shake = 0.0
		cam.frame_action(_camera_points(sim.ball.pos, false), 0.0, true)
		_clear_gameplay_inputs()
		hud.flash("", "Câmera: " + _camera_name(), 1.0)
		if paused:
			hud.show_pause(true, _camera_name())
		return
	_apply_camera_mode(CameraRig.next_mode(sim.field_type, cam.mode, _camera_human_count()))


func _apply_camera_mode(mode: int) -> void:
	if not CameraRig.modes_for(sim.field_type, _camera_human_count()).has(mode):
		return
	cam.orbit_recentering = false
	cam.mode = mode
	_pose_from_sim(1.0, 0.0)
	_frame_live_camera(ball_view.mesh.position, sim.phase == C.PH_TRAFFIC, 0.0, true)
	_update_mouse_anchor()
	_clear_gameplay_inputs()
	var notice := "Câmera: " + _camera_name()
	if cam.mode == CameraRig.CAM_ORBIT:
		notice += " · Girar N/M · Centralizar H"
	hud.flash("", notice, 2.5 if cam.mode == CameraRig.CAM_ORBIT else 1.0)
	if paused:
		hud.cam_btn.text = "Câmera: " + _camera_name()
		if hud.cam_btn.is_inside_tree():
			hud.cam_btn.grab_focus()
	if Game and not in_replay and career_drill == null:
		Game.settings["camera_street" if sim.field_type == C.FIELD_STREET else "camera_court"] = cam.mode
		if sim.field_type == C.FIELD_COURT:
			Game.settings["camera"] = cam.mode
		Game.save_settings()


func _quit() -> void:
	_finish_once(true)


func _continue() -> void:
	if highlight_replaying:
		return
	_finish_once(false)


func _finish_once(aborted: bool) -> void:
	if result_emitted:
		return
	result_emitted = true
	paused = false
	done = true
	_clear_gameplay_inputs()
	if touch != null:
		touch.hide()
	var result := _result(aborted)
	# The report must be captured before discarding the transient match data.
	set_process(false)
	set_physics_process(false)
	set_process_input(false)
	_release_match_resources()
	finished.emit(result)


func _result(aborted: bool) -> Dictionary:
	return {
		"aborted": aborted,
		"score": sim.score.duplicate(),
		"winner": sim.winner(),
		"stats": sim.stats.duplicate(true),
		"pstats": sim.pstats.duplicate(true),
		"goals": sim.goals_log.duplicate(true),
		"report": MatchReport.snapshot(sim) if not aborted else {},
		"highlights": highlights.summary() if not aborted else [],
		"drill": career_drill.result() if career_drill != null and not aborted else {},
		"overtime": sim.overtime,
	}


func _update_mouse_anchor() -> void:
	## The mouse player steers towards the cursor relative to his own footballer on screen.
	VirtualPads.mouse_anchor = Vector2(-1, -1)
	for h in sim.humans:
		if human_device.get(h["id"], "") == "mouse" and h["player"] >= 0:
			var v := views[h["player"]] as PlayerView
			var c := get_viewport().get_camera_3d()
			if cam.player_subject == int(h["player"]) and cam.mode == CameraRig.CAM_FIRST_PERSON:
				VirtualPads.mouse_anchor = get_viewport().get_visible_rect().get_center()
			elif c and not c.is_position_behind(v.global_position):
				VirtualPads.mouse_anchor = c.unproject_position(v.global_position + Vector3(0, 0.9, 0))


func pause_from_app() -> void:
	if highlight_replaying:
		_end_replay()
		if sfx != null:
			sfx.pause_audio(true)
		return
	# Backgrounding a ceremony opens the report, never commits the result.
	if match_finale != null:
		_finish_fulltime_presentation()
		if commentary != null:
			commentary.stop_lines()
		if sfx != null:
			sfx.pause_audio(true)
		return
	# Both desktop focus loss and mobile backgrounding freeze gameplay.
	# If a replay is running, stop it and remain paused on the real match.
	if done or sim == null or hud == null:
		return
	if match_intro != null:
		_finish_match_intro()
	if in_replay:
		_end_replay()
	_clear_gameplay_inputs()
	paused = true
	if effects != null:
		effects.clear()
	if sfx != null:
		sfx.pause_audio(true)
	if commentary != null:
		commentary.stop_lines()
	if touch != null:
		touch.hide()
	hud.update_interruption(false, false)
	hud.show_pause(true, _camera_name())


func handle_back_request() -> void:
	if match_finale != null:
		_finish_fulltime_presentation()
		return
	if match_intro != null:
		_finish_match_intro()
		return
	if highlight_replaying:
		_end_replay()
		return
	if done:
		if hud.ft_panel != null and hud.ft_panel.is_visible_in_tree():
			_continue()
		return
	if in_replay:
		_end_replay()
		return
	_toggle_pause()


func _release_match_resources() -> void:
	if is_instance_valid(commentary):
		commentary.close()
	if is_instance_valid(sfx):
		sfx.pause_audio(true)
	replay_frames.clear()
	replay_pos = 0.0
	replay_pending = false
	in_replay = false
	highlight_replaying = false
	highlights.clear()
	if sim != null:
		sim.replay_buf.clear()
		sim.replay_head = 0


func _exit_tree() -> void:
	rumble.stop_all()
	_release_match_resources()
