extends Node
## Global app state (autoload "Game"): settings, the open career, scene switching.

const SETTINGS_PATH := "user://settings.json"

const DEFAULT_SETTINGS := {
	"volume": 0.8,
	"effects_volume": 1.0,
	"crowd_volume": 1.0,
	"ambience_volume": 0.8,
	"commentary_enabled": true,
	"commentator_enabled": true,
	"commentary_volume": 0.8,
	"commentary_subtitles": true,
	"commentary_density": "normal",
	"camera": 0,
	"camera_street": CameraRig.STREET_DEFAULT,
	"length": 180,
	"difficulty": 1,
	"replays": true,
	"match_intro": true,
	"match_finale": true,
	"auto_switch": true,
	"fullscreen": false,
	"fouls": true,
	"markers": "all",
	"pass_indicator": true,
	"touch_opacity": 0.55,
	"touch_size": 1.0,
	"touch_layout": "compact",
	"touch_button_offsets": {},
	"touch_button_styles": {},
	"radar_visible": true,
	"match_setup_profiles": {},
	"guided_practice": true,
	"training_progress": {}, # completed course revisions per field
	"steering": "stick",      # touch screen: "stick" or "tilt"
	"pad_tilt": false,        # gamepads with motion sensors steer by tilting
	"pad_deadzone": 0.20,     # radial analog-stick deadzone
	"pad_vibration": PadRumble.DEFAULT_INTENSITY,
	"pad_buttons": {},       # optional complete physical button permutation
	"phone_link": true,       # accept phones as controllers over Wi-Fi
	"graphics": "auto",       # auto / high / low
	"visual_fx": "auto",      # auto / reduced / minimal
	"camera_impacts": true,
	"fps_limit": "auto",      # auto / 30 / 45 / 60 / 120 / unlimited
	"performance_diagnostics": false, # opt-in, local reports only
}
var settings := DEFAULT_SETTINGS.duplicate(true)
var settings_status := "empty"
var settings_save_error := false
var remote: RemoteLink
var career = null          # Career, when one is open
var career_slot := 0
var career_save_error := false
var _save_warning: AcceptDialog
var _world: Array = []
var _current: Node = null
var _loading_match := false
var _pause_after_load := false
var _diagnostics: MatchDiagnostics


var _frame := 0
var _shot_path := ""
var _shot_frame := -1


var debug_flags := {}


func dbg(key: String) -> bool:
	## Debug switches for device testing: user://debug_flags.json, debug builds only.
	return OS.is_debug_build() and debug_flags.get(key, false)


func _ready() -> void:
	if OS.is_debug_build() and FileAccess.file_exists("user://debug_flags.json"):
		var d = JSON.parse_string(FileAccess.get_file_as_string("user://debug_flags.json"))
		if d is Dictionary:
			debug_flags = d
			print("OPBX debug flags ", d)
			if d.has("quit_after_s"):
				get_tree().create_timer(float(d["quit_after_s"])).timeout.connect(func():
					print("OPBX clean quit")
					get_tree().quit())
	load_settings()
	InputRouter.install_menu_bindings()
	_apply_window()
	apply_graphics()
	get_tree().quit_on_go_back = false
	start_phone_link()
	# debug capture: OP_SCREENSHOT=<png> OP_SCREENSHOT_FRAME=<n> saves frame n and quits
	_shot_path = OS.get_environment("OP_SCREENSHOT")
	var f := OS.get_environment("OP_SCREENSHOT_FRAME")
	_shot_frame = int(f) if f != "" else -1


func capture_in(frames: int) -> void:
	if _shot_path != "":
		_shot_frame = _frame + frames


var _fps_t := 0.0


func _process(dt: float) -> void:
	_frame += 1
	if _diagnostics != null and is_instance_valid(_current) and _current is MatchView:
		var match_view := _current as MatchView
		var playing := match_view.loading_complete and match_view.sim != null and match_view.sim.phase == C.PH_PLAY and not match_view.paused and not match_view.in_replay and not match_view.done and match_view.match_intro == null
		if _diagnostics.observe(playing, Time.get_ticks_usec()):
			_diagnostics.add_sample(MatchDiagnostics.monitors())
	# debug builds on phones log the frame rate for profiling over adb logcat
	if OS.is_debug_build() and OS.has_feature("mobile"):
		if _current is MatchView and (_current as MatchView)._frame_no <= 2:
			print("OPBX game process frame %d" % (_current as MatchView)._frame_no)
		_fps_t += dt
		if _fps_t > 5.0:
			_fps_t = 0.0
			print("OPBX fps %d  process %.1f ms  physics %.1f ms  draw calls %d  primitives %d" % [Engine.get_frames_per_second(), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if _shot_path != "" and _frame == _shot_frame:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_shot_path)
		print("screenshot saved: ", _shot_path)
		get_tree().quit()


func load_settings() -> void:
	var inspection := SettingsStore.inspect(SETTINGS_PATH)
	settings_status = str(inspection["status"])
	settings = SettingsStore.sanitize(inspection["data"], DEFAULT_SETTINGS)
	if settings_status == "recovered":
		push_warning("Configurações recuperadas de uma cópia local.")
	elif settings_status == "corrupt":
		push_warning("Configurações ilegíveis; usando valores padrão sem apagar os arquivos.")


func save_settings() -> bool:
	settings_save_error = not SettingsStore.save(SETTINGS_PATH, settings)
	if settings_save_error:
		push_warning("Não foi possível salvar as configurações. Os valores atuais permanecem na memória.")
	else:
		settings_status = "ok"
	return not settings_save_error


func record_training_completion(field: int) -> void:
	if PracticeCoach.mark_course_completed(settings, field):
		save_settings()


func _apply_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	# phones always run full screen (immersive: no status or navigation bar)
	var full: bool = OS.has_feature("mobile") or settings.get("fullscreen", false)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if full else DisplayServer.WINDOW_MODE_WINDOWED)


