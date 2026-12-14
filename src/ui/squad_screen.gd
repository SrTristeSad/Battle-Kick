class_name SquadScreen
extends Screen
## Squad attributes and statistics (season / career).

var show_career := false


func _ready() -> void:
	var c: Career = Game.career
	var t := c.user()
	base("Elenco", "%s · %s · nível %.1f" % [t.name, UiTheme.stars_text(t.stars()), t.rating()], 960.0)
	content.add_child(Screen.cycler("Estatísticas", ["Temporada", "Carreira"], 1 if show_career else 0, func(i):
		var s := SquadScreen.new()
		s.show_career = i == 1
		Game.show_menu(s), 360))
	var head := Screen.hbox(6)
	for col in [["Pos.", 60], ["#", 46], ["Nome", 260], ["VEL", 60], ["CHU", 60], ["PAS", 60], ["DES", 60], ["GOL", 60], ["Jogos", 64], ["Gols", 56], ["Ass.", 56], ["Des.", 56], ["Def.", 56]]:
		head.add_child(Screen.cell(col[0], col[1], UiTheme.MUTED, 18, HORIZONTAL_ALIGNMENT_LEFT if col[0] == "Nome" else HORIZONTAL_ALIGNMENT_CENTER))
	content.add_child(head)
	for i in 6:
		var pd: PlayerData = t.players[i]
		var st: Dictionary = pd.career if show_career else pd.season
		var row := Screen.hbox(6)
		row.add_child(Screen.cell(C.role_name(t.role_of(i)), 60, UiTheme.ACCENT2, 20, HORIZONTAL_ALIGNMENT_CENTER))
		row.add_child(Screen.cell(str(pd.number), 46, UiTheme.TEXT, 20, HORIZONTAL_ALIGNMENT_CENTER))
		row.add_child(Screen.cell(pd.name, 260))
		for k in C.STAT_KEYS:
			var v := pd.stat(k)
			var col := UiTheme.ACCENT if v >= 15 else (UiTheme.TEXT if v >= 8 else UiTheme.MUTED)
			row.add_child(Screen.cell(str(v), 60, col, 20, HORIZONTAL_ALIGNMENT_CENTER))
		for k in ["apps", "goals", "assists", "tackles", "saves"]:
			row.add_child(Screen.cell(str(st.get(k, 0)), 64 if k == "apps" else 56, UiTheme.TEXT, 20, HORIZONTAL_ALIGNMENT_CENTER))
		content.add_child(row)
	var note := UiTheme.label("Atributos: 1 a 20.", 18, UiTheme.MUTED)
	content.add_child(note)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func back() -> void:
	Game.show_menu(CareerHub.new())
