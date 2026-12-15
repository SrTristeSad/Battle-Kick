class_name TouchControls
extends Control
## On-screen controls for touch screens: a floating stick (or phone tilt) on the left half,
## four action buttons in a thumb arc on the right, switch and pause buttons.
## Writes into VirtualPads under `device` ("touch" in a match, "remote" in controller mode).
## Multi-touch: every finger is tracked by its index.

signal pause_pressed

const ACTIONS := [
	# id, label, anchor offset from the bottom-right corner (in button radii), colour
	["shoot", "CHUTE", Vector2(-1.35, -1.25), Color("dc2626")],
	["pass", "PASSE", Vector2(-3.55, -0.95), Color("16a34a")],
	["lob", "ALTO", Vector2(-1.15, -3.45), Color("ca8a04")],
	["aerial", "VOLEIO", Vector2(-3.35, -3.2), Color("2563eb")],
]

var device := "touch"
var street_combat := false
var opacity := 0.55
var scale_k := 1.0
var tilt := false
var fixed_stick := false
var radius := 62.0                 # action button radius (px, before scale)
var stick_r := 90.0
var stick_finger := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var fingers := {}                  # finger index -> action id
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(queue_redraw)
	visibility_changed.connect(_visibility_changed)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	opacity = float(Game.settings.get("touch_opacity", 0.55))
	scale_k = float(Game.settings.get("touch_size", 1.0))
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
	stick_origin = Vector2.ZERO
	stick_pos = Vector2.ZERO
	VirtualPads.release_all(device)
	queue_redraw()


static func fitted_radius(area: Rect2, multiplier: float, combat: bool) -> float:
	# All action buttons remain inside the right thumb zone even with large
	# touch size settings and narrower 4:3 displays.
	var base := 62.0 * clampf(multiplier, 0.65, 1.8) * clampf(minf(area.size.x, area.size.y) / 720.0, 0.75, 1.6)
	return maxf(12.0, minf(base, minf(area.size.x * 0.45 / (6.4 if combat else 5.4), area.size.y * 0.48 / (6.4 if combat else 4.6))))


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
	return fitted_radius(_safe_area(), scale_k, street_combat)


func _button_center(i: int) -> Vector2:
	var r := _r()
	var off: Vector2 = ACTIONS[i][2]
	return _safe_area().end + off * r + Vector2(0, -r * 0.15)


func _small_buttons() -> Array:
	var r := _r()
	var area := _safe_area()
	var corner := area.end
	var buttons := [
		["switch", "TROCAR", corner + Vector2(-5.6, -1.0) * r],
		["pause", "II", Vector2(area.get_center().x, area.position.y + r * 0.75)]
	]
	if street_combat:
		buttons.append(["attack", "GOLPE", corner + Vector2(-5.6, -2.8) * r])
		buttons.append(["block", "DEFESA", corner + Vector2(-5.6, -4.4) * r])
		buttons.append(["power", "PODER", corner + Vector2(-3.35, -5.55) * r])
		buttons.append(["skill", "FINTA", corner + Vector2(-1.15, -5.55) * r])
	return buttons


func button_regions() -> Array[Dictionary]:
	var regions: Array[Dictionary] = []
	var r := _r()
	for i in ACTIONS.size():
		regions.append({"id": ACTIONS[i][0], "at": _button_center(i), "radius": r})
	for sb: Array in _small_buttons():
		regions.append({"id": sb[0], "at": sb[2], "radius": r * 0.62})
	return regions


func _hit(pos: Vector2) -> String:
	var best := ""
	var nearest := INF
	# Pick the nearest centre rather than letting the larger shoot hit area
	# mask a nearby combat button. Drawing and hit testing share positions.
	for region in button_regions():
		var at: Vector2 = region["at"]
		var distance := at.distance_to(pos)
		var rad := float(region["radius"])
		if distance <= rad * 1.12 and distance < nearest:
			best = str(region["id"])
			nearest = distance
	return best


func _stick_radius() -> float:
	return minf(stick_r * clampf(scale_k, 0.65, 1.8), _safe_area().size.y * 0.18)


func _stick_home() -> Vector2:
	var area := _safe_area()
	var sr := _stick_radius()
	return Vector2(area.position.x + sr * 1.45, area.end.y - sr * 1.45)


func stick_can_start(at: Vector2) -> bool:
	var area := _safe_area()
	if not area.has_point(at) or at.x >= area.get_center().x or at.y < area.position.y + area.size.y * 0.26:
		return false
	return not fixed_stick or at.distance_to(_stick_home()) <= _stick_radius() * 1.4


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
		else:
			if fingers.has(t.index):
				var a2: String = fingers[t.index]
				fingers.erase(t.index)
				if a2 != "pause" and not fingers.values().has(a2):
					VirtualPads.set_button(device, a2, false)
				get_viewport().set_input_as_handled()
			if t.index == stick_finger:
				stick_finger = -1
				VirtualPads.set_move(device, Vector2.ZERO)
				get_viewport().set_input_as_handled()
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == stick_finger:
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


func _process(_dt: float) -> void:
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
		draw_circle(stick_origin, sr, Color(1, 1, 1, a * 0.18))
		draw_arc(stick_origin, sr, 0, TAU, 48, Color(1, 1, 1, a * 0.5), 3.0, true)
		draw_circle(stick_pos, sr * 0.45, Color(1, 1, 1, a * 0.7))
	else:
		var hint := _stick_home()
		var sr := _stick_radius()
		draw_circle(hint, sr, Color(0.04, 0.07, 0.11, a * 0.42))
		draw_arc(hint, sr, 0, TAU, 48, Color(0.87, 0.94, 1.0, a * 0.7), 2.5, true)
		draw_arc(hint, sr * 0.66, 0, TAU, 32, Color(1, 1, 1, a * 0.18), 1.5, true)
		draw_circle(hint, sr * 0.39, Color(0.85, 0.91, 0.96, a * 0.58))
		_text(hint + Vector2(0, sr * 1.17), "MOVER", r * 0.28, Color(1, 1, 1, a))
	var held := VirtualPads.get_pad(device)
	for i in ACTIONS.size():
		var id: String = ACTIONS[i][0]
		var col: Color = ACTIONS[i][3]
		var c2 := _button_center(i)
		var on: bool = held.get(id, false)
		draw_circle(c2, r * (0.95 if on else 1.0), Color(col, a * (0.95 if on else 0.6)))
		draw_arc(c2, r, 0, TAU, 48, Color(1, 1, 1, a * 0.8), 2.5, true)
		_text(c2, ACTIONS[i][1], r * 0.3, Color(1, 1, 1, minf(1.0, a + 0.3)))
	for sb: Array in _small_buttons():
		var on2: bool = held.get(sb[0], false)
		draw_circle(sb[2], r * 0.62, Color(0.1, 0.12, 0.16, a * (0.95 if on2 else 0.65)))
		draw_arc(sb[2], r * 0.62, 0, TAU, 40, Color(1, 1, 1, a * 0.7), 2.0, true)
		_text(sb[2], sb[1], r * 0.24, Color(1, 1, 1, minf(1.0, a + 0.3)))


func _text(c: Vector2, s: String, px: float, col: Color) -> void:
	var fs := int(px)
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
	draw_string(_font, c + Vector2(-w * 0.5, fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
