class_name TouchControls
extends Control
## On-screen controls for touch screens: a floating stick (or phone tilt) on the left half,
## four action buttons in a thumb arc on the right, switch and pause buttons.
## Writes into VirtualPads under `device` ("touch" in a match, "remote" in controller mode).
## Multi-touch: every finger is tracked by its index.

signal pause_pressed
signal camera_drag(amount: float)
signal camera_recenter

const ACTIONS := MatchLayout.ACTIONS

var device := "touch"
var street_combat := false
var opacity := 0.55
var scale_k := 1.0
var tilt := false
var fixed_stick := false
var touch_preset := MatchLayout.COMPACT
var button_offsets := {}
var button_styles := {}
const CONFIRM_SECONDS := 0.22
var confirmed := {}
var charge_percent := -1
var energy_percent := -1
var power_ready := false
var radius := 62.0                 # action button radius (px, before scale)
var stick_r := 90.0
var stick_finger := -1
var camera_look := false
var look_finger := -1
var look_press_ms := -1
var look_travel := 0.0
var last_look_tap_ms := -1
var last_look_tap_at := Vector2.ZERO
const LOOK_TAP_MAX_MS := 240
const LOOK_TAP_MAX_TRAVEL := 14.0
const LOOK_DOUBLE_GAP_MS := 320
const LOOK_DOUBLE_RADIUS := 42.0
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var fingers := {}                  # finger index -> action id
var _font: Font
var _regions: Array[Dictionary] = []
var _regions_area := Rect2()
var _regions_scale := -1.0
var _regions_combat := false
var _regions_preset := ""
var _regions_offsets := {}
var _regions_styles := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(reset_input)
	visibility_changed.connect(_visibility_changed)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	opacity = float(Game.settings.get("touch_opacity", 0.55))
	scale_k = clampf(float(Game.settings.get("touch_size", 1.0)), 0.65, 1.8)
	touch_preset = MatchLayout.preset(str(Game.settings.get("touch_layout", "compact")))
	button_offsets = MatchLayout.offsets_for(Game.settings, touch_preset)
	button_styles = MatchLayout.styles_for(Game.settings, touch_preset)
	tilt = Game.settings.get("steering", "stick") == "tilt"
	fixed_stick = Game.settings.get("steering", "stick") == "fixed"
	_font = ThemeDB.fallback_font
	VirtualPads.release_all(device)


func _exit_tree() -> void:
	reset_input()


func _visibility_changed() -> void:
	if not is_visible_in_tree():
		reset_input()


func reset_input() -> void:
	fingers.clear()
	stick_finger = -1
	look_finger = -1
	_reset_look_taps()
	stick_origin = Vector2.ZERO
	stick_pos = Vector2.ZERO
	charge_percent = -1
	energy_percent = -1
	power_ready = false
	confirmed.clear()
	VirtualPads.release_all(device)
	queue_redraw()


static func fitted_radius(area: Rect2, multiplier: float, combat: bool) -> float:
	return MatchLayout.action_radius(area, multiplier, combat)


func _safe_area() -> Rect2:
	var insets := Vector4.ZERO
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		var safe := DisplayServer.get_display_safe_area()
		var scr := DisplayServer.screen_get_size()
		if safe.size.x > 0 and safe.size.y > 0 and scr.x > 0 and scr.y > 0:
			var ratio := size / Vector2(scr)
			insets = Vector4(safe.position.x * ratio.x, safe.position.y * ratio.y,
				maxf(0, scr.x - safe.end.x) * ratio.x, maxf(0, scr.y - safe.end.y) * ratio.y)
	return MatchHud.safe_rect(size, insets)


func _r() -> float:
	return MatchLayout.action_radius(_safe_area(), scale_k, street_combat, touch_preset)


func _button_center(i: int) -> Vector2:
	var regions := button_regions()
	return regions[i]["at"] if i >= 0 and i < ACTIONS.size() else Vector2.ZERO


