class_name MatchIntro
extends CanvasLayer
## Brief match title card over the actual field. The owner freezes simulation.

signal skip_requested
var elapsed := 0.0
var duration := MatchIntroPlan.REGULAR_SECONDS
var last_shot := -2
var saved_camera := CameraRig.CAM_BROADCAST
var root: Control
var card: PanelContainer
var skip_button: Button
var progress: ProgressBar
var stage_label: Label
var heading_label: Label
var crests: Array[Control] = []
var lineup_board: LineupBoard
var lineups: Array = []
var compact := false
var rules := ""
var regular_heading := ""
var shown_team := -2
var shown_ready := false


# Fixed-height, bounded graphic. Native labels provide the roster text
# and tooltips; the pitch only draws positions and shirt numbers.
class LineupPitch extends Control:
	var rows: Array = []
	var shirt := Color.WHITE

	func _draw() -> void:
		if size.x < 24.0 or size.y < 24.0:
			return
		var field := Rect2(Vector2(4, 4), size - Vector2(8, 8))
		var line := Color("78a899")
		draw_rect(field, Color("19382e"), true)
		draw_rect(field, line, false, 1.0)
		draw_line(Vector2(field.position.x, field.get_center().y), Vector2(field.end.x, field.get_center().y), line, 1.0)
		draw_arc(field.get_center(), minf(field.size.x, field.size.y) * 0.15, 0.0, TAU, 24, line, 1.0, true)
		var font := get_theme_default_font()
		var radius := minf(10.0, field.size.y * 0.085)
		for row in rows:
			var point: Vector2 = row["point"]
			var at := field.position + Vector2((point.x * 0.38 + 0.5) * field.size.x, (0.5 - point.y * 0.40) * field.size.y)
			draw_circle(at, radius + 1.5, Color("facc15") if bool(row["controlled"]) else Color("dbe3e8"), true, -1.0, true)
			draw_circle(at, radius, shirt, true, -1.0, true)
			var ink := Color.BLACK if shirt.get_luminance() > 0.55 else Color.WHITE
			var number := str(row["number"])
			var font_size := maxi(8, roundi(radius * 1.2))
			var width := font.get_string_size(number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
			draw_string(font, at + Vector2(-width * 0.5, font_size * 0.34), number, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, ink)


class LineupBoard extends HBoxContainer:
	var pitch: LineupPitch
	var list: GridContainer
	var labels: Array[Label] = []

	func build() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_theme_constant_override("separation", 12)
		pitch = LineupPitch.new()
		pitch.custom_minimum_size = Vector2(132, 112)
		pitch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(pitch)
		list = GridContainer.new()
		list.columns = 2
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		list.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		list.mouse_filter = Control.MOUSE_FILTER_IGNORE
		list.add_theme_constant_override("h_separation", 10)
		list.add_theme_constant_override("v_separation", 6)
		add_child(list)
		for i in 6:
			var label := UiTheme.label("", 16, UiTheme.TEXT)
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			list.add_child(label)
			labels.append(label)

	func show_lineup(rows: Array, shirt: Color) -> void:
		pitch.rows = rows
		pitch.shirt = shirt
		pitch.queue_redraw()
		for i in labels.size():
			var label := labels[i]
			label.visible = i < rows.size()
			if not label.visible:
				continue
			var row: Dictionary = rows[i]
			var control := " ★" if bool(row["controlled"]) else ""
			label.text = "%02d  %s  %s%s" % [row["number"], row["role"], row["name"], control]
			label.tooltip_text = "%s · %s · nível %.1f%s" % [row["name"], row["role"], row["rating"], " · controle humano" if bool(row["controlled"]) else ""]
			label.add_theme_color_override("font_color", UiTheme.ACCENT2 if bool(row["controlled"]) else UiTheme.TEXT)

	func fit(width: float, tight: bool) -> void:
		pitch.visible = not tight and width >= 510.0
		pitch.custom_minimum_size = Vector2(132, 106)
		for label in labels:
			label.add_theme_font_size_override("font_size", 13 if tight else 16)


func build(sim: MatchSim, cfg: Dictionary, shirts: Array) -> void:
	layer = 6
	duration = MatchIntroPlan.duration(cfg)
	root = Control.new()
	root.theme = UiTheme.get_theme()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	card = PanelContainer.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.055, 0.085, 0.94)
	style.border_color = Color("e9b971") if MatchIntroPlan.feature(cfg) != "PARTIDA" else Color("6caea5")
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(10)
	card.add_theme_stylebox_override("panel", style)
	root.add_child(card)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	card.add_child(column)
	var field: String = str(C.FIELD_NAMES[sim.field_type]).to_upper()
	var title := _label(field + " · " + MatchIntroPlan.feature(cfg), 20, style.border_color)
	column.add_child(title)
	regular_heading = str(cfg.get("title", "Partida"))
	rules = MatchIntroPlan.match_rules(sim)
	heading_label = _label(rules, 16, UiTheme.MUTED)
	column.add_child(heading_label)
	lineups.clear()
	for i in 2:
		lineups.append({"rows": MatchIntroPlan.lineup(sim, i), "shirt": shirts[i], "name": (sim.teams[i] as TeamData).name})
	var teams := HBoxContainer.new()
	teams.mouse_filter = Control.MOUSE_FILTER_IGNORE
	teams.add_theme_constant_override("separation", 10)
	column.add_child(teams)
	for i in 2:
		var team := sim.teams[i] as TeamData
		var side := VBoxContainer.new()
		side.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 2)
		teams.add_child(side)
		var crest := ClubCrest.for_team(team)
		crest.custom_minimum_size = Vector2(44, 48)
		crest.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		side.add_child(crest)
		crests.append(crest)
		var name := _label(team.name, 20, UiTheme.TEXT)
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.tooltip_text = team.name
		side.add_child(name)
		var shirt := ColorRect.new()
		shirt.color = shirts[i]
		shirt.custom_minimum_size = Vector2(58, 4)
		shirt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		shirt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		side.add_child(shirt)
		side.add_child(_label(("CASA" if i == 0 else "VISITANTE") + (" · " + team.formation if sim.field_type == C.FIELD_COURT else " · 3 × 3"), 14, UiTheme.MUTED))
		side.add_child(_label(MatchIntroPlan.control_label(sim, i), 13, UiTheme.MUTED))
		if i == 0:
			var vs := _label("VS", 22, UiTheme.ACCENT2)
			vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			teams.add_child(vs)
	stage_label = _label("APRESENTAÇÃO", 14, UiTheme.MUTED)
	column.add_child(stage_label)
	lineup_board = LineupBoard.new()
	lineup_board.build()
	column.add_child(lineup_board)
	lineup_board.hide()
	progress = ProgressBar.new()
	progress.max_value = duration
	progress.show_percentage = false
	progress.custom_minimum_size.y = 5.0
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(progress)
	skip_button = UiTheme.button("Pular", func(): skip_requested.emit(), 132)
	skip_button.custom_minimum_size.y = 42
	skip_button.focus_mode = Control.FOCUS_NONE
	root.add_child(skip_button)


