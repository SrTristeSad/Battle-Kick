class_name MainMenu
extends Screen
## Both football modes are first-class entries, not hidden settings.


func _ready() -> void:
	base("BATTLE KICK", "FUTEBOL ARCADE  •  PODERES  •  DISPUTAS", 700.0)
	var street_button := UiTheme.primary(UiTheme.button("FUTEBOL DE RUA  |  3 x 3", func(): open_mode(C.FIELD_STREET), 600))
	street_button.custom_minimum_size.y = 70
	content.add_child(street_button)
	content.add_child(UiTheme.label("Golzinho de sandálias e pedras, sem goleiros.", 18, UiTheme.MUTED))
	var court_button := UiTheme.button("FUTEBOL DE QUADRA  |  6 x 6", func(): open_mode(C.FIELD_COURT), 600)
	court_button.custom_minimum_size.y = 70
	content.add_child(court_button)
	content.add_child(UiTheme.label("Quadra, traves, redes e goleiros.", 18, UiTheme.MUTED))
	content.add_child(Screen.section("Outros modos"))
	var row := Screen.hbox(12)
	content.add_child(row)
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
		content.add_child(UiTheme.button("Usar celular como controle", func(): Game.show_menu(ControllerScreen.new())))
	footer.add_child(UiTheme.button("Sair", func(): get_tree().quit(), 180))
	content.add_child(UiTheme.label("Battle Kick  •  Base OpenPitchbox (MIT)", 15, UiTheme.MUTED))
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
