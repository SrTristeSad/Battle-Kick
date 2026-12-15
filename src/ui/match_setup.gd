class_name MatchSetup
extends Screen
## Exhibition / practice setup: teams, who controls which side, length, difficulty, camera.

var practice := false
var guided_practice := true
var requested_training := -1 # -1 saved choice, 0 free, 1 guided
var roleplay_row: Control
var teams: Array = []
var home_i := 0
var away_i := 1
var assign := {}          # device -> 0 CPU, 1 home, 2 away
var length_i := 1
var diff_i := 1
var cam_i := 0
var roleplay := false
var field_i := C.FIELD_COURT
var selected_field := -1
var home_info: Label
var away_info: Label
var home_picker: OptionButton
var away_picker: OptionButton
var home_chip: ColorRect
var away_chip: ColorRect
var camera_picker: OptionButton
var surface_row: Control
var surface_i := 0
var assignment_summary: Label
var play_button: Button
var repeat_profile: Dictionary = {}
var repeat_assign: Dictionary = {}
var restore_repeat := false
var control_rows: VBoxContainer
var _known_devices: Array = []
var _check_t := 0.0

const LENGTHS := MatchSetupProfile.LENGTHS
const LENGTH_NAMES := ["2 min", "3 min", "5 min", "10 min"]
const DIFFS := ["Fácil", "Normal", "Difícil", "Pro"]


func _ready() -> void:
	var title := "Treino" if practice else ("Gozinho" if selected_field == C.FIELD_STREET else "Fut Fight")
	base(title, "", 840.0, true)
	teams = Game.world_teams().duplicate()
	if Game.career:
		teams.insert(0, Game.career.user())
	field_i = C.normalize_field(selected_field if selected_field >= 0 else int(Game.settings.get("field_type", C.FIELD_STREET)))
	var saved: Variant = Game.settings.get("match_setup_profiles", {})
	var profiles: Dictionary = saved if saved is Dictionary else {}
	var stored: Variant = repeat_profile if restore_repeat else profiles.get(MatchSetupProfile.key(field_i, practice), {})
	if practice and selected_field < 0 and stored is Dictionary:
		field_i = C.normalize_field(int(stored.get("field", field_i)))
	guided_practice = bool(Game.settings.get("guided_practice", true))
	if restore_repeat:
		guided_practice = bool(repeat_profile.get("guided_practice", guided_practice))
	elif practice and requested_training >= 0:
		guided_practice = requested_training == 1
	var choices := MatchSetupProfile.read(teams, stored, Game.settings)
	home_i = int(choices["home_i"])
	away_i = int(choices["away_i"])
	length_i = int(choices["length_i"])
	diff_i = int(choices["diff_i"])
	roleplay = bool(choices["roleplay"])
	surface_i = int(choices["surface_i"])
	cam_i = _camera_for_field()
	var names: Array = []
	for t in teams:
		names.append((t as TeamData).name)
	var row := GridContainer.new()
	row.columns = 1 if practice else 2
	row.add_theme_constant_override("h_separation", 16)
	row.add_theme_constant_override("v_separation", 10)
	content.add_child(row)
	content.resized.connect(func(): row.columns = 1 if practice or content.size.x < 620.0 else 2)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left)
	var home_heading := Screen.hbox(8)
	home_chip = UiTheme.chip(Color.WHITE, Vector2(12, 22))
	home_heading.add_child(home_chip)
	home_heading.add_child(UiTheme.label("CASA", 17, UiTheme.MUTED))
	left.add_child(home_heading)
	home_picker = _picker(names, home_i, func(i):
		home_i = i
		_refresh())
	left.add_child(home_picker)
	home_info = UiTheme.label("", 18, UiTheme.MUTED)
	home_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	left.add_child(home_info)
	if not practice:
		var right := VBoxContainer.new()
		right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(right)
		var away_heading := Screen.hbox(8)
		away_chip = UiTheme.chip(Color.WHITE, Vector2(12, 22))
		away_heading.add_child(away_chip)
		away_heading.add_child(UiTheme.label("VISITANTE", 17, UiTheme.MUTED))
		right.add_child(away_heading)
		away_picker = _picker(names, away_i, func(i):
			away_i = i
			_refresh())
		right.add_child(away_picker)
		away_info = UiTheme.label("", 18, UiTheme.MUTED)
		away_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		right.add_child(away_info)
		var actions := Screen.hbox(8)
		for button in [UiTheme.button("Trocar equipes", _swap_teams, 0), UiTheme.button("Sortear equipes", _random_teams, 0)]:
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			actions.add_child(button)
		content.add_child(actions)
	content.add_child(Screen.section("Controles"))
	control_rows = VBoxContainer.new()
	control_rows.add_theme_constant_override("separation", 8)
	content.add_child(control_rows)
	assignment_summary = UiTheme.label("", 17, UiTheme.MUTED)
	assignment_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(assignment_summary)
	if restore_repeat:
		assign = repeat_assign.duplicate()
	_refresh_devices(true)
	content.add_child(Screen.section("Partida"))
	if selected_field < 0:
		content.add_child(Screen.cycler("Campo", C.FIELD_NAMES, field_i, func(i):
			field_i = C.normalize_field(i)
			cam_i = _camera_for_field()
			if camera_picker != null:
				camera_picker.clear()
				for name in CameraRig.names_for(field_i):
					camera_picker.add_item(str(name))
				camera_picker.select(CameraRig.mode_index(field_i, cam_i))
			_refresh()))
	if not practice:
		content.add_child(Screen.cycler("Duração", LENGTH_NAMES, length_i, func(i): length_i = i))
		content.add_child(Screen.cycler("Dificuldade", DIFFS, diff_i, func(i): diff_i = i))
	surface_row = Screen.cycler("Piso da rua", MatchSetupProfile.SURFACE_NAMES, surface_i, func(i): surface_i = i)
	content.add_child(surface_row)
	var camera_row := Screen.hbox(12)
	var camera_name := UiTheme.label("Câmera", 21, UiTheme.MUTED)
	camera_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	camera_row.add_child(camera_name)
	camera_picker = _picker(CameraRig.names_for(field_i), CameraRig.mode_index(field_i, cam_i), func(i): cam_i = CameraRig.mode_at(field_i, i))
	camera_row.add_child(camera_picker)
	content.add_child(camera_row)
	var camera_info := UiTheme.label("Longitudinal e Tática elevada acompanham o jogo. Orbital e Individual próxima acompanham um atleta (um controle). Orbital: gire com N/M, analógico direito ou arraste no alto à direita. Centralize com H, analógico direito para baixo ou dois toques rápidos nessa área livre.", 16, UiTheme.MUTED)
	camera_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(camera_info)
	if practice:
		content.add_child(Screen.cycler("Tipo de treino", ["Guiado", "Livre"], 0 if guided_practice else 1, func(i):
			guided_practice = i == 0
			_refresh()))
	roleplay_row = Screen.cycler("Modo", ["Equipe", "Individual"], 1 if roleplay else 0, func(i): roleplay = i == 1)
	content.add_child(roleplay_row)
	play_button = UiTheme.primary(UiTheme.button("Jogar", _start, 200))
	footer.add_child(play_button)
	footer.add_child(UiTheme.button("Voltar", back, 160))
	_refresh()
	focus_first()