func set_fullscreen(on: bool) -> void:
	settings["fullscreen"] = on
	save_settings()
	_apply_window()


func switch_to(node: Node) -> void:
	if _current and is_instance_valid(_current):
		_current.queue_free()
	_current = node
	get_tree().root.add_child.call_deferred(node)


func show_menu(menu: Node = null) -> void:
	if menu == null:
		menu = MainMenu.new()
	switch_to(menu)


func play_match(cfg: Dictionary, on_done: Callable) -> void:
	## The calling screen is detached (not freed) so callbacks bound to it stay valid.
	## A loading card is drawn first: building the match and, on a phone's first run,
	## compiling its graphics pipelines can take a while, and a frozen menu looks like a hang.
	if _loading_match:
		return
	_loading_match = true
	_pause_after_load = false
	# Do not measure dummy-renderer FPS in automated headless tests.
	var diagnostic: MatchDiagnostics
	if bool(settings.get("performance_diagnostics", false)) and DisplayServer.get_name() != "headless":
		diagnostic = MatchDiagnostics.new()
		diagnostic.begin(Time.get_ticks_usec(), {
			"field": int(cfg.get("field_type", C.FIELD_COURT)),
			"graphics": "low" if low_graphics() else "high",
			"fps_limit": Engine.max_fps,
			"platform": OS.get_name(),
			"renderer": RenderingServer.get_current_rendering_method(),
			"version": str(ProjectSettings.get_setting("application/config/version", "")),
			"engine": str(Engine.get_version_info().get("string", "")),
		}, MatchDiagnostics.monitors())
	_diagnostics = diagnostic
	var caller := _current
	if caller and is_instance_valid(caller) and caller.is_inside_tree():
		caller.get_parent().remove_child(caller)
	_current = null
	var card := _loading_card(cfg)
	get_tree().root.add_child.call_deferred(card)
	if DisplayServer.get_name() == "headless":
		await get_tree().process_frame
		await get_tree().process_frame
	else:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	var mv := MatchView.new()
	var staged_cfg := cfg.duplicate()
	staged_cfg["staged_loading"] = true
	mv.setup(staged_cfg)
	mv.loading_progress.connect(func(message: String, fraction: float):
		if is_instance_valid(card):
			var label := card.get_node("Background/Status") as Label
			var progress := card.get_node("Background/Progress") as ProgressBar
			label.text = message
			progress.value = fraction)
	mv.finished.connect(func(result):
		if diagnostic != null:
			var report := diagnostic.finish(bool(result.get("aborted", false)), MatchDiagnostics.monitors())
			if not MatchDiagnostics.save_report(report):
				push_warning("Não foi possível salvar o diagnóstico de desempenho.")
			if _diagnostics == diagnostic:
				_diagnostics = null
		on_done.call(result)
		if caller and is_instance_valid(caller) and not caller.is_inside_tree():
			caller.queue_free())
	mv.first_frame.connect(func():
		if diagnostic != null:
			diagnostic.mark_ready(Time.get_ticks_usec(), mv.sim.surface_type, MatchDiagnostics.monitors())
		card.queue_free()
		_loading_match = false
		if _pause_after_load:
			mv.pause_from_app()
		_pause_after_load = false)
	switch_to(mv)


