class_name MainMenu
extends Screen
## Both football modes are first-class entries, not hidden settings.


func _ready() -> void:
	base("BATTLE KICK", "", 560.0, true)
	var court_button := UiTheme.primary(UiTheme.button("FUT FIGHT", func(): open_mode(C.FIELD_COURT), 0))
	court_button.custom_minimum_size.y = 76
	content.add_child(court_button)
	var street_button := UiTheme.button("GOZINHO", func(): open_mode(C.FIELD_STREET), 0)
	street_button.custom_minimum_size.y = 76
	content.add_child(street_button)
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
	footer.add_child(UiTheme.button("Sair", func(): get_tree().quit(), 180))
	focus_first()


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