func _label(message: String, font: int, tint: Color) -> Label:
	var view := UiTheme.label(message, font, tint)
	view.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return view


func layout(area: Rect2) -> void:
	var width := minf(760.0, area.size.x)
	compact = area.size.y < 440.0 or width < 480.0
	for crest in crests:
		crest.visible = not compact
	lineup_board.fit(width - 20.0, compact)
	# For extreme window heights, keep the current team title and the
	# skip action rather than covering the entire field with a roster.
	lineup_board.visible = shown_team >= 0 and area.size.y >= (238.0 if compact else 350.0)
	card.size = Vector2(width, 0)
	card.position = Vector2(area.get_center().x - card.size.x * 0.5, maxf(area.position.y, area.end.y - card.size.y))
	skip_button.position = Vector2(maxf(area.position.x, area.end.x - skip_button.size.x), area.position.y)


func step(dt: float) -> bool:
	elapsed = minf(duration, elapsed + clampf(dt, 0.0, 0.1))
	progress.value = elapsed
	var shot := MatchIntroPlan.shot_team(elapsed, duration)
	var ready := MatchIntroPlan.ready_stage(elapsed, duration)
	if shot != shown_team or ready != shown_ready:
		shown_team = shot
		shown_ready = ready
		if shot < 0:
			stage_label.text = "TUDO PRONTO PARA O INÍCIO" if ready else "VISÃO DO CAMPO"
			heading_label.text = rules
			lineup_board.hide()
		else:
			var data: Dictionary = lineups[shot]
			stage_label.text = "ESCALAÇÃO · " + ("CASA" if shot == 0 else "VISITANTE") + " · ★ Controle humano"
			heading_label.text = str(data["name"])
			lineup_board.show_lineup(data["rows"], data["shirt"])
			lineup_board.show()
	return elapsed >= duration