func _loading_card(cfg: Dictionary = {}) -> CanvasLayer:
	# A dedicated upper canvas covers the world and the match HUD until the
	# first complete frames, including on portrait phones.
	var layer := CanvasLayer.new()
	layer.layer = 100
	var c := ColorRect.new()
	c.name = "Background"
	c.color = UiTheme.BG
	layer.add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var header := UiTheme.label(MatchIntroPlan.loading_title(cfg), 20, UiTheme.ACCENT2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	c.add_child(header)
	header.set_anchor(SIDE_LEFT, 0.08)
	header.set_anchor(SIDE_RIGHT, 0.92)
	header.set_anchor(SIDE_TOP, 0.32)
	header.set_anchor(SIDE_BOTTOM, 0.32)
	header.offset_top = -48.0
	header.offset_bottom = -20.0
	var matchup := UiTheme.label(MatchIntroPlan.loading_matchup(cfg), 26, UiTheme.TEXT)
	matchup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	matchup.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	matchup.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	c.add_child(matchup)
	matchup.set_anchor(SIDE_LEFT, 0.08)
	matchup.set_anchor(SIDE_RIGHT, 0.92)
	matchup.set_anchor(SIDE_TOP, 0.32)
	matchup.set_anchor(SIDE_BOTTOM, 0.32)
	matchup.offset_top = -18.0
	matchup.offset_bottom = 22.0
	var l := UiTheme.label("Preparando a partida…", 26, UiTheme.TEXT)
	l.name = "Status"
	c.add_child(l)
	l.set_anchor(SIDE_LEFT, 0.08)
	l.set_anchor(SIDE_RIGHT, 0.92)
	l.set_anchor(SIDE_TOP, 0.5)
	l.set_anchor(SIDE_BOTTOM, 0.5)
	l.offset_top = -85.0
	l.offset_bottom = -18.0
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var bar := ProgressBar.new()
	bar.name = "Progress"
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(bar)
	bar.set_anchor(SIDE_LEFT, 0.18)
	bar.set_anchor(SIDE_RIGHT, 0.82)
	bar.set_anchor(SIDE_TOP, 0.5)
	bar.set_anchor(SIDE_BOTTOM, 0.5)
	bar.offset_top = 0.0
	bar.offset_bottom = 18.0
	return layer


func world_teams() -> Array:
	## The 64 clubs used for exhibition matches (custom CSV league if present).
	if _world.is_empty():
		var lg := LeagueIO.import_league() if LeagueIO.has_league() else {}
		if lg.has("teams"):
			_world = lg["teams"]
		else:
			_world = Career.create(2026).teams
	return _world


func reload_world() -> void:
	_world.clear()


func save_career() -> bool:
	if not career:
		return false
	career_save_error = not career.save(career_slot)
	if career_save_error:
		push_warning("Battle Kick: não foi possível gravar a carreira")
		if not is_instance_valid(_save_warning):
			_save_warning = AcceptDialog.new()
			_save_warning.title = "Não foi possível salvar"
			_save_warning.dialog_text = "A carreira continua aberta na memória. Verifique o espaço livre e as permissões e tente salvar novamente antes de sair."
			_save_warning.ok_button_text = "Entendi"
			add_child(_save_warning)
		_save_warning.popup_centered()
	return not career_save_error


func start_phone_link() -> void:
	## Lets phones running OpenPitchbox in controller mode join matches on this device.
	if remote:
		remote.queue_free()
		remote = null
	if not settings.get("phone_link", true) or DisplayServer.get_name() == "headless":
		return
	remote = RemoteLink.new()
	add_child(remote)
	if not remote.start_host():
		push_warning("phone link: port %d busy" % RemoteLink.PORT)


static func fps_cap(value: Variant, mobile: bool) -> int:
	match str(value):
		"30": return 30
		"45": return 45
		"60": return 60
		"120": return 120
		"unlimited": return 0
	return 60 if mobile else 0


func apply_graphics() -> void:
	## Same settings on every platform; only the "auto" default differs (low on phones).
	var low := low_graphics()
	if dbg("no_apply_graphics"):
		return
	# Only the render loop is capped. MatchSim and input physics stay at 60 Hz.
	Engine.max_fps = fps_cap(settings.get("fps_limit", "auto"), OS.has_feature("mobile"))
	var vp := get_viewport()
	var compat := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	vp.msaa_3d = Viewport.MSAA_DISABLED if low or compat else Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if low or compat else Viewport.SCREEN_SPACE_AA_FXAA
	vp.scaling_3d_scale = 1.0 if compat else (0.67 if low else 1.0)
	RenderingServer.directional_shadow_atlas_set_size(2048 if low or compat else 4096, true)


func low_graphics() -> bool:
	var g: String = settings.get("graphics", "auto")
	if g == "auto":
		return OS.has_feature("mobile")
	return g == "low"


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			# Dispatch once, without synthesizing a permanently held ui_cancel.
			if _loading_match:
				_pause_after_load = true
			elif _current is MatchView and _current.is_node_ready():
				(_current as MatchView).handle_back_request()
			elif _current is MainMenu:
				get_tree().quit()
			elif _current is Screen and _current.is_node_ready():
				(_current as Screen).back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			PadRumble.stop_connected()
			if _loading_match:
				_pause_after_load = true
			elif _current is MatchView and _current.is_node_ready():
				(_current as MatchView).pause_from_app()
