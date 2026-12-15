class_name CareerGoalsScreen
extends Screen


func _ready() -> void:
	var c: Career = Game.career
	base("Metas e troféus", "%s · Temporada %d" % [c.user().name, c.season], 800.0, true)
	content.add_child(UiTheme.label("Medalhas conquistadas: %d" % CareerAwards.medal_total(c), 23, UiTheme.ACCENT2))
	var expl := UiTheme.label("Medalhas registram seu desempenho nas temporadas. Troféus ficam na carreira. Nenhum deles altera os atributos.", 17, UiTheme.MUTED)
	expl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(expl)
	content.add_child(Screen.section("Objetivos da temporada"))
	for goal in CareerAwards.goals(c):
		var panel := Screen.panel()
		content.add_child(panel)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		panel.add_child(column)
		var achieved := bool(goal["achieved"])
		var settled := bool(goal["settled"])
		var color := Color("86d9a6") if achieved else (UiTheme.MUTED if settled else UiTheme.TEXT)
		var title := UiTheme.label(str(goal["title"]), 21, color)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(title)
		var detail := UiTheme.label(str(goal["detail"]), 17, UiTheme.MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(detail)
		var value := int(goal["value"])
		var target := int(goal["target"])
		var meter := ProgressBar.new()
		meter.max_value = target
		meter.value = mini(value, target)
		meter.show_percentage = false
		meter.custom_minimum_size.y = 8.0
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(meter)
		var status := "Medalha conquistada" if achieved else ("Não alcançado" if settled else "Em andamento")
		column.add_child(UiTheme.label("%d/%d · %s" % [value, target, status], 16, color))
	content.add_child(Screen.section("Troféus permanentes · %d/%d" % [c.achievements.size(), CareerAwards.TROPHIES.size()]))
	for id in CareerAwards.TROPHIES:
		var data: Array = CareerAwards.TROPHIES[id]
		var panel := Screen.panel()
		content.add_child(panel)
		var column := VBoxContainer.new()
		panel.add_child(column)
		var earned := c.achievements.has(id)
		var title := UiTheme.label(str(data[0]) + (" · Temporada %d" % int(c.achievements[id]) if earned else " · Não conquistado"), 19, UiTheme.ACCENT2 if earned else UiTheme.MUTED)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(title)
		var detail := UiTheme.label(str(data[1]), 17, UiTheme.TEXT if earned else UiTheme.MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		column.add_child(detail)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func back() -> void:
	Game.show_menu(CareerHub.new())
