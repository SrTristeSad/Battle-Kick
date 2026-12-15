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
	var heading := str(cfg.get("title", "Partida"))
	if sim.field_type == C.FIELD_STREET:
		heading = "3 × 3 · " + ("Terra" if sim.surface_type == C.SURFACE_DIRT else "Asfalto")
	elif heading == "Partida":
		heading = "6 × 6 · Futebol de quadra"
	column.add_child(_label(heading.substr(0, 100), 16, UiTheme.MUTED))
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
		side.add_child(_label(("CASA" if i == 0 else "VISITANTE") + (" · " + team.formation if sim.field_type == C.FIELD_COURT else ""), 14, UiTheme.MUTED))
		if i == 0:
			var vs := _label("VS", 22, UiTheme.ACCENT2)
			vs.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			teams.add_child(vs)
	stage_label = _label("APRESENTAÇÃO", 14, UiTheme.MUTED)
	column.add_child(stage_label)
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
	var width := minf(640.0, area.size.x * 0.80)
	card.size = Vector2(width, 0)
	card.position = Vector2(area.get_center().x - card.size.x * 0.5, maxf(area.position.y, area.end.y - card.size.y))
	skip_button.position = Vector2(area.end.x - skip_button.size.x, area.position.y)


func step(dt: float) -> bool:
	elapsed = minf(duration, elapsed + clampf(dt, 0.0, 0.1))
	progress.value = elapsed
	var shot := MatchIntroPlan.shot_team(elapsed, duration)
	if shot != last_shot:
		stage_label.text = "VISÃO DO CAMPO" if shot < 0 else ("EQUIPE DA CASA" if shot == 0 else "EQUIPE VISITANTE")
	return elapsed >= duration