func button_regions() -> Array[Dictionary]:
	var area := _safe_area()
	if _regions.is_empty() or area != _regions_area or scale_k != _regions_scale or street_combat != _regions_combat or touch_preset != _regions_preset or button_offsets != _regions_offsets or button_styles != _regions_styles:
		_regions_area = area
		_regions_scale = scale_k
		_regions_combat = street_combat
		_regions_preset = touch_preset
		_regions_offsets = button_offsets.duplicate(true)
		_regions_styles = button_styles.duplicate(true)
		_regions = MatchLayout.buttons(area, scale_k, street_combat, touch_preset, button_offsets, button_styles)
	return _regions


func set_feedback(charge: float, energy: float, ready: bool) -> void:
	var shot := -1 if charge < 0.0 else roundi(clampf(charge, 0.0, 1.0) * 100.0)
	var power := -1 if energy < 0.0 else roundi(clampf(energy, 0.0, 1.0) * 100.0)
	if shot == charge_percent and power == energy_percent and ready == power_ready:
		return
	charge_percent = shot
	energy_percent = power
	power_ready = ready
	queue_redraw()


func _hit(pos: Vector2) -> String:
	var regions := button_regions()
	return MatchLayout.hit_action(_regions_area, regions, pos)


func _stick_radius() -> float:
	return MatchLayout.stick_radius(_safe_area(), scale_k)


func _stick_home() -> Vector2:
	return MatchLayout.stick_home(_safe_area(), scale_k)


func stick_can_start(at: Vector2) -> bool:
	var area := _safe_area()
	if not area.has_point(at) or at.x >= area.get_center().x or at.y < area.position.y + area.size.y * 0.26:
		return false
	return not fixed_stick or at.distance_to(_stick_home()) <= _stick_radius() * 1.4


func _reset_look_taps() -> void:
	look_press_ms = -1
	look_travel = 0.0
	last_look_tap_ms = -1
	last_look_tap_at = Vector2.ZERO


static func valid_look_tap(start_ms: int, end_ms: int, travel: float) -> bool:
	return start_ms >= 0 and end_ms >= start_ms and end_ms - start_ms <= LOOK_TAP_MAX_MS and travel >= 0.0 and travel <= LOOK_TAP_MAX_TRAVEL


static func paired_look_tap(previous_ms: int, previous_at: Vector2, now_ms: int, now_at: Vector2) -> bool:
	return previous_ms >= 0 and now_ms >= previous_ms and now_ms - previous_ms <= LOOK_DOUBLE_GAP_MS and previous_at.distance_squared_to(now_at) <= LOOK_DOUBLE_RADIUS * LOOK_DOUBLE_RADIUS


func _finish_look_tap(at: Vector2, now_ms: int, canceled: bool = false) -> void:
	if canceled or not valid_look_tap(look_press_ms, now_ms, look_travel) or not look_region(_safe_area(), at):
		_reset_look_taps()
		return
	if paired_look_tap(last_look_tap_ms, last_look_tap_at, now_ms, at):
		_reset_look_taps()
		camera_recenter.emit()
	else:
		last_look_tap_ms = now_ms
		last_look_tap_at = at
		look_press_ms = -1
		look_travel = 0.0


func set_camera_look(enabled: bool) -> void:
	if camera_look != enabled:
		look_finger = -1
		_reset_look_taps()
		camera_look = enabled