func _camera_for_field() -> int:
	var fallback := CameraRig.STREET_DEFAULT if field_i == C.FIELD_STREET else 0
	return CameraRig.saved_mode(field_i, int(Game.settings.get("camera_street" if field_i == C.FIELD_STREET else "camera_court", fallback)))


func _picker(values: Array, selected: int, on_change: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.custom_minimum_size.y = UiTheme.button_h()
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.fit_to_longest_item = false
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for value in values:
		button.add_item(str(value))
	button.select(clampi(selected, 0, maxi(0, values.size() - 1)))
	button.item_selected.connect(on_change)
	return button


func _swap_teams() -> void:
	var previous := home_i
	home_i = away_i
	away_i = previous
	_refresh()


func _random_teams() -> void:
	if teams.size() < 2:
		return
	home_i = randi_range(0, teams.size() - 1)
	away_i = randi_range(0, teams.size() - 2)
	if away_i >= home_i:
		away_i += 1
	_refresh()


func _refresh_assignment_summary() -> void:
	if assignment_summary == null:
		return
	var counts := MatchSetupProfile.assignment_counts(assign)
	var home_count := counts.x
	var away_count := counts.y
	var capacity_ok := MatchSetupProfile.assignments_fit(assign, field_i, practice)
	var guided_ok := not (practice and guided_practice) or (home_count == 1 and away_count == 0)
	var allowed := capacity_ok and guided_ok
	if play_button != null:
		play_button.disabled = not allowed
	assignment_summary.add_theme_color_override("font_color", UiTheme.MUTED if allowed else Color("fca5a5"))
	if not capacity_ok:
		assignment_summary.text = "Há controles demais para a equipe. Máximo: %d jogador(es) por lado." % MatchSetupProfile.assignment_limit(field_i)
		return
	if not guided_ok:
		assignment_summary.text = "O treino guiado precisa de exatamente um controle na equipe Casa. Para outros casos, escolha Treino livre."
		return
	if practice and guided_practice:
		assignment_summary.text = "%d exercícios com reposição de bola · controle da equipe" % PracticeCoach.lesson_count()
		return
	if practice:
		assignment_summary.text = "Treino automático" if home_count == 0 else "%d jogador(es) no treino" % home_count
	else:
		assignment_summary.text = "Casa: %s  ·  Visitante: %s" % ["CPU" if home_count == 0 else "%d jogador(es)" % home_count, "CPU" if away_count == 0 else "%d jogador(es)" % away_count]


func _process(dt: float) -> void:
	_check_t -= dt
	if _check_t <= 0.0:
		_check_t = 0.5
		_refresh_devices()


func _refresh_devices(first: bool = false) -> void:
	var available := InputRouter.connected_devices()
	if not first and available == _known_devices:
		return
	var previous := assign.duplicate()
	var focused := get_viewport().gui_get_focus_owner()
	var refocus := focused != null and control_rows.is_ancestor_of(focused)
	_known_devices = available
	assign = MatchSetupProfile.available_assignments(available, previous, practice)
	if first and not restore_repeat:
		var preferred := InputRouter.default_device()
		if assign.has(preferred):
			assign[preferred] = 1
		elif not available.is_empty():
			assign[available[0]] = 1
	else:
		# Preserve explicit team assignments, only replace an unplugged device.
		for old in previous:
			if int(previous[old]) <= 0 or available.has(old):
				continue
			var occupied: Array = []
			for dev in assign:
				if int(assign[dev]) > 0:
					occupied.append(dev)
			var next := InputRouter.replacement_device(available, occupied, OS.has_feature("mobile"))
			if next != "":
				assign[next] = previous[old]
	for child in control_rows.get_children():
		control_rows.remove_child(child)
		child.queue_free()
	var sides := ["CPU", "Casa"] if practice else ["CPU", "Casa", "Visitante"]
	for dev in available:
		control_rows.add_child(Screen.cycler(InputRouter.device_label(dev), sides, assign[dev], func(i):
			assign[dev] = i
			_refresh_assignment_summary()))
	_refresh_assignment_summary()
	if refocus:
		focus_first()


func _refresh() -> void:
	var h: TeamData = teams[home_i]
	home_picker.select(home_i)
	home_chip.color = h.color1
	if surface_row != null:
		surface_row.visible = field_i == C.FIELD_STREET
	home_info.text = "%s  %s  %s" % [UiTheme.stars_text(h.stars()), "3 x 3" if field_i == C.FIELD_STREET else h.formation, "nível %.1f" % h.rating()]
	if away_info:
		var a: TeamData = teams[away_i]
		away_picker.select(away_i)
		away_chip.color = a.color1
		away_info.text = "%s  %s  %s" % [UiTheme.stars_text(a.stars()), "3 x 3" if field_i == C.FIELD_STREET else a.formation, "nível %.1f" % a.rating()]
	if roleplay_row != null:
		roleplay_row.visible = not (practice and guided_practice)
	_refresh_assignment_summary()


func _start() -> void:
	if not MatchSetupProfile.assignments_fit(assign, field_i, practice) or (practice and guided_practice and MatchSetupProfile.assignment_counts(assign) != Vector2i(1, 0)):
		_refresh_assignment_summary()
		return
	var humans: Array = []
	var id := 0
	for dev in assign:
		if assign[dev] > 0:
			humans.append({"id": id, "team": assign[dev] - 1, "device": dev})
			id += 1
	var home: TeamData = teams[home_i]
	var away: TeamData = teams[away_i] if not practice else teams[(home_i + 1) % teams.size()]
	if away == home:
		away = home.clone()
		away.name += " B"
	var stored: Variant = Game.settings.get("match_setup_profiles", {})
	var profiles: Dictionary = stored.duplicate(true) if stored is Dictionary else {}
	profiles[MatchSetupProfile.key(field_i, practice)] = MatchSetupProfile.capture(teams[home_i], teams[away_i], length_i, diff_i, roleplay, surface_i, field_i)
	Game.settings["match_setup_profiles"] = profiles
	if practice:
		Game.settings["guided_practice"] = guided_practice
	if not practice:
		Game.settings["length"] = LENGTHS[length_i]
		Game.settings["difficulty"] = diff_i
	Game.settings["camera_street" if field_i == C.FIELD_STREET else "camera_court"] = cam_i
	if field_i == C.FIELD_COURT:
		Game.settings["camera"] = cam_i
	Game.settings["field_type"] = field_i
	Game.save_settings()
	var d := [diff_i, diff_i]
	for h in humans:
		d[h["team"]] = 1   # human teams get normal-level team-mates
	var cfg := {
		"teams": [home, away], "humans": humans, "length": 0.0 if practice else LENGTHS[length_i],
		"difficulty": d, "practice": practice, "guided_practice": practice and guided_practice,
		"roleplay": roleplay and not (practice and guided_practice), "camera": cam_i, "seed": randi(),
		"replays": bool(Game.settings.get("replays", true)) and not (practice and guided_practice), "title": "Treino" if practice else C.FIELD_NAMES[field_i],
		"field_type": field_i, "street_combat": true,
	}
	MatchSetupProfile.apply_surface(cfg, field_i, surface_i)
	var again := func(_r): Game.show_menu(_repeat_screen())
	Game.play_match(cfg, again)


func _repeat_screen() -> MatchSetup:
	var s := MatchSetup.new()
	s.practice = practice
	s.selected_field = selected_field
	s.restore_repeat = true
	s.repeat_profile = MatchSetupProfile.capture(teams[home_i], teams[away_i], length_i, diff_i, roleplay, surface_i, field_i)
	s.repeat_profile["guided_practice"] = guided_practice
	s.repeat_assign = assign.duplicate()
	return s
