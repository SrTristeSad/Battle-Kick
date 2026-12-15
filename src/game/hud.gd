class_name MatchHud
extends CanvasLayer
## Scoreboard, banners, shot power bar, pause menu and full-time summary.

signal resume_requested
signal replay_requested
signal highlight_requested(id: int)
signal camera_requested
signal camera_selected(mode: int)
signal tactic_requested
signal quit_requested
signal continue_requested
signal interruption_requested
signal device_requested
signal training_reset_requested

var root: Control
var scoreboard: PanelContainer
var touch_layout_enabled := false
var touch_controls_active := false
var touch_size_multiplier := 1.0
var touch_layout_mode := MatchLayout.COMPACT
var touch_button_offsets := {}
var touch_button_styles := {}
var combat_layout := false
var radar_fits := true
var _radar_requested := true
var scoreboard_row: HBoxContainer
var scoreboard_style: StyleBoxFlat
var resistance_label: Label
var _resistance_percent := -1
var ability_card: PanelContainer
var traffic_label: Label
var traffic_bar: ProgressBar
var traffic_panel: PanelContainer
var match_title: Label
var score_lbl: Label
var clock_lbl: Label
var name0: Label
var name1: Label
var banner: Label
var banner_t := 0.0
var hint_t := 0.0
var sub_banner: Label
var replay_lbl: Label
var commentary_label: Label
var power: ProgressBar
var hint: Label
var pause_layer: ColorRect
var pause_panel: PanelContainer
var replay_btn: Button
var training_panel: PanelContainer
var training_title: Label
var training_text: Label
var _training_success := false
var cam_btn: Button
var camera_panel: PanelContainer
var camera_grid: GridContainer
var camera_scroll: ScrollContainer
var camera_current: Label
var camera_back: Button
var camera_choices: Array = []
var tactic_btn: Button
var device_btn: Button
var ft_panel: PanelContainer
var ft_layer: ColorRect
var ft_scroll: ScrollContainer
var ft_continue: Button
var highlight_overlay: PanelContainer
var highlight_title: Label
var highlight_return: Button
var _highlight_hidden: Array[Control] = []
var _highlight_focus: Control
var interruption_btn: Button
var quit_text := "Sair da partida"
var combat_bars: Array[ProgressBar] = []
var combat_bg: StyleBoxFlat
var combat_fill: StyleBoxFlat
var combat_low: StyleBoxFlat
var combat_block: StyleBoxFlat
var ability_panel: VBoxContainer
var ability_label: Label
var ability_energy: ProgressBar
var ability_status: Label
var ability_fills: Array[StyleBoxFlat] = []
var radar: MatchRadar
var play_guide: PlayGuide
var _score_key := Vector2i(-1, -1)
var _clock_key := -999
var _ability_kind := -1
var _ability_player := -1
var _ability_percent := -1


func build(sim: MatchSim, title: String, shirt: Array, touch_layout: bool = false) -> void:
	layer = 5
	touch_layout_enabled = touch_layout
	touch_controls_active = touch_layout
	combat_layout = sim.street_combat
	if Game:
		_radar_requested = bool(Game.settings.get("radar_visible", true))
		touch_size_multiplier = clampf(float(Game.settings.get("touch_size", 1.0)), 0.65, 1.8)
		touch_layout_mode = MatchLayout.preset(str(Game.settings.get("touch_layout", "compact")))
		touch_button_offsets = MatchLayout.offsets_for(Game.settings, touch_layout_mode)
		touch_button_styles = MatchLayout.styles_for(Game.settings, touch_layout_mode)
	root = Control.new()
	root.theme = UiTheme.get_theme()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	play_guide = PlayGuide.new()
	root.add_child(play_guide)
	play_guide.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	play_guide.hide()
	# Compact, fixed-width scoreboard with no instructional copy.
	var board := PanelContainer.new()
	scoreboard = board
	board.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.025, 0.04, 0.065, 0.94)
	sb.border_color = Color("394b60")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	scoreboard_style = sb
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	board.add_theme_stylebox_override("panel", sb)
	root.add_child(board)
	var hb := HBoxContainer.new()
	scoreboard_row = hb
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_theme_constant_override("separation", 8)
	board.add_child(hb)
	var t0: TeamData = sim.teams[0]
	var t1: TeamData = sim.teams[1]
	hb.add_child(UiTheme.chip(shirt[0], Vector2(5, 22)))
	name0 = UiTheme.label(t0.short, 18, Color.WHITE)
	name0.custom_minimum_size.x = 56
	name0.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name0.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(name0)
	score_lbl = UiTheme.label("0 - 0", 26, Color("fff4d5"))
	score_lbl.custom_minimum_size = Vector2(76, 0)
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(score_lbl)
	name1 = UiTheme.label(t1.short, 18, Color.WHITE)
	name1.custom_minimum_size.x = 56
	name1.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(name1)
	hb.add_child(UiTheme.chip(shirt[1], Vector2(5, 22)))
	var sep := ColorRect.new()
	sep.color = Color(1, 1, 1, 0.15)
	sep.custom_minimum_size = Vector2(1, 22)
	hb.add_child(sep)
	clock_lbl = UiTheme.label("3:00", 18, UiTheme.ACCENT2)
	clock_lbl.custom_minimum_size = Vector2(68, 0)
	clock_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hb.add_child(clock_lbl)
	match_title = UiTheme.label(C.FIELD_NAMES[sim.field_type].to_upper() + ("  ·  3 X 3" if sim.field_type == C.FIELD_STREET else "  ·  6 X 6"), 14, UiTheme.TEXT)
	match_title.add_theme_constant_override("outline_size", 5)
	match_title.add_theme_color_override("font_outline_color", Color("101827"))
	match_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(match_title)
	# Short event banners sit above the action, not across the field.
	banner = UiTheme.label("", 32, Color.WHITE)
	banner.add_theme_constant_override("outline_size", 10)
	banner.add_theme_color_override("font_outline_color", Color("052e16"))
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(banner)
	sub_banner = UiTheme.label("", 16, UiTheme.ACCENT2)
	sub_banner.add_theme_constant_override("outline_size", 8)
	sub_banner.add_theme_color_override("font_outline_color", Color.BLACK)
	sub_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_banner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	root.add_child(sub_banner)
	replay_lbl = UiTheme.label("● REPRISE", 18, Color("f87171"))
	replay_lbl.visible = false
	root.add_child(replay_lbl)
	commentary_label = UiTheme.label("", 18, Color.WHITE)
	commentary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	commentary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	commentary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	commentary_label.add_theme_constant_override("outline_size", 8)
	commentary_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	commentary_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	commentary_label.hide()
	root.add_child(commentary_label)
	power = ProgressBar.new()
	power.show_percentage = false
	power.custom_minimum_size = Vector2(90, 12)
	power.size = Vector2(90, 12)
	power.max_value = 1.0
	power.visible = false
	root.add_child(power)
	hint = UiTheme.label("", 18, UiTheme.MUTED)
	hint.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.position = Vector2(-640, -40)
	hint.size = Vector2(1280, 30)
	root.add_child(hint)
	hint.hide()
	if sim.street_combat:
		_build_combat_bars(sim.players.size())
		_build_ability_panel()
	_build_street_radar(sim, shirt, touch_layout)
	if sim.field_type == C.FIELD_STREET:
		_build_traffic_panel()
	_build_pause()
	if touch_layout_enabled:
		interruption_btn = UiTheme.button("Pausa", func(): interruption_requested.emit(), 170)
		interruption_btn.hide()
		root.add_child(interruption_btn)
	root.resized.connect(_layout_hud)
	_layout_hud.call_deferred()