static func look_region(area: Rect2, at: Vector2) -> bool:
	# Blank upper-right area, separate from stick and reserved action hits.
	return area.has_point(at) and at.x >= area.get_center().x and at.y < area.position.y + area.size.y * 0.58


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			var a := _hit(t.position)
			if Game.dbg("log_events"):
				var cs := []
				for i in ACTIONS.size():
					cs.append([ACTIONS[i][0], _button_center(i).round()])
				print("OPBX touch %s -> '%s' size %s r %.0f buttons %s" % [t.position.round(), a, size, _r(), cs])
			if a != "":
				fingers[t.index] = a
				if a == "pause":
					pause_pressed.emit()
				else:
					VirtualPads.set_button(device, a, true)
				Input.vibrate_handheld(18)
				get_viewport().set_input_as_handled()
			elif stick_can_start(t.position) and stick_finger < 0 and not tilt:
				stick_finger = t.index
				stick_origin = _stick_home() if fixed_stick else t.position
				stick_pos = stick_origin + (t.position - stick_origin).limit_length(_stick_radius())
				VirtualPads.set_move(device, InputRouter.controller_stick((stick_pos - stick_origin) / _stick_radius(), 0.12))
				get_viewport().set_input_as_handled()
			elif camera_look and look_finger < 0 and look_region(_safe_area(), t.position):
				look_finger = t.index
				look_press_ms = Time.get_ticks_msec()
				look_travel = 0.0
				get_viewport().set_input_as_handled()
		else:
			if fingers.has(t.index):
				var a2: String = fingers[t.index]
				fingers.erase(t.index)
				if a2 != "pause" and not fingers.values().has(a2):
					VirtualPads.set_button(device, a2, false)
				get_viewport().set_input_as_handled()
			if t.index == look_finger:
				_finish_look_tap(t.position, Time.get_ticks_msec(), t.canceled)
				look_finger = -1
				get_viewport().set_input_as_handled()
			if t.index == stick_finger:
				stick_finger = -1
				VirtualPads.set_move(device, Vector2.ZERO)
				get_viewport().set_input_as_handled()
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if camera_look and d.index == look_finger:
			look_travel += d.relative.length()
			if look_travel > LOOK_TAP_MAX_TRAVEL:
				last_look_tap_ms = -1
			camera_drag.emit(d.relative.x / maxf(_safe_area().size.x, 1.0) * TAU * 1.5)
			get_viewport().set_input_as_handled()
		elif d.index == stick_finger:
			stick_pos = d.position
			var v := stick_pos - stick_origin
			var sr := _stick_radius()
			if v.length() > sr:
				if fixed_stick:
					v = v.limit_length(sr)
					stick_pos = stick_origin + v
				else:
					# Floating base follows the finger; fixed base never moves.
					stick_origin = stick_pos - v.normalized() * sr
					v = stick_pos - stick_origin
			var m := v / sr
			VirtualPads.set_move(device, InputRouter.controller_stick(m, 0.12))
			queue_redraw()
			get_viewport().set_input_as_handled()


# Attribute actual simulation events in chronological order. A manual or
# automatic switch changes which athlete owns subsequent events in this tick.
static func confirmed_actions(events: Array, human_id: int, actor: int) -> Array[String]:
	var result: Array[String] = []
	if human_id < 0:
		return result
	for event in events:
		var kind := str(event.get("type", ""))
		var action := ""
		if kind == "switch" and int(event.get("human", -1)) == human_id:
			actor = int(event.get("to", -1))
			if str(event.get("reason", "")).begins_with("manual"):
				action = "switch"
		elif actor >= 0:
			if kind == "combat_hit" and int(event.get("victim", -1)) == actor and bool(event.get("blocked", false)):
				action = "block"
			elif int(event.get("by", -1)) == actor:
				match kind:
					"kick":
						match str(event.get("kind", "")):
							"shot": action = "shoot"
							"pass": action = "pass"
							"lob": action = "lob"
							"flick", "aerial": action = "aerial"
					"aerial": action = "aerial"
					"skill": action = "skill"
					"power_activate": action = "power"
					"combat_attack": action = "attack"
		if action != "" and not result.has(action):
			result.append(action)
	return result


func confirm_actions(actions: Array[String]) -> void:
	for action in actions:
		if MatchLayout.CUSTOM_ACTIONS.has(action):
			confirmed[action] = CONFIRM_SECONDS
	if not actions.is_empty():
		queue_redraw()


func advance_feedback(dt: float) -> bool:
	if confirmed.is_empty():
		return false
	for action in confirmed.keys():
		var remaining := float(confirmed[action]) - maxf(0.0, dt)
		if remaining <= 0.0:
			confirmed.erase(action)
		else:
			confirmed[action] = remaining
	return true


func _process(dt: float) -> void:
	if advance_feedback(dt):
		queue_redraw()
	if tilt and is_visible_in_tree():
		VirtualPads.set_move(device, VirtualPads.tilt_vector())
		queue_redraw()


