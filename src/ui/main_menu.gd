class_name MainMenu
extends Screen
## Both football modes are first-class entries, not hidden settings.


func _ready() -> void:
	base("BATTLE KICK", "", 620.0, true)
	content.add_child(_mode_button(C.FIELD_COURT))
	content.add_child(_mode_button(C.FIELD_STREET))
	var row := GridContainer.new()
	row.columns = 3
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 10)
	content.add_child(row)
	content.resized.connect(func(): row.columns = 3 if content.size.x >= 420.0 else 1)
	var career := UiTheme.button("Carreira", func(): Game.show_menu(CareerSlots.new()), 0)
	career.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(career)
	var practice := UiTheme.button("Treino", _open_practice, 0)
	practice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(practice)
	var options := UiTheme.button("Opções", func(): Game.show_menu(OptionsScreen.new()), 0)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(options)
	if VirtualPads.touch_available():
		content.add_child(UiTheme.button("Controle remoto", func(): Game.show_menu(ControllerScreen.new()), 0))
	var version := UiTheme.label("ALFA " + str(ProjectSettings.get_setting("application/config/version", "0.1.0")), 14, UiTheme.MUTED)
	content.add_child(version)
	footer.add_child(UiTheme.button("Sair", func(): get_tree().quit(), 180))
	focus_first()


func _mode_button(field: int) -> Button:
	var street := field == C.FIELD_STREET
	var button := UiTheme.button("GOZINHO\n3 x 3  ·  Futebol de rua" if street else "FUT FIGHT\n6 x 6  ·  Futebol de quadra", func(): open_mode(field), 0)
	button.set_meta("mode_field", field)
	button.custom_minimum_size.y = 94.0
	button.add_theme_font_size_override("font_size", 25)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color("433228") if street else Color("173c40")
	normal.border_color = Color("e9b971") if street else Color("68c9b8")
	normal.set_border_width_all(1)
	normal.border_width_left = 5
	normal.set_corner_radius_all(10)
	normal.set_content_margin_all(12)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = normal.bg_color.lightened(0.13)
	var focused := normal.duplicate() as StyleBoxFlat
	focused.border_color = Color.WHITE
	focused.set_border_width_all(3)
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	button.add_theme_stylebox_override("focus", focused)
	return button


func open_mode(field: int) -> void:
	var s := MatchSetup.new()
	s.selected_field = C.normalize_field(field)
	Game.show_menu(s)


func _open_practice() -> void:
	var s := MatchSetup.new()
	s.practice = true
	Game.show_menu(s)


func back() -> void:
	pass