func configure_training(allow_reset: bool = true) -> void:
	if training_panel != null:
		return
	training_panel = PanelContainer.new()
	training_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.05, 0.08, 0.91)
	style.border_color = Color("739fbd")
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(8)
	training_panel.add_theme_stylebox_override("panel", style)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 4)
	training_panel.add_child(stack)
	training_title = UiTheme.label("", 17, Color("b7e4f1"))
	training_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	training_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(training_title)
	training_text = UiTheme.label("", 17, Color.WHITE)
	training_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	training_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	training_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(training_text)
	root.add_child(training_panel)
	training_panel.hide()
	replay_btn.text = "Repor bola"
	if not allow_reset:
		replay_btn.hide()
	_layout_hud.call_deferred()


func show_training(heading: String, message: String, active: bool, success: bool) -> void:
	if training_panel == null:
		return
	if training_title.text != heading:
		training_title.text = heading
	if training_text.text != message:
		training_text.text = message
	if success != _training_success:
		_training_success = success
		training_title.add_theme_color_override("font_color", Color("86efac") if success else Color("b7e4f1"))
	if training_panel.visible != active:
		training_panel.visible = active


func _build_street_radar(sim: MatchSim, shirt: Array, touch_layout: bool) -> void:
	radar = MatchRadar.new()
	radar.configure(sim.field_type, shirt, sim.goal_marker_types)
	root.add_child(radar)
	radar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	radar.offset_left = -MatchRadar.PANEL_SIZE.x * 0.5
	radar.offset_right = MatchRadar.PANEL_SIZE.x * 0.5
	radar.offset_bottom = -14.0 if touch_layout else -48.0
	radar.offset_top = radar.offset_bottom - MatchRadar.PANEL_SIZE.y


static func safe_rect(viewport_size: Vector2, insets: Vector4 = Vector4.ZERO) -> Rect2:
	var top_left := Vector2(insets.x, insets.y) + Vector2(14, 10)
	var bottom_right := viewport_size - Vector2(insets.z, insets.w) - Vector2(14, 10)
	return Rect2(top_left, (bottom_right - top_left).max(Vector2(1, 1)))


func _safe_area() -> Rect2:
	var insets := Vector4.ZERO
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		var safe := DisplayServer.get_display_safe_area()
		var pixels := DisplayServer.screen_get_size()
		if safe.size.x > 0 and safe.size.y > 0 and pixels.x > 0 and pixels.y > 0:
			var ratio := root.size / Vector2(pixels)
			insets = Vector4(safe.position.x * ratio.x, safe.position.y * ratio.y,
				maxf(0, pixels.x - safe.end.x) * ratio.x, maxf(0, pixels.y - safe.end.y) * ratio.y)
	return safe_rect(root.size, insets)


func set_touch_controls_active(active: bool) -> void:
	if active == touch_controls_active:
		return
	touch_controls_active = active
	_layout_hud()


