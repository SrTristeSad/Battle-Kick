class_name NewCareer
extends Screen
## New career options: co-op controllers, difficulty, length, upgrades.

var slot := 0
var devices := {}
var diff_i := 1
var length_i := 1
var auto_up := false
var roleplay := false
var use_custom := false


func _ready() -> void:
	base("Nova carreira", "")
	content.add_child(Screen.section("Controles"))
	for dev in InputRouter.connected_devices():
		devices[dev] = dev == InputRouter.default_device()
		content.add_child(Screen.cycler(InputRouter.device_label(dev), ["Desativado", "Jogando"], 1 if devices[dev] else 0, func(i): devices[dev] = i == 1))
	content.add_child(Screen.section("Regras"))
	content.add_child(Screen.cycler("Dificuldade", MatchSetup.DIFFS, diff_i, func(i): diff_i = i))
	content.add_child(Screen.cycler("Duração", MatchSetup.LENGTH_NAMES, length_i, func(i): length_i = i))
	content.add_child(Screen.cycler("Evolução dos jogadores", ["Manual", "Automática"], 0, func(i): auto_up = i == 1))
	content.add_child(Screen.cycler("Modo", ["Equipe", "Individual"], 0, func(i): roleplay = i == 1))
	if LeagueIO.has_league():
		content.add_child(Screen.cycler("Liga", ["Clubes padrão", "Liga personalizada (CSV)"], 0, func(i): use_custom = i == 1))
	footer.add_child(UiTheme.primary(UiTheme.button("Iniciar", _create, 240)))
	footer.add_child(UiTheme.button("Voltar", func(): Game.show_menu(CareerSlots.new()), 200))
	focus_first()


func _create() -> void:
	if Career.inspect_slot(slot)["status"] != "empty":
		Game.show_menu(CareerSlots.new())
		return
	var devs: Array = []
	for d in devices:
		if devices[d]:
			devs.append(d)
	if devs.is_empty():
		devs = [InputRouter.default_device()]
	var opts := {"length": MatchSetup.LENGTHS[length_i], "difficulty": diff_i, "devices": devs,
		"auto_upgrade": auto_up, "roleplay": roleplay}
	var league := {}
	if use_custom:
		league = LeagueIO.import_league()
		if league.has("error"):
			league = {}
	var c := Career.create(randi(), opts, league)
	Game.career = c
	Game.career_slot = slot
	Game.save_career()
	var ed := TeamEditor.new()
	ed.team = c.user()
	ed.first_time = true
	Game.show_menu(ed)


func back() -> void:
	Game.show_menu(CareerSlots.new())
