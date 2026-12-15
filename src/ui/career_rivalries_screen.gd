class_name CareerRivalriesScreen
extends Screen

var c: Career
var selector: OptionButton
var detail: VBoxContainer
var entries: Dictionary
var ordered: Array[int] = []


func _ready() -> void:
	c = Game.career
	base("Retrospectos", c.user().name, 760.0, true)
	var explanation := UiTheme.label("Confrontos registrados desde a temporada %d. As rivalidades são baseadas nos resultados, sem alterar a jogabilidade." % c.rivalry_since, 17, UiTheme.MUTED)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(explanation)
	entries = CareerRivalries.records(c)
	ordered = CareerRivalries.ordered_opponents(c)
	var rivals := []
	for id in ordered:
		var row: Dictionary = entries[str(id)]
		if CareerRivalries.intensity(row) >= 12:
			rivals.append(c.team(id).name)
		if rivals.size() >= 3:
			break
	var caption := UiTheme.label("Principais rivais: " + (", ".join(rivals) if not rivals.is_empty() else "Nenhuma rivalidade formada"), 18, UiTheme.ACCENT2)
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(caption)
	# Recorded opponents first, followed by clubs not yet encountered.
	var remaining: Array[int] = []
	for obj in c.teams:
		var team := obj as TeamData
		if team.id != c.user_team and not ordered.has(team.id):
			remaining.append(team.id)
	remaining.sort_custom(func(a, b): return c.team(a).name < c.team(b).name if c.team(a).name != c.team(b).name else a < b)
	ordered.append_array(remaining)
	content.add_child(Screen.section("Escolher adversário"))
	selector = OptionButton.new()
	selector.custom_minimum_size.y = UiTheme.button_h()
	selector.fit_to_longest_item = false
	selector.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	for id in ordered:
		var row: Dictionary = entries.get(str(id), CareerRivalries.empty_record())
		selector.add_item("%s · %d J" % [c.team(id).name, int(row["played"])], id)
	content.add_child(selector)
	detail = VBoxContainer.new()
	detail.add_theme_constant_override("separation", 8)
	content.add_child(detail)
	selector.item_selected.connect(_select)
	var fx := c.next_user_fixture()
	var selected := 0
	if not fx.is_empty():
		var opponent := int(fx[1] if int(fx[0]) == c.user_team else fx[0])
		selected = maxi(0, ordered.find(opponent))
	if not ordered.is_empty():
		selector.select(selected)
		_select(selected)
	footer.add_child(UiTheme.button("Voltar", back, 200))
	focus_first()


func _select(index: int) -> void:
	if index < 0 or index >= ordered.size():
		return
	for child in detail.get_children():
		detail.remove_child(child)
		child.queue_free()
	var id := ordered[index]
	var opponent := c.team(id)
	var row: Dictionary = entries.get(str(id), CareerRivalries.empty_record())
	var panel := Screen.panel()
	detail.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	panel.add_child(column)
	var banner := Screen.hbox(12)
	banner.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(banner)
	banner.add_child(ClubCrest.for_team(c.user()))
	var summary := VBoxContainer.new()
	summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	banner.add_child(summary)
	var club := UiTheme.label(opponent.name, 23, UiTheme.TEXT)
	club.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	club.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_child(club)
	var status := UiTheme.label(CareerRivalries.description(row), 17, UiTheme.ACCENT2)
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	summary.add_child(status)
	banner.add_child(ClubCrest.for_team(opponent))
	var numbers := UiTheme.label(CareerRivalries.brief(row), 22, UiTheme.TEXT)
	numbers.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(numbers)
	var goals := UiTheme.label("Gols pró: %d · Gols contra: %d" % [int(row["gf"]), int(row["ga"])], 18, UiTheme.MUTED)
	goals.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(goals)
	var played := int(row["played"])
	if played <= 0:
		var empty := UiTheme.label("Ainda não há resultado registrado contra este clube.", 17, UiTheme.MUTED)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(empty)
		return
	var meter := ProgressBar.new()
	meter.max_value = played
	meter.value = int(row["wins"])
	meter.show_percentage = false
	meter.custom_minimum_size.y = 9.0
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(meter)
	column.add_child(UiTheme.label("Vitórias: %d%% · Jogos decididos por até um gol: %d · Mata-matas: %d" % [roundi(100.0 * float(row["wins"]) / float(played)), int(row["close"]), int(row["knockouts"])], 16, UiTheme.MUTED))
	detail.add_child(Screen.section("Últimos confrontos"))
	var recent: Array = row["recent"]
	for i in range(recent.size() - 1, -1, -1):
		var game: Dictionary = recent[i]
		var gf := int(game["gf"])
		var ga := int(game["ga"])
		var color := Color("86d9a6") if gf > ga else (Color("f0a5a5") if gf < ga else UiTheme.MUTED)
		var item := UiTheme.label("T%d · %s · %s · %d × %d · %s" % [int(game["season"]), str(game["label"]), "Casa" if game["home"] else "Fora", gf, ga, "Vitória" if gf > ga else ("Empate" if gf == ga else "Derrota")], 19, color)
		item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		detail.add_child(item)


func back() -> void:
	Game.show_menu(CareerHub.new())