func _layout_scoreboard(area: Rect2) -> void:
	var compact := area.size.x < 920.0
	var font := 16 if compact else 19
	name0.add_theme_font_size_override("font_size", font)
	name1.add_theme_font_size_override("font_size", font)
	name0.custom_minimum_size.x = 36.0 if compact else 56.0
	name1.custom_minimum_size.x = name0.custom_minimum_size.x
	score_lbl.add_theme_font_size_override("font_size", 22 if compact else 26)
	score_lbl.custom_minimum_size.x = 58.0 if compact else 76.0
	clock_lbl.add_theme_font_size_override("font_size", 16 if compact else 18)
	clock_lbl.custom_minimum_size.x = 58.0 if compact else 68.0
	scoreboard_row.add_theme_constant_override("separation", 5 if compact else 8)
	scoreboard_style.content_margin_left = 7.0 if compact else 10.0
	scoreboard_style.content_margin_right = scoreboard_style.content_margin_left
	scoreboard.position = area.position
	scoreboard.reset_size()


func _layout_hud() -> void:
	if root.size.x < 1.0 or root.size.y < 1.0:
		return
	var area := _safe_area()
	_layout_highlight()
	_layout_scoreboard(area)
	match_title.position = area.position + Vector2(2, scoreboard.size.y + 3)
	var header_bottom := maxf(area.position.y + 62.0, match_title.position.y + match_title.get_combined_minimum_size().y)
	if ability_card != null:
		ability_card.reset_size()
		ability_card.position = Vector2(area.end.x - ability_card.size.x, area.position.y)
		if ability_card.visible:
			header_bottom = maxf(header_bottom, ability_card.position.y + ability_card.size.y)
	replay_lbl.position = Vector2(area.end.x - 112, area.position.y)
	var notice := MatchLayout.notice_rect(area, header_bottom, 520.0, 64.0)
	banner.position = notice.position
	banner.size = Vector2(notice.size.x, minf(42.0, notice.size.y))
	banner.add_theme_font_size_override("font_size", 26 if area.size.x < 920.0 else 32)
	sub_banner.position = notice.position + Vector2(0, 40)
	sub_banner.size = Vector2(notice.size.x, 24)
	var lane := MatchLayout.bottom_lane(area, touch_size_multiplier, combat_layout, touch_layout_mode, touch_button_offsets, touch_button_styles) if touch_controls_active else area
	var radar_extent := MatchLayout.radar_size(lane, MatchRadar.PANEL_SIZE)
	radar_fits = radar_extent.x >= 100.0
	if radar != null:
		radar.set_anchors_preset(Control.PRESET_TOP_LEFT)
		radar.set_display_size(radar_extent)
		radar.position = Vector2(lane.get_center().x - radar_extent.x * 0.5, area.end.y - radar_extent.y)
		if not radar_fits:
			radar.hide()
	var reserved_radar_height := radar_extent.y if radar_fits and _radar_requested else 0.0
	var caption := MatchLayout.caption_rect(area, lane, reserved_radar_height, touch_controls_active, notice.end.y + 8.0)
	commentary_label.position = caption.position
	commentary_label.size = caption.size
	commentary_label.add_theme_font_size_override("font_size", 16 if area.size.x < 920.0 else 18)
	if training_panel != null:
		training_title.add_theme_font_size_override("font_size", 14 if area.size.x < 920.0 else 17)
		training_text.add_theme_font_size_override("font_size", 15 if area.size.x < 920.0 else 17)
		var lesson := MatchLayout.notice_rect(area, notice.end.y, 600.0, 86.0)
		training_panel.position = lesson.position
		training_panel.size = lesson.size
	if interruption_btn != null:
		interruption_btn.reset_size()
		interruption_btn.position = Vector2(area.get_center().x - interruption_btn.size.x * 0.5, area.position.y)
	if traffic_panel != null:
		traffic_panel.reset_size()
		traffic_panel.position = Vector2(area.get_center().x - traffic_panel.size.x * 0.5, notice.position.y)


func show_commentary(message: String) -> void:
	if commentary_label == null:
		return
	if commentary_label.text != message:
		commentary_label.text = message
		commentary_label.visible = not message.is_empty()


func update_interruption(replaying: bool, traffic: bool) -> void:
	if interruption_btn == null:
		return
	var show_button := replaying or traffic
	if show_button:
		interruption_btn.text = "Pular reprise" if replaying else "Pausa"
		if not interruption_btn.visible:
			interruption_btn.show()
			_layout_hud.call_deferred()
	else:
		interruption_btn.hide()


func _build_traffic_panel() -> void:
	traffic_panel = PanelContainer.new()
	traffic_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _bar_style(Color(0.15, 0.10, 0.025, 0.94))
	style.set_content_margin_all(9)
	style.border_color = Color("f5b83e")
	style.set_border_width_all(1)
	traffic_panel.add_theme_stylebox_override("panel", style)
	root.add_child(traffic_panel)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	traffic_panel.add_child(stack)
	traffic_label = UiTheme.label("CARRO PASSANDO", 18, Color("ffe09a"))
	traffic_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(traffic_label)
	traffic_bar = ProgressBar.new()
	traffic_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	traffic_bar.custom_minimum_size = Vector2(206, 8)
	traffic_bar.show_percentage = false
	traffic_bar.max_value = 1.0
	traffic_bar.add_theme_stylebox_override("background", _bar_style(Color("3d3224")))
	traffic_bar.add_theme_stylebox_override("fill", _bar_style(Color("f5b83e")))
	stack.add_child(traffic_bar)
	traffic_panel.hide()


