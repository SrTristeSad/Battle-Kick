class_name SquadScreen
extends Screen
## Squad attributes and statistics (season / career).

var show_career := false
var show_progress := false
var show_training := false
var drill_feedback := ""
var athlete_index := 0


func _ready() -> void:
	var c: Career = Game.career
	var t := c.user()
	base("Elenco", "%s · %s · nível %.1f" % [t.name, UiTheme.stars_text(t.stars()), t.rating()], 960.0)
	content.add_child(Screen.cycler("Estatísticas", ["Temporada", "Carreira", "Evolução", "Treinamento"], 3 if show_training else (2 if show_progress else (1 if show_career else 0)), func(i):
		var s := SquadScreen.new()
		s.show_career = i == 1
		s.show_progress = i == 2
		s.show_training = i == 3
		Game.show_menu(s), 360))
	if show_training:
		_training(c)
		footer.add_child(UiTheme.button("Voltar", back, 200))
		focus_first()
		return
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
	if not pd.training_records.is_empty():
		content.add_child(Screen.section("Recordes pessoais de treinamento"))
		for key in ["kep", "pas", "sht", "tkl", "spd", "spd_gk"]:
			for level in 4:
				var id := "%s:%d" % [key, level]
				if pd.training_records.has(id):
					var label := _training_record_line(key, level, pd.training_records[id])
					content.add_child(label)
	content.add_child(Screen.section("Histórico por temporada"))
	content.add_child(_progress_line(year, pd.season, pd.overall(t.role_of(athlete_index)), true))
	for i in range(pd.season_records.size() - 1, -1, -1):
		var row: Dictionary = pd.season_records[i]
		content.add_child(_progress_line(int(row["year"]), row, float(row["overall_tenths"]) / 10.0, false))
	content.add_child(UiTheme.label("Até dez temporadas concluídas. Notas e ganhos só são registrados a partir dos dados disponíveis.", 17, UiTheme.MUTED))


func _training(c: Career) -> void:
	var t := c.user()
	var names: Array = []
	for i in 6:
		var player: PlayerData = t.players[i]
		names.append("%d · %s" % [player.number, player.name])
	content.add_child(Screen.cycler("Atleta", names, athlete_index, func(i): _open_training(i), 500))
	var pd: PlayerData = t.players[athlete_index]
	content.add_child(UiTheme.label("%s · Nível %.1f" % [C.role_name(t.role_of(athlete_index)), pd.overall(t.role_of(athlete_index))], 24, UiTheme.ACCENT2))
	var available := c.training_available(athlete_index)
	content.add_child(UiTheme.label("Sessões disponíveis: %d · Concluídas na carreira: %d" % [available, int(pd.career.get("training_sessions", 0))], 22))
	content.add_child(UiTheme.label("Último foco: " + str(Career.TRAINING_NAMES.get(pd.training_focus, "Nenhum")), 18, UiTheme.MUTED))
	if drill_feedback != "":
		content.add_child(UiTheme.label(drill_feedback, 19, UiTheme.ACCENT2))
	content.add_child(Screen.section("Especializações por posição"))
	for key: String in c.training_choices(athlete_index):
		var v := pd.stat(key)
		var btn := UiTheme.button("%s · Evolução direta · %s %d → %d" % [Career.TRAINING_NAMES[key], C.STAT_SHORT[key], v, mini(v + 1, C.STAT_MAX)], func(): _train(c, key), 0)
		btn.disabled = not c.can_train(athlete_index, key)
		content.add_child(btn)
		var drill := UiTheme.button(("Jogar desafio · " if c.can_train(athlete_index, key) else "Praticar sem evolução · ") + str(CareerDrill.TITLES[key]), func(): _start_drill(c, key), 0)
		drill.disabled = not c.can_practice(athlete_index, key)
		content.add_child(drill)
		var level := clampi(int(c.opts.get("difficulty", 1)), 0, 3)
		var id := PlayerData.training_record_id(key, level, athlete_index == 0)
		if pd.training_records.has(id):
			content.add_child(_training_record_line("spd_gk" if key == "spd" and athlete_index == 0 else key, level, pd.training_records[id]))
	var note := "Uma sessão a cada três partidas avaliadas do atleta. Cada sessão aumenta um atributo em um ponto, até o limite 20. Pratique sem créditos ou com atributo máximo para melhorar recordes; isso não concede pontos."
	if c.phase == "offseason" or c.next_user_fixture().is_empty():
		note += " As sessões poderão ser usadas quando houver uma próxima partida."
	content.add_child(UiTheme.label(note, 18, UiTheme.MUTED))
	if Game.career_save_error:
		content.add_child(UiTheme.label("Gravação não confirmada. Salve antes de sair.", 18, Color("fca5a5")))


