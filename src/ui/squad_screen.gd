class_name SquadScreen
extends Screen
## Squad attributes and statistics (season / career).

var show_career := false
var show_progress := false
var athlete_index := 0


func _ready() -> void:
	var c: Career = Game.career
	var t := c.user()
	base("Elenco", "%s · %s · nível %.1f" % [t.name, UiTheme.stars_text(t.stars()), t.rating()], 960.0)
	content.add_child(Screen.cycler("Estatísticas", ["Temporada", "Carreira", "Evolução"], 2 if show_progress else (1 if show_career else 0), func(i):
		var s := SquadScreen.new()
		s.show_career = i == 1
		s.show_progress = i == 2
		Game.show_menu(s), 360))
	if show_progress:
		_progress(t, c.season)
		footer.add_child(UiTheme.button("Voltar", back, 200))
		focus_first()
		return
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


func _progress(t: TeamData, year: int) -> void:
	var names: Array = []
	for i in 6:
		var player: PlayerData = t.players[i]
		names.append("%d · %s" % [player.number, player.name])
	content.add_child(Screen.cycler("Atleta", names, athlete_index, func(i):
		var screen := SquadScreen.new()
		screen.show_progress = true
		screen.athlete_index = i
		Game.show_menu(screen), 500))
	var pd: PlayerData = t.players[athlete_index]
	content.add_child(UiTheme.label("Nível atual: %.1f · %s" % [pd.overall(t.role_of(athlete_index)), C.role_name(t.role_of(athlete_index))], 24, UiTheme.ACCENT2))
	content.add_child(UiTheme.label("Carreira: %d jogos avaliados · Média %s · Recorde %s · +%d atributos" % [
		int(pd.career.get("rated_matches", 0)), PlayerData.average_rating(pd.career),
		_best_text(pd.career), int(pd.career.get("upgrade_points", 0))], 20))
	content.add_child(Screen.section("Histórico por temporada"))
	content.add_child(_progress_line(year, pd.season, pd.overall(t.role_of(athlete_index)), true))
	for i in range(pd.season_records.size() - 1, -1, -1):
		var row: Dictionary = pd.season_records[i]
		content.add_child(_progress_line(int(row["year"]), row, float(row["overall_tenths"]) / 10.0, false))
	content.add_child(UiTheme.label("Até dez temporadas concluídas. Notas e ganhos só são registrados a partir dos dados disponíveis.", 17, UiTheme.MUTED))


func _best_text(data: Dictionary) -> String:
	var value := int(data.get("best_rating", 0))
	return "—" if value <= 0 else "%.1f" % (float(value) / 10.0)


func _progress_line(year: int, data: Dictionary, overall: float, current: bool) -> Label:
	return UiTheme.label("T%d%s · Nível %.1f · %d jogos · %d gols · %d assist. · Média %s · Melhor %s · +%d" % [
		year, " (atual)" if current else "", overall, int(data.get("apps", 0)), int(data.get("goals", 0)),
		int(data.get("assists", 0)), PlayerData.average_rating(data), _best_text(data),
		int(data.get("upgrade_points", 0))], 18, UiTheme.ACCENT2 if current else UiTheme.TEXT)


func back() -> void:
	Game.show_menu(CareerHub.new())