func update_traffic(sim: MatchSim, enabled: bool) -> void:
	if traffic_panel == null:
		return
	var active := enabled and sim.phase == C.PH_TRAFFIC
	if traffic_panel.visible != active:
		traffic_panel.visible = active
		# The traffic card replaces the transient banner rather than drawing
		# two messages in the same region. The timer still expires normally.
		banner.visible = not active
		sub_banner.visible = not active
		_layout_hud.call_deferred()
	if traffic_panel.visible:
		var title := "CARROS PASSANDO" if sim.traffic_count == 2 else "CARRO PASSANDO"
		if traffic_label.text != title:
			traffic_label.text = title
			_layout_hud.call_deferred()
		traffic_bar.value = clampf(1.0 - sim.traffic_elapsed() / C.TRAFFIC_TOTAL_TIME, 0.0, 1.0)


func update_play_guide(sim: MatchSim, camera: Camera3D, views: Array, ball_world: Vector3, enabled: bool, preview_enabled: bool) -> void:
	if play_guide != null:
		play_guide.present(sim, camera, views, ball_world, _safe_area(), enabled, preview_enabled)


func update_radar(sim: MatchSim, enabled: bool, dt: float, camera: CameraRig = null) -> void:
	if radar != null:
		var subject := -1
		var forward := Vector2.ZERO
		if camera != null and camera.player_subject >= 0 and CameraRig.personal_mode(camera.mode):
			subject = camera.player_subject
			forward = camera.screen_to_world(Vector2.UP)
		radar.present(sim, enabled and radar_fits, dt, subject, forward)


