class_name UpgradeScreen
extends Screen
## After a career match: result, earned level, one stat upgrade per player.

var c: Career
var choices: Array = ["", "", "", "", "", ""]
var buttons: Array = []
var level := 0


func _ready() -> void:
	c = Game.career
	if not c.pending_summary:
		Game.show_menu.call_deferred(CareerHub.new())
		return
	var s: Dictionary = c.last_summary
	level = 0
	for i in 6:
		level = maxi(level, c.pending_player_level(i))
	var sc: Array = s.get("score", [0, 0])
	base("Fim de jogo", "%s %d - %d %s" % [c.team(s.get("home", 0)).name, sc[0], sc[1], c.team(s.get("away", 0)).name], 1100.0)
	content.add_child(UiTheme.label("Desempenho: %.1f   →   evolução individual até +%d" % [float(s.get("points", 0.0)), level], 26, UiTheme.ACCENT2))
	var highlight: Variant = s.get("highlight", {})
	if highlight is Dictionary and not highlight.is_empty():
		var athlete := UiTheme.label("Destaque: %s · Nota %.1f" % [str(highlight.get("name", "")), float(highlight.get("rating", 0.0))], 19, UiTheme.ACCENT2)
		athlete.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		content.add_child(athlete)
	for id in s.get("new_objectives", []):
		content.add_child(UiTheme.label("Medalha da temporada: " + CareerAwards.goal_title(str(id)), 19, Color("86d9a6")))
	for id in s.get("new_achievements", []):
		content.add_child(UiTheme.label("Novo troféu: " + CareerAwards.trophy_title(str(id)), 19, UiTheme.ACCENT2))
	var expl := UiTheme.label("Escolha um atributo por jogador. A evolução considera o desempenho individual.", 18, UiTheme.MUTED)
	expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(expl)
	var t := c.user()
	if level <= 0:
		content.add_child(UiTheme.label("Sem evolução nesta partida.", 22))
	elif c.opts.get("auto_upgrade", false):
		c.confirm_upgrades([])
		Game.save_career()
		level = 0
		content.add_child(UiTheme.label("Evolução automática aplicada.", 22))
		_squad_lines(t)
	else:
		for i in 6:
			var pd: PlayerData = t.players[i]
			var role := t.role_of(i)
			choices[i] = Career.auto_stat(pd, role)
			var row := Screen.hbox(8)
			row.add_child(Screen.cell("%s  %s" % [C.role_name(role), pd.name], 300, UiTheme.TEXT, 20))
			var bs: Array = []
			for k in C.STAT_KEYS:
				var b := Button.new()
				b.custom_minimum_size = Vector2(150, 42)
				b.toggle_mode = true
				var key: String = k
				var idx := i
				b.pressed.connect(func(): _pick(idx, key))
				row.add_child(b)
				bs.append(b)
			buttons.append(bs)
			content.add_child(row)
		_refresh()
		footer.add_child(UiTheme.button("Automático", func():
			for i in 6:
				choices[i] = Career.auto_stat(t.players[i], t.role_of(i))
			_refresh(), 220))
	footer.add_child(UiTheme.primary(UiTheme.button("Continuar", _done, 240)))
	focus_first()
	if OS.get_environment("OP_SHOT_ON") == "upgrade":
		Game.capture_in(20)


func _squad_lines(t: TeamData) -> void:
	for i in 6:
		var pd: PlayerData = t.players[i]
		var txt := "%s  %-22s" % [C.role_name(t.role_of(i)), pd.name]
		for k in C.STAT_KEYS:
			txt += "   %s %d" % [C.STAT_SHORT[k], pd.stat(k)]
		content.add_child(UiTheme.label(txt, 18))


func _pick(i: int, key: String) -> void:
	choices[i] = key
	_refresh()


func _refresh() -> void:
	var t := c.user()
	for i in buttons.size():
		var pd: PlayerData = t.players[i]
		for j in C.STAT_KEYS.size():
			var k: String = C.STAT_KEYS[j]
			var b: Button = buttons[i][j]
			var v := pd.stat(k)
			var picked: bool = choices[i] == k
			b.disabled = c.pending_player_level(i) == 0
			b.button_pressed = picked
			b.text = "%s %d%s" % [C.STAT_SHORT[k], v, (" → %d" % mini(v + c.pending_player_level(i), C.STAT_MAX)) if picked else ""]
			b.modulate = Color(1, 1, 1) if picked else Color(0.75, 0.75, 0.8)


func _done() -> void:
	c.confirm_upgrades(choices)
	if not Game.save_career():
		return
	Game.show_menu(CareerHub.new())


func back() -> void:
	_done()
