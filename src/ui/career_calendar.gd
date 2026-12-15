class_name CareerCalendar
extends Screen
## The club's actual season fixtures, not the next year's league membership.

func _ready() -> void:
	var c: Career = Game.career
	base("Calendário", "%s · Temporada %d · %s" % [c.user().name, c.season, Career.div_name(c.season_user_div())], 900.0, true)
	var fixtures := c.user_calendar()
	var played := 0
	for item in fixtures:
		if not item["score"].is_empty() and not item["knockout"]:
			played += 1
	content.add_child(UiTheme.label("FASE DE LIGA · %d/%d rodadas" % [played, Career.ROUNDS], 20, UiTheme.ACCENT2))
	var added_playoffs := false
	for item in fixtures:
		if item["knockout"] and not added_playoffs:
			added_playoffs = true
			content.add_child(Screen.section("Fase final"))
		var panel := Screen.panel()
		content.add_child(panel)
		var row := VBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		panel.add_child(row)
		var at_home := int(item["home"]) == c.user_team
		var opponent := c.team(int(item["away"] if at_home else item["home"]))
		var date_text := str(item["label"]) + (" · CASA" if at_home else " · FORA")
		var score: Array = item["score"]
		var status := "A disputar"
		var color := UiTheme.MUTED
		if item["current"]:
			status = "Próxima partida"
			color = UiTheme.ACCENT2
		elif score.size() == 2:
			var gf := int(score[0] if at_home else score[1])
			var ga := int(score[1] if at_home else score[0])
			status = "%d × %d · %s" % [gf, ga, "Vitória" if gf > ga else ("Empate" if gf == ga else "Derrota")]
			color = Color("86d9a6") if gf > ga else (Color("f0a5a5") if gf < ga else UiTheme.TEXT)
		row.add_child(UiTheme.label(date_text + "  ·  " + status, 16, color))
		var name_label := UiTheme.label(opponent.name, 22)
		name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(name_label)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func back() -> void:
	Game.show_menu(CareerHub.new())