func _bar_style(c: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = c
	style.set_corner_radius_all(3)
	return style


func _build_combat_bars(count: int) -> void:
	combat_bg = _bar_style(Color(0.03, 0.05, 0.08, 0.88))
	combat_fill = _bar_style(Color("fbbf24"))
	combat_low = _bar_style(Color("fb7185"))
	combat_block = _bar_style(Color("67e8f9"))
	for i in count:
		var bar := ProgressBar.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.show_percentage = false
		bar.max_value = C.COMBAT_MAX
		bar.size = Vector2(54, 7)
		bar.add_theme_stylebox_override("background", combat_bg)
		bar.add_theme_stylebox_override("fill", combat_fill)
		bar.hide()
		root.add_child(bar)
		combat_bars.append(bar)


func update_combat(sim: MatchSim, camera: Camera3D, views: Array, show_bars: bool) -> void:
	if not show_bars:
		for bar in combat_bars:
			if bar.visible:
				bar.hide()
		return
	var area := _safe_area()
	for i in combat_bars.size():
		var bar := combat_bars[i]
		var p := sim.players[i] as SimPlayer
		if not p.active or p.human >= 0 or (p.resistance >= C.COMBAT_MAX - 0.5 and not p.blocking):
			if bar.visible:
				bar.hide()
			continue
		var v := views[i] as PlayerView
		var world_pos := v.global_position + Vector3(0, 2.05, 0)
		bar.visible = not camera.is_position_behind(world_pos)
		if not bar.visible:
			continue
		bar.value = p.resistance
		bar.position = camera.unproject_position(world_pos) + Vector2(-27, -4)
		if not area.encloses(bar.get_rect()):
			bar.hide()
			continue
		var fill := combat_block if p.blocking else (combat_low if p.resistance < 35.0 else combat_fill)
		if bar.get_theme_stylebox("fill") != fill:
			bar.add_theme_stylebox_override("fill", fill)


var resistance_bar: ProgressBar
var player_label: Label


func _build_ability_panel() -> void:
	ability_card = PanelContainer.new()
	ability_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := _bar_style(Color(0.035, 0.05, 0.08, 0.87))
	style.set_content_margin_all(8)
	ability_card.add_theme_stylebox_override("panel", style)
	root.add_child(ability_card)
	ability_panel = VBoxContainer.new()
	ability_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_panel.add_theme_constant_override("separation", 3)
	ability_card.add_child(ability_panel)
	player_label = UiTheme.label("", 15, Color.WHITE)
	player_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ability_panel.add_child(player_label)
	ability_label = UiTheme.label("", 14, Color("e9d5ff"))
	ability_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ability_panel.add_child(ability_label)
	ability_energy = ProgressBar.new()
	ability_energy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_energy.show_percentage = false
	ability_energy.custom_minimum_size = Vector2(174, 9)
	ability_energy.max_value = C.POWER_MAX
	ability_energy.add_theme_stylebox_override("background", _bar_style(Color("24213a")))
	for color in Looks.POWER_COLORS:
		ability_fills.append(_bar_style(color))
	ability_panel.add_child(ability_energy)
	resistance_label = UiTheme.label("RESISTÊNCIA 100%", 11, UiTheme.MUTED)
	resistance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ability_panel.add_child(resistance_label)
	resistance_bar = ProgressBar.new()
	resistance_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	resistance_bar.show_percentage = false
	resistance_bar.custom_minimum_size = Vector2(174, 6)
	resistance_bar.max_value = C.COMBAT_MAX
	resistance_bar.add_theme_stylebox_override("background", combat_bg)
	resistance_bar.add_theme_stylebox_override("fill", combat_fill)
	ability_panel.add_child(resistance_bar)
	ability_status = UiTheme.label("", 12, UiTheme.MUTED)
	ability_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ability_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	ability_panel.add_child(ability_status)
	ability_card.hide()


func update_ability(sim: MatchSim, show_panel: bool) -> void:
	if ability_card == null:
		return
	if not show_panel or sim.humans.is_empty():
		if ability_card.visible:
			ability_card.hide()
			_layout_hud.call_deferred()
		return
	var idx: int = sim.humans[0]["player"]
	if idx < 0:
		if ability_card.visible:
			ability_card.hide()
			_layout_hud.call_deferred()
		return
	var p := sim.players[idx] as SimPlayer
	var status := "PRONTO"
	match sim.power_status(p):
		"active": status = "ATIVO %.1fs" % p.power_t
		"cooldown": status = "RECARGA %.1fs" % p.power_cd
		"state": status = "AGUARDE"
		"guard": status = "SOLTE A DEFESA"
		"energy": status = "CARREGANDO"
		"ball": status = "SEM BOLA"
		"disabled": status = "DESATIVADO"
	var percent := roundi(p.power_energy)
	if idx != _ability_player:
		_ability_player = idx
		player_label.text = "%s  ·  %s" % [str(p.data.number), p.data.name]
	if p.power_kind != _ability_kind or percent != _ability_percent:
		var power_names := ["FORÇA", "VELOCIDADE", "CHUTE DE FOGO"]
		ability_label.text = "%s  %d%%" % [power_names[p.power_kind], percent]
		_ability_percent = percent
	if p.power_kind != _ability_kind:
		_ability_kind = p.power_kind
		ability_label.add_theme_color_override("font_color", Looks.power_color(p.power_kind))
		ability_energy.add_theme_stylebox_override("fill", ability_fills[p.power_kind])
	var display_status := ("DEFESA · " if sim.is_shielding(p) else "") + status
	if ability_status.text != display_status:
		ability_status.text = display_status
	ability_energy.value = p.power_energy
	resistance_bar.value = p.resistance
	var resistance := roundi(p.resistance * 100.0 / C.COMBAT_MAX)
	if resistance != _resistance_percent:
		_resistance_percent = resistance
		resistance_label.text = "RESISTÊNCIA %d%%" % resistance
		resistance_label.add_theme_color_override("font_color", Color("fda4af") if resistance < 35 else UiTheme.MUTED)
	var fill := combat_block if p.blocking else (combat_low if p.resistance < 35.0 else combat_fill)
	if resistance_bar.get_theme_stylebox("fill") != fill:
		resistance_bar.add_theme_stylebox_override("fill", fill)
	if not ability_card.visible:
		ability_card.show()
		_layout_hud.call_deferred()


func _build_pause() -> void:
	# dimmed full-screen layer with the menu card exactly in the middle
	pause_layer = ColorRect.new()
	pause_layer.color = Color(0, 0, 0, 0.45)
	pause_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.visible = false
	root.add_child(pause_layer)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(cc)
	pause_panel = PanelContainer.new()
	cc.add_child(pause_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	pause_panel.add_child(vb)
	var pt := UiTheme.title("Pausa")
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(pt)
	vb.add_child(UiTheme.button("Continuar", func(): resume_requested.emit()))
	replay_btn = UiTheme.button("Reprise", func():
		if training_panel != null:
			training_reset_requested.emit()
		else:
			replay_requested.emit())
	vb.add_child(replay_btn)
	cam_btn = UiTheme.button("Câmera", func(): camera_requested.emit())
	cam_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(cam_btn)
	device_btn = UiTheme.button("Controle", func(): device_requested.emit(), 340)
	device_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	device_btn.hide()
	vb.add_child(device_btn)
	tactic_btn = UiTheme.button("Tática", func(): tactic_requested.emit(), 340)
	tactic_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tactic_btn.hide()
	vb.add_child(tactic_btn)
	vb.add_child(UiTheme.button(quit_text, func(): quit_requested.emit()))
	_build_camera_menu(cc)


func _build_camera_menu(center: CenterContainer) -> void:
	camera_panel = PanelContainer.new()
	camera_panel.hide()
	center.add_child(camera_panel)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	camera_panel.add_child(stack)
	var heading := UiTheme.label("Escolher câmera", 27, UiTheme.TEXT)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(heading)
	camera_current = UiTheme.label("", 17, UiTheme.ACCENT2)
	camera_current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	camera_current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(camera_current)
	camera_scroll = ScrollContainer.new()
	camera_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	camera_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	camera_scroll.follow_focus = true
	stack.add_child(camera_scroll)
	camera_grid = GridContainer.new()
	camera_grid.columns = 2
	camera_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	camera_grid.add_theme_constant_override("h_separation", 8)
	camera_grid.add_theme_constant_override("v_separation", 6)
	camera_scroll.add_child(camera_grid)
	camera_back = UiTheme.button("Voltar à pausa", func(): close_camera_menu(), 0)
	stack.add_child(camera_back)
	root.resized.connect(_layout_camera_menu)


static func camera_menu_extent(area: Rect2) -> Vector2:
	return Vector2(maxf(1.0, minf(760.0, area.size.x - 16.0)),
		maxf(1.0, minf(620.0, area.size.y - 16.0)))


func _layout_camera_menu() -> void:
	if camera_panel == null or root.size.x < 1.0 or root.size.y < 1.0:
		return
	var extent := camera_menu_extent(_safe_area())
	camera_grid.columns = 2 if extent.x >= 660.0 else 1
	camera_panel.custom_minimum_size = extent
	camera_panel.reset_size()


func camera_menu_open() -> bool:
	return camera_panel != null and pause_layer.visible and camera_panel.visible


func show_camera_menu(modes: Array, current: int) -> void:
	if camera_panel == null or not pause_layer.visible or modes.is_empty():
		return
	camera_choices = modes.duplicate()
	for child in camera_grid.get_children():
		camera_grid.remove_child(child)
		child.queue_free()
	camera_current.text = "Atual: " + CameraRig.name_for(current)
	var selected: Button = null
	for id in camera_choices:
		var mode := int(id)
		var entry := VBoxContainer.new()
		entry.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_theme_constant_override("separation", 1)
		camera_grid.add_child(entry)
		var button := UiTheme.button(("• " if mode == current else "") + CameraRig.name_for(mode), _select_camera.bind(mode), 0)
		button.add_theme_font_size_override("font_size", 19)
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		button.tooltip_text = CameraRig.description_for(mode)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		entry.add_child(button)
		var description := UiTheme.label(CameraRig.description_for(mode), 15, UiTheme.MUTED)
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.mouse_filter = Control.MOUSE_FILTER_IGNORE
		entry.add_child(description)
		if mode == current:
			UiTheme.primary(button)
			selected = button
	pause_panel.hide()
	camera_panel.show()
	_layout_camera_menu()
	camera_scroll.scroll_vertical = 0
	if selected == null:
		selected = camera_grid.get_child(0).get_child(0) as Button
	if selected.is_inside_tree():
		selected.grab_focus()


func _select_camera(mode: int) -> void:
	if camera_menu_open() and camera_choices.has(mode):
		camera_selected.emit(mode)


func close_camera_menu() -> bool:
	if not camera_menu_open():
		return false
	camera_panel.hide()
	camera_choices.clear()
	pause_panel.show()
	if cam_btn.is_inside_tree():
		cam_btn.grab_focus()
	return true


func set_device_choice(dev: String, single: bool, can_cycle: bool) -> void:
	if device_btn == null:
		return
	device_btn.visible = single and (can_cycle or dev == "")
	device_btn.text = "Controle: " + (InputRouter.device_label(dev) if dev != "" else "desconectado")
	device_btn.disabled = not can_cycle and dev == ""


func set_career_tactic_choice(enabled: bool, style: int = ClubTactics.BALANCED) -> void:
	if tactic_btn == null:
		return
	tactic_btn.visible = enabled
	tactic_btn.disabled = not enabled
	if enabled:
		tactic_btn.text = "Tática: " + ClubTactics.title(style) + "  ›"
		tactic_btn.tooltip_text = ClubTactics.description(style) + " (pressione para alternar)"


func set_quit_text(t: String) -> void:
	quit_text = t
	var vb := pause_panel.get_child(0)
	(vb.get_child(vb.get_child_count() - 1) as Button).text = t


func show_pause(on: bool, cam_name: String) -> void:
	# All other pause transitions close the submenu, including replays and
	# app backgrounding. It is not a second pause state in the simulation.
	camera_panel.hide()
	camera_choices.clear()
	pause_panel.show()
	pause_layer.visible = on
	cam_btn.text = "Câmera: " + cam_name
	if on:
		update_interruption(false, false)
		(pause_panel.get_child(0).get_child(1) as Button).grab_focus()
	else:
		var focused := root.get_viewport().gui_get_focus_owner()
		if focused != null and pause_layer.is_ancestor_of(focused):
			focused.release_focus()


func flash(text: String, sub: String = "", secs: float = 2.0) -> void:
	banner.text = text
	sub_banner.text = sub
	banner_t = secs
	banner.modulate.a = 1.0
	sub_banner.modulate.a = 1.0


static func clock_key(sim: MatchSim) -> int:
	return -1 if sim.overtime else (-2 if sim.length <= 0.0 else maxi(0, ceili(sim.clock)))


static func clock_text(key: int) -> String:
	match key:
		-1: return "OURO"
		-2: return "TREINO"
	return "%d:%02d" % [key / 60, key % 60]


func update_hud(sim: MatchSim, dt: float) -> void:
	var score := Vector2i(sim.score[0], sim.score[1])
	if score != _score_key:
		_score_key = score
		score_lbl.text = "%d - %d" % [score.x, score.y]
	var key := clock_key(sim)
	if key != _clock_key:
		_clock_key = key
		clock_lbl.text = clock_text(key)
		clock_lbl.add_theme_color_override("font_color", Color("fda4af") if key >= 0 and key <= 15 else UiTheme.ACCENT2)
	if hint.text != "":
		hint_t += dt
		hint.modulate.a = clampf(1.0 - (hint_t - 8.0), 0.0, 1.0)
	if banner_t > 0.0:
		banner_t -= dt
		var a := clampf(banner_t * 2.0, 0.0, 1.0)
		banner.modulate.a = a
		sub_banner.modulate.a = a
		if banner_t <= 0.0:
			banner.text = ""
			sub_banner.text = ""


func show_power(screen_pos: Vector2, v: float) -> void:
	power.visible = v >= 0.0
	if v >= 0.0:
		power.value = v
		power.position = screen_pos + Vector2(-45, 20)
		if not _safe_area().encloses(power.get_rect()):
			power.hide()


func show_fulltime(sim: MatchSim, extra: String = "", highlights: Array = []) -> void:
	if ft_panel != null:
		return
	# Fixed header/footer and independently scrolling statistics keep Continue
	# reachable even with a long goal log or a small landscape screen.
	ft_layer = ColorRect.new()
	ft_layer.color = Color(0, 0, 0, 0.72)
	ft_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(ft_layer)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ft_layer.add_child(center)
	ft_panel = PanelContainer.new()
	center.add_child(ft_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	ft_panel.add_child(vb)
	var t0: TeamData = sim.teams[0]
	var t1: TeamData = sim.teams[1]
	var head := UiTheme.title("%s  %d - %d  %s" % [t0.short, sim.score[0], sim.score[1], t1.short])
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(head)
	ft_scroll = ScrollContainer.new()
	ft_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ft_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	ft_scroll.follow_focus = true
	vb.add_child(ft_scroll)
	var body := VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 7)
	ft_scroll.add_child(body)
	var names := UiTheme.label("%s  x  %s" % [t0.name, t1.name], 18, UiTheme.MUTED)
	names.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	names.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(names)
	var athletes := MatchReport.players(sim)
	var best := MatchReport.best(athletes)
	if not best.is_empty():
		body.add_child(Screen.section("Destaque da partida"))
		var destaque := UiTheme.label("#%d  %s · %s · Nota %.1f" % [int(best["number"]), str(best["name"]), (sim.teams[int(best["team"])] as TeamData).short, float(best["rating"])], 22, UiTheme.ACCENT2)
		destaque.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(destaque)
		var detail := UiTheme.label(MatchReport.athlete_text(best, sim.street_combat), 15, UiTheme.MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(detail)
	if not highlights.is_empty():
		body.add_child(Screen.section("Melhores momentos"))
		for clip in highlights:
			var title := "%s · %s" % [MatchReport.time_text(float(clip["time"])), str(clip["title"])]
			if str(clip["name"]) != "":
				title += " · " + str(clip["name"])
			var id := int(clip["id"])
			var button := UiTheme.button(title, func(): highlight_requested.emit(id), 0)
			button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			button.tooltip_text = title
			button.add_theme_font_size_override("font_size", 16)
			body.add_child(button)
	body.add_child(Screen.section("Estatísticas das equipes"))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 3)
	body.add_child(grid)
	var possession := MatchReport.possession(int(sim.stats[0]["poss"]), int(sim.stats[1]["poss"]))
	var rows := [
		["Chutes executados", sim.stats[0]["released_shots"], sim.stats[1]["released_shots"]],
		["No alvo", sim.stats[0]["released_on_target"], sim.stats[1]["released_on_target"]],
		["Posse de bola", possession[0], possession[1]],
		["Passes certos", "%d/%d" % [sim.stats[0]["completed_passes"], sim.stats[0]["passes"]], "%d/%d" % [sim.stats[1]["completed_passes"], sim.stats[1]["passes"]]],
		["Precisão dos passes", MatchReport.percentage(int(sim.stats[0]["completed_passes"]), int(sim.stats[0]["passes"])), MatchReport.percentage(int(sim.stats[1]["completed_passes"]), int(sim.stats[1]["passes"]))],
		["Desarmes", sim.stats[0]["tackles"], sim.stats[1]["tackles"]],
		["Bloqueios de chute", sim.stats[0]["shot_blocks"], sim.stats[1]["shot_blocks"]],
		["Cruzamentos", sim.stats[0]["crosses"], sim.stats[1]["crosses"]],
		["Finalizações aéreas", sim.stats[0]["aerial_shots"], sim.stats[1]["aerial_shots"]],
		["Faltas", sim.stats[0]["fouls"], sim.stats[1]["fouls"]],
		["Cartões (A/V)", "%d / %d" % [sim.stats[0]["yellow"], sim.stats[0]["red"]], "%d / %d" % [sim.stats[1]["yellow"], sim.stats[1]["red"]]],
	]
	if sim.field_type == C.FIELD_COURT:
		rows.insert(6, ["Defesas", sim.stats[0]["saves"], sim.stats[1]["saves"]])
	if sim.street_combat:
		for entry in [["Fintas", "skills"], ["Poderes", "powers"], ["Golpes acertados", "combat_hits"], ["Guardas efetivas", "guards"]]:
			var key: String = entry[1]
			rows.append([entry[0], sim.stats[0][key], sim.stats[1][key]])
	for r in rows:
		var a := UiTheme.label(str(r[1]), 21)
		a.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		a.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		a.custom_minimum_size.x = 54
		grid.add_child(a)
		var m := UiTheme.label(r[0], 18, UiTheme.MUTED)
		m.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		m.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(m)
		var b := UiTheme.label(str(r[2]), 21)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.x = 54
		grid.add_child(b)
	var tactical := MatchReport.tactics(sim)
	if not tactical.is_empty():
		body.add_child(Screen.section("Análise tática"))
		var summary := UiTheme.label(sim.career_tactics_summary(), 17, UiTheme.ACCENT2)
		summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(summary)
		var note := UiTheme.label("Ações registradas enquanto cada perfil estava ativo; um passe pode começar e terminar em perfis diferentes. Os números não provam superioridade de uma estratégia.", 15, UiTheme.MUTED)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(note)
		for team in tactical["teams"]:
			var title := UiTheme.label((sim.teams[int(team["team"])] as TeamData).name, 18, UiTheme.TEXT)
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(title)
			for row in team["styles"]:
				var detail := UiTheme.label(MatchReport.tactic_line(row), 16, UiTheme.MUTED)
				detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				body.add_child(detail)
	if not sim.goals_log.is_empty():
		body.add_child(Screen.section("Gols"))
	for g in sim.goals_log:
		var sc: int = g["scorer"]
		var nm := "?"
		if sc >= 0:
			nm = (sim.players[sc] as SimPlayer).data.name
		var line := "%s · %s  %s%s" % [MatchReport.time_text(float(g.get("time", 0.0))), (sim.teams[g["team"]] as TeamData).short, nm, " (contra)" if g["own"] else ""]
		if g["assist"] >= 0:
			line += " — assistência " + (sim.players[g["assist"]] as SimPlayer).data.name
		var label := UiTheme.label(line, 17, UiTheme.TEXT)
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(label)
	var leaders := MatchReport.leaders(athletes, sim.field_type)
	if not leaders.is_empty():
		body.add_child(Screen.section("Líderes da partida"))
		for award in leaders:
			var people := PackedStringArray()
			for row in award["players"]:
				people.append("%s (%s)" % [row["name"], (sim.teams[int(row["team"])] as TeamData).short])
			var label := UiTheme.label("%s · %d · %s" % [award["label"], award["value"], ", ".join(people)], 16, UiTheme.TEXT)
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			body.add_child(label)
	body.add_child(Screen.section("Desempenho individual"))
	var explanation := UiTheme.label("Nota de jogo (1–10), calculada pelas ações registradas. Não altera atributos.", 15, UiTheme.MUTED)
	explanation.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(explanation)
	for row in athletes:
		var panel := Screen.panel()
		body.add_child(panel)
		var stack := VBoxContainer.new()
		panel.add_child(stack)
		var title := UiTheme.label("#%d %s · %s · %s · %s · %.1f" % [int(row["number"]), str(row["name"]), (sim.teams[int(row["team"])] as TeamData).short, str(row["role"]), MatchReport.time_text(float(row["seconds"])), float(row["rating"])], 18, UiTheme.TEXT)
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stack.add_child(title)
		var detail := UiTheme.label(MatchReport.athlete_text(row, sim.street_combat), 15, UiTheme.MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stack.add_child(detail)
		var metrics := UiTheme.label(MatchReport.athlete_metrics(row), 15, UiTheme.MUTED)
		metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		stack.add_child(metrics)
	if extra != "":
		var note := UiTheme.label(extra, 18, UiTheme.ACCENT2)
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(note)
	ft_continue = UiTheme.primary(UiTheme.button("Continuar", func(): continue_requested.emit(), 0))
	vb.add_child(ft_continue)
	var fit := func():
		var area := _safe_area()
		center.position = area.position
		center.size = area.size
		center.set_anchors_preset(Control.PRESET_TOP_LEFT, true)
		ft_panel.custom_minimum_size = Vector2(minf(620.0, area.size.x - 12.0), minf(590.0, area.size.y - 12.0))
		ft_panel.reset_size()
	root.resized.connect(fit)
	fit.call()
	fit.call_deferred()
	ft_continue.grab_focus.call_deferred()


func show_highlight_replay(on: bool, title: String = "") -> void:
	if ft_layer == null:
		return
	if on:
		if highlight_overlay != null:
			return
		_highlight_focus = root.get_viewport().gui_get_focus_owner() if root.is_inside_tree() else null
		_highlight_hidden.clear()
		for child in root.get_children():
			if child is Control and child.visible:
				if child != replay_lbl:
					_highlight_hidden.append(child as Control)
				child.hide()
		highlight_overlay = PanelContainer.new()
		root.add_child(highlight_overlay)
		var stack := VBoxContainer.new()
		highlight_overlay.add_child(stack)
		highlight_title = UiTheme.label("REPRISE · " + title, 18, UiTheme.ACCENT2)
		highlight_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		highlight_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		stack.add_child(highlight_title)
		highlight_return = UiTheme.button("Voltar ao relatório", func(): interruption_requested.emit(), 0)
		stack.add_child(highlight_return)
		_layout_highlight()
		highlight_return.grab_focus.call_deferred()
	else:
		if highlight_overlay != null:
			highlight_overlay.hide()
			highlight_overlay.queue_free()
			highlight_overlay = null
		for child in _highlight_hidden:
			if is_instance_valid(child):
				child.show()
		_highlight_hidden.clear()
		if replay_lbl != null:
			replay_lbl.hide()
		if is_instance_valid(_highlight_focus) and _highlight_focus.is_visible_in_tree():
			_highlight_focus.grab_focus.call_deferred()
		elif ft_continue != null:
			ft_continue.grab_focus.call_deferred()
		_highlight_focus = null


func _layout_highlight() -> void:
	if highlight_overlay == null:
		return
	var area := _safe_area()
	highlight_overlay.size = Vector2(minf(420.0, area.size.x), 0.0)
	highlight_overlay.position = Vector2(area.get_center().x - highlight_overlay.size.x * 0.5, area.position.y)