func _draw() -> void:
	var r := _r()
	var a := clampf(opacity, 0.28, 0.85)
	# stick
	if tilt:
		var c := _stick_home()
		draw_arc(c, r * 1.2, 0, TAU, 48, Color(1, 1, 1, a * 0.35), 3.0, true)
		var mv: Vector2 = VirtualPads.get_pad(device)["move"]
		draw_circle(c + mv * r * 1.2, r * 0.35, Color(1, 1, 1, a * 0.6))
		_text(c + Vector2(0, r * 1.75), "INCLINAR", r * 0.3, Color(1, 1, 1, a))
	elif stick_finger >= 0:
		var sr := _stick_radius()
		var origin := MatchLayout.floating_visual_origin(_safe_area(), scale_k, stick_origin)
		var knob := origin + (stick_pos - stick_origin).limit_length(sr * 0.55)
		draw_circle(origin, sr, Color(1, 1, 1, a * 0.18))
		draw_arc(origin, sr, 0, TAU, 48, Color(1, 1, 1, a * 0.5), 3.0, true)
		draw_circle(knob, sr * 0.45, Color(1, 1, 1, a * 0.7))
	else:
		var hint := _stick_home()
		var sr := _stick_radius()
		draw_circle(hint, sr, Color(0.04, 0.07, 0.11, a * 0.42))
		draw_arc(hint, sr, 0, TAU, 48, Color(0.87, 0.94, 1.0, a * 0.7), 2.5, true)
		draw_arc(hint, sr * 0.66, 0, TAU, 32, Color(1, 1, 1, a * 0.18), 1.5, true)
		draw_circle(hint, sr * 0.39, Color(0.85, 0.91, 0.96, a * 0.58))
		_text(hint + Vector2(0, sr * 1.17), "MOVER", r * 0.28, Color(1, 1, 1, a))
	var held := VirtualPads.get_pad(device)
	for region in button_regions():
		var id: String = region["id"]
		var center: Vector2 = region["at"]
		var rad: float = region["radius"]
		var col: Color = region["color"]
		var alpha := MatchLayout.button_opacity(region, opacity)
		var on: bool = held.get(id, false)
		var primary := id in ["shoot", "pass"]
		var ready := id == "power" and power_ready
		var fill := Color(0.05, 0.08, 0.12, alpha * (0.96 if on else 0.76))
		if on or primary:
			fill = Color(col.darkened(0.52 if on else 0.76), alpha * (1.0 if on else 0.86))
		draw_circle(center, rad, fill)
		draw_arc(center, maxf(1.0, rad - 1.5), 0, TAU, 44, Color(col, minf(1.0, alpha + (0.42 if ready or primary else 0.24))), 3.0 if ready or primary else 2.0, true)
		if on:
			draw_circle(center, rad * 0.83, Color(col, alpha * 0.30))
		var meter := charge_percent if id == "shoot" else (energy_percent if id == "power" else -1)
		if meter >= 0:
			var ring_width := clampf(rad * 0.09, 1.5, 4.0)
			draw_arc(center, rad * 0.78, -PI * 0.5, -PI * 0.5 + TAU * float(meter) / 100.0, 40, Color(col if id == "power" else Color("ffdf86"), 0.98), ring_width, true)
		var confirmation := clampf(float(confirmed.get(id, 0.0)) / CONFIRM_SECONDS, 0.0, 1.0)
		if confirmation > 0.0:
			draw_arc(center, rad * 0.91, 0, TAU, 44, Color(1, 1, 1, confirmation * 0.9), clampf(rad * 0.1, 1.5, 4.0), true)
		_text(center, str(region["label"]), rad * (0.33 if primary else 0.31), Color(1, 1, 1, minf(1.0, alpha + 0.40)), rad * 1.74)


func _text(c: Vector2, s: String, px: float, col: Color, limit: float = INF) -> void:
	var fs := maxi(9, roundi(px))
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	while w > limit and fs > 8:
		fs -= 1
		w = _font.get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	var pos := c + Vector2(-w * 0.5, float(fs) * 0.35)
	draw_string(_font, pos + Vector2(0, 1), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, col.a))
	draw_string(_font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
