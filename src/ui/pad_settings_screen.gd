class_name PadSettingsScreen
extends Screen
## Inspect actual input state and safely customize the eight standard buttons.
const ACTION_LABELS := {"pass": "Passe", "shoot": "Chute", "lob": "Passe alto", "aerial": "Voleio", "switch": "Trocar", "skill": "Finta", "attack": "Golpe", "power": "Poder", "block": "Defesa", "pause": "Pausa"}
var router := InputRouter.new()
var rumble := PadRumble.new()
var vibration_status: Label
var status: Label
var live: Label
var buttons := {}
var capture := ""
var testing := false
var selected := -1
var suppressed_button := -1
var _update_t := 0.0


func _ready() -> void:
	base("Joystick", "", 680.0, true)
	status = UiTheme.label("", 19, UiTheme.ACCENT2)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(status)
	live = UiTheme.label("", 18, UiTheme.MUTED)
	live.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	live.custom_minimum_size.y = 66.0
	content.add_child(live)
	content.add_child(UiTheme.primary(UiTheme.button("Testar comandos", _start_test, 0)))
	content.add_child(Screen.section("Vibração"))
	var nearest := OptionsScreen._nearest(PadRumble.LEVELS, float(Game.settings.get("pad_vibration", PadRumble.DEFAULT_INTENSITY)))
	content.add_child(Screen.cycler("Intensidade", ["Desativada", "Leve", "Normal", "Forte"], nearest, func(i):
		rumble.stop_all()
		Game.settings["pad_vibration"] = PadRumble.LEVELS[i]
		Game.save_settings()))
	content.add_child(UiTheme.button("Testar vibração", _test_rumble, 0))
	vibration_status = UiTheme.label("", 17, UiTheme.MUTED)
	vibration_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(vibration_status)
	content.add_child(Screen.section("Configurar botões"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	content.add_child(grid)
	content.resized.connect(func(): grid.columns = 2 if content.size.x >= 540.0 else 1)
	for action in InputRouter.REMAPPABLE:
		var id: String = action
		var b := UiTheme.button("", func(): _start_capture(id), 0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 19)
		grid.add_child(b)
		buttons[id] = b
	content.add_child(UiTheme.button("Restaurar padrão", _restore, 0))
	var note := UiTheme.label("RT/R2: chute · LT/L2: defesa · Start: pausa · Back: câmera", 16, UiTheme.MUTED)
	content.add_child(note)
	footer.add_child(UiTheme.button("Voltar", back, 160))
	_refresh()
	focus_first()


func _device() -> int:
	var ids := Input.get_connected_joypads()
	if not ids.has(selected):
		selected = ids[0] if not ids.is_empty() else -1
	return selected


func _refresh() -> void:
	var id := _device()
	var bindings := InputRouter.pad_bindings(Game.settings.get("pad_buttons", {}))
	for action in buttons:
		var b := buttons[action] as Button
		b.text = "%s: %s" % [ACTION_LABELS[action], InputRouter.BUTTON_NAMES[bindings[action]]]
	if id < 0:
		rumble.stop_all()
		capture = ""
		testing = false
		status.text = "Nenhum joystick detectado. Conecte por USB ou Bluetooth."
		live.text = ""
		return
	var device := InputRouter.device_label("joy%d" % id)
	if capture != "":
		status.text = "Pressione o botão para %s. Start cancela." % ACTION_LABELS[capture]
	elif testing:
		status.text = "Testando %s — Start encerra o teste." % device
	else:
		status.text = "Conectado: " + device
	var state := router.read_device("joy%d" % id)
	var mv: Vector2 = state.get("move", Vector2.ZERO)
	var active := PackedStringArray()
	for action in ACTION_LABELS:
		if state.get(action, false):
			active.append(ACTION_LABELS[action])
	live.text = "Analógico: X %+.2f · Y %+.2f\n%s" % [mv.x, mv.y, " · ".join(active) if not active.is_empty() else "Nenhum botão pressionado"]


func _process(dt: float) -> void:
	_update_t -= dt
	if _update_t <= 0.0:
		_update_t = 0.075
		_refresh()


func _start_test() -> void:
	if _device() >= 0:
		capture = ""
		testing = true
		_refresh()


func _start_capture(action: String) -> void:
	if _device() >= 0:
		testing = false
		capture = action
		_refresh()


func _restore() -> void:
	capture = ""
	testing = false
	Game.settings["pad_buttons"] = {}
	Game.save_settings()
	_refresh()


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		var ev := event as InputEventJoypadButton
		if ev.device != selected:
			return
		if not ev.pressed and ev.button_index == suppressed_button:
			suppressed_button = -1
			get_viewport().set_input_as_handled()
			return
		if capture == "" and not testing:
			return
		get_viewport().set_input_as_handled()
		if not ev.pressed:
			return
		suppressed_button = ev.button_index
		if ev.button_index == JOY_BUTTON_START:
			capture = ""
			testing = false
		elif capture != "" and InputRouter.REMAP_BUTTONS.has(ev.button_index):
			Game.settings["pad_buttons"] = InputRouter.remap_pad(Game.settings.get("pad_buttons", {}), capture, ev.button_index)
			Game.save_settings()
			capture = ""
		_refresh()
	elif event is InputEventJoypadMotion and (testing or capture != ""):
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and (testing or capture != ""):
		testing = false
		capture = ""
		get_viewport().set_input_as_handled()
		_refresh()


func back() -> void:
	if capture != "" or testing:
		capture = ""
		testing = false
		_refresh()
		return
	Game.show_menu(OptionsScreen.new())


func _test_rumble() -> void:
	var id := _device()
	rumble.stop_all()
	var strength := float(Game.settings.get("pad_vibration", PadRumble.DEFAULT_INTENSITY))
	if strength <= 0.0:
		vibration_status.text = "Ative a vibração para testar."
	elif not PadRumble.device_supported(id):
		vibration_status.text = "O controle selecionado não informa suporte a vibração."
	else:
		rumble.dispatch({id: PadRumble.TEST}, strength)
		vibration_status.text = "Pulso enviado. Confira se o joystick vibrou."


func _exit_tree() -> void:
	rumble.stop_all()
