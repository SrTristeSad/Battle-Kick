class_name MatchFinale
extends CanvasLayer
## Short, skippable result ceremony. This never commits a career result.

signal skip_requested
var elapsed := 0.0
var duration := 2.6
var saved_camera := CameraRig.CAM_BROADCAST
var root: Control
var card: PanelContainer
var skip_button: Button
var progress: ProgressBar


class CupMark extends Control:
	func _draw() -> void:
		var factor := minf(size.x / 64.0, size.y / 60.0)
		if factor <= 0.0:
			return
		draw_set_transform((size - Vector2(64, 60) * factor) * 0.5, 0.0, Vector2.ONE * factor)
		var gold := Color("e9bd63")
		draw_polyline(PackedVector2Array([Vector2(17, 8), Vector2(5, 8), Vector2(5, 20), Vector2(11, 29), Vector2(22, 31)]), gold, 4.0, true)
		draw_polyline(PackedVector2Array([Vector2(47, 8), Vector2(59, 8), Vector2(59, 20), Vector2(53, 29), Vector2(42, 31)]), gold, 4.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(16, 3), Vector2(48, 3), Vector2(45, 24), Vector2(39, 34), Vector2(32, 39), Vector2(25, 34), Vector2(19, 24)]), gold)
		draw_rect(Rect2(28, 36, 8, 13), gold)
		draw_rect(Rect2(19, 48, 26, 5), gold)
		draw_rect(Rect2(14, 53, 36, 5), Color("a77837"))


func build(sim: MatchSim, cfg: Dictionary) -> void:
	layer = 6
	duration = MatchCelebration.finale_duration(sim, cfg)
	root = Control.new()
	root.theme = UiTheme.get_theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(card)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.085, 0.95)
	style.border_color = Color("e9bd63") if MatchCelebration.champion(sim, cfg) else Color("6caea5")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", style)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var winner := sim.winner()
	column.add_child(_label(MatchCelebration.finale_title(sim, cfg), 22, style.border_color))
	var emblems := HBoxContainer.new()
	emblems.mouse_filter = Control.MOUSE_FILTER_IGNORE
	emblems.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(emblems)
	if winner >= 0:
		var team := sim.teams[winner] as TeamData
		var crest := ClubCrest.for_team(team)
		crest.custom_minimum_size = Vector2(46, 52)
		emblems.add_child(crest)
		if MatchCelebration.champion(sim, cfg):
			var cup := CupMark.new()
			cup.custom_minimum_size = Vector2(64, 52)
			cup.mouse_filter = Control.MOUSE_FILTER_IGNORE
			emblems.add_child(cup)
		column.add_child(_label(team.name, 20, UiTheme.TEXT))
	else:
		for i in 2:
			var crest := ClubCrest.for_team(sim.teams[i] as TeamData)
			crest.custom_minimum_size = Vector2(46, 52)
			emblems.add_child(crest)
	var home := sim.teams[0] as TeamData
	var away := sim.teams[1] as TeamData
	column.add_child(_label("%s  %d – %d  %s" % [home.short, sim.score[0], sim.score[1], away.short], 22, Color.WHITE))
	var best := MatchReport.best(MatchReport.players(sim))
	if not best.is_empty():
		var star := _label("DESTAQUE · %s · %.1f" % [str(best["name"]), float(best["rating"])], 17, UiTheme.ACCENT2)
		star.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(star)
	progress = ProgressBar.new()
	progress.max_value = duration
	progress.show_percentage = false
	progress.custom_minimum_size.y = 5.0
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(progress)
	skip_button = UiTheme.primary(UiTheme.button("Ver relatório", func(): skip_requested.emit(), 170))
	skip_button.custom_minimum_size.y = 44
	skip_button.focus_mode = Control.FOCUS_NONE
	root.add_child(skip_button)


func _label(message: String, font: int, tint: Color) -> Label:
	var view := UiTheme.label(message, font, tint)
	view.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return view


func layout(area: Rect2) -> void:
	card.size = Vector2(minf(560.0, area.size.x * 0.82), 0.0)
	card.position = Vector2(area.get_center().x - card.size.x * 0.5, maxf(area.position.y, area.end.y - card.size.y))
	skip_button.position = Vector2(area.end.x - skip_button.size.x, area.position.y)


func step(dt: float) -> bool:
	elapsed = minf(duration, elapsed + clampf(dt, 0.0, 0.1))
	progress.value = elapsed
	return elapsed >= duration