func _open_training(i: int, feedback: String = "") -> void:
	var screen := SquadScreen.new()
	screen.show_training = true
	screen.athlete_index = i
	screen.drill_feedback = feedback
	Game.show_menu(screen)


func _start_drill(c: Career, key: String) -> void:
	var slot := athlete_index
	var token := c.begin_training_drill(slot, key)
	if token == "":
		return
	var fx := c.next_user_fixture()
	var opponent := int(fx[1] if int(fx[0]) == c.user_team else fx[0])
	var devices := InputRouter.connected_devices()
	var device := InputRouter.default_device()
	for preferred in c.opts.get("devices", []):
		if devices.has(preferred):
			device = str(preferred)
			break
	var cfg := {"teams": [c.user().clone(), c.team(opponent).clone()], "humans": [{"id": 0, "team": 0, "device": device}],
		"length": CareerDrill.DURATION, "difficulty": [1, int(c.opts.get("difficulty", 1))], "field_type": C.FIELD_COURT,
		"roleplay": true, "drill_slot": slot, "kickoff": 1 if key == "kep" else 0, "career_drill": {"slot": slot, "key": key, "keeper_sequence": key == "kep", "finishing_sequence": key == "sht", "passing_sequence": key == "pas", "defense_sequence": key == "tkl", "agility_course": key == "spd", "difficulty": int(c.opts.get("difficulty", 1))},
		"street_combat": false, "replays": false, "camera": Game.settings.get("camera_court", 0), "seed": randi(),
		"title": "Desafio · " + str(CareerDrill.TITLES[key]), "quit_text": "Abandonar desafio"}
	Game.play_match(cfg, func(result):
		var receipt: Dictionary = c.finish_training_drill(slot, key, token, result) if Game.career == c else {}
		var awarded := bool(receipt.get("awarded", false))
		var recorded := bool(receipt.get("recorded", false))
		var message := "Desafio concluído! +1 atributo." if awarded else ("Resultado registrado, sem aumento de atributo." if recorded else "Desafio não registrado. Nenhuma sessão consumida.")
		if bool(receipt.get("personal_best", false)):
			message += " Novo recorde pessoal!"
		if key == "kep":
			var report: Dictionary = result.get("drill", {})
			if bool(report.get("sequence", false)):
				message += " Defesas: %d/%d." % [int(report.get("progress", 0)), CareerDrill.SERIES_SIZE]
		if key == "sht":
			var precision_report: Dictionary = result.get("drill", {})
			if bool(precision_report.get("precision", false)):
				message += " Alvos: %d/%d." % [int(precision_report.get("progress", 0)), CareerDrill.SERIES_SIZE]
		if key == "pas":
			var pass_report: Dictionary = result.get("drill", {})
			if bool(pass_report.get("passing", false)):
				message += " Passes certos: %d/%d." % [int(pass_report.get("progress", 0)), CareerDrill.SERIES_SIZE]
		if key == "tkl":
			var defense_report: Dictionary = result.get("drill", {})
			if bool(defense_report.get("defending", false)):
				message += " Ações defensivas: %d/%d." % [int(defense_report.get("progress", 0)), CareerDrill.SERIES_SIZE]
		if key == "spd":
			var agility_report: Dictionary = result.get("drill", {})
			if bool(agility_report.get("agility", false)):
				message += " Circuito: %d/%d pontos." % [int(agility_report.get("progress", 0)), CareerDrill.AGILITY_GATES]
		if recorded and not Game.save_career():
			message += " Gravação não confirmada."
		_open_training(slot, message))


func _train(c: Career, key: String) -> void:
	if c.train_player(athlete_index, key):
		Game.save_career()
		_open_training(athlete_index)


func _training_record_line(key: String, level: int, row: Dictionary) -> Label:
	var base := "spd" if key == "spd_gk" else key
	var name := "Agilidade do goleiro" if key == "spd_gk" else str(Career.TRAINING_NAMES.get(base, base))
	var best := "%d/5" % int(row["best_score"])
	if base == "spd" and int(row["best_ticks"]) > 0:
		best = "%.2f s" % (float(row["best_ticks"]) * C.TICK)
	var label := UiTheme.label("%s · %s · Recorde %s (T%d) · %d/%d aprovados · %d evoluções" % [name, CareerDrill.SERIES_NAMES[level], best, int(row["best_year"]), int(row["successes"]), int(row["attempts"]), int(row["awards"])], 17, UiTheme.MUTED)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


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
