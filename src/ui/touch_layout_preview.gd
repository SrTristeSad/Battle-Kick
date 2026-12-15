class_name TouchLayoutPreview
extends Control
## Read-only simulation of the real layout. Drag proposals are validated by
## the editor, not forwarded to VirtualPads.
signal selection_changed(id: String)
signal position_proposed(id: String, at: Vector2)

var mode := MatchLayout.COMPACT
var multiplier := 1.0
var offsets := {}
var styles := {}
var global_opacity := 0.55
var selected := "shoot"
var _dragging := false
var _grab_offset := Vector2.ZERO
var _ghost := Vector2.ZERO


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func reference_area() -> Rect2:
	var dims := get_viewport_rect().size
	var insets := Vector4.ZERO
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		var safe := DisplayServer.get_display_safe_area()
		var pixels := DisplayServer.screen_get_size()
		if safe.size.x > 0 and safe.size.y > 0 and pixels.x > 0 and pixels.y > 0:
			var ratio := dims / Vector2(pixels)
			insets = Vector4(safe.position.x * ratio.x, safe.position.y * ratio.y,
				maxf(0, pixels.x - safe.end.x) * ratio.x, maxf(0, pixels.y - safe.end.y) * ratio.y)
	return MatchHud.safe_rect(dims, insets)


func regions() -> Array[Dictionary]:
	return MatchLayout.buttons(reference_area(), multiplier, true, mode, offsets, styles)


func profile_fits() -> bool:
	return MatchLayout.custom_fits(reference_area(), multiplier, true, mode, offsets, styles)


func _scale() -> float:
	var dims := reference_area().size
	return maxf(0.001, minf((size.x - 12.0) / dims.x, (size.y - 12.0) / dims.y))


func _origin() -> Vector2:
	return (size - reference_area().size * _scale()) * 0.5


func _screen(at: Vector2) -> Vector2:
	return _origin() + (at - reference_area().position) * _scale()


func _world(at: Vector2) -> Vector2:
	return reference_area().position + (at - _origin()) / _scale()


func _gui_input(event: InputEvent) -> void:
	# Godot emulates mouse events from the primary touch. Using only those
	# events prevents duplicate drag/release handling on Android.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		var point := _world(event.position)
		if event.pressed:
			var hit := MatchLayout.hit_action(reference_area(), regions(), point)
			if not MatchLayout.CUSTOM_ACTIONS.has(hit):
				return
			selected = hit
			for region in regions():
				if region["id"] == hit:
					var center: Vector2 = region["at"]
					_grab_offset = center - point
					_ghost = center
					break
			_dragging = true
			selection_changed.emit(selected)
		elif _dragging:
			_dragging = false
			position_proposed.emit(selected, point + _grab_offset)
		else:
			return
		queue_redraw()
		accept_event()
	elif event is InputEventMouseMotion and _dragging:
		if not (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
			_dragging = false
		else:
			_ghost = _world(event.position) + _grab_offset
		queue_redraw()
		accept_event()


func _draw() -> void:
	var area := reference_area()
	var factor := _scale()
	var bounds := Rect2(_origin(), area.size * factor)
	draw_rect(bounds, Color("243d38"))
	draw_rect(bounds, Color("71847c"), false, 1.0)
	var center := bounds.get_center()
	draw_line(Vector2(center.x, bounds.position.y), Vector2(center.x, bounds.end.y), Color("71847c"), 1.0)
	draw_arc(center, bounds.size.y * 0.15, 0, TAU, 48, Color("71847c"), 1.0, true)
	var zone := Rect2(Vector2(center.x, bounds.position.y + bounds.size.y * 0.38), Vector2(bounds.size.x * 0.5, bounds.size.y * 0.62))
	draw_rect(zone, Color(0.45, 0.76, 0.70, 0.08))
	draw_rect(zone, Color(0.45, 0.76, 0.70, 0.45), false, 1.0)
	var stick := _screen(MatchLayout.stick_home(area, multiplier))
	var sr := MatchLayout.stick_radius(area, multiplier) * factor
	draw_circle(stick, sr, Color(0.05, 0.08, 0.12, 0.65))
	draw_arc(stick, sr, 0, TAU, 36, Color("a4b9bf"), 1.5, true)
	draw_circle(stick, sr * 0.4, Color("b8c9cc"))
	for region in regions():
		var at: Vector2 = region["at"]
		var pos := _screen(at)
		var rad := float(region["radius"]) * factor
		var color: Color = region["color"]
		var alpha := MatchLayout.button_opacity(region, global_opacity)
		draw_circle(pos, rad, Color(Color("18232e"), alpha * 0.86))
		draw_arc(pos, rad, 0, TAU, 40, Color(color, minf(1.0, alpha + 0.24)), 2.5 if selected == region["id"] else 1.3, true)
		if selected == region["id"]:
			draw_arc(pos, rad + 3.0, 0, TAU, 40, Color.WHITE, 1.5, true)
		var label: String = region["label"]
		var font := ThemeDB.fallback_font
		var fs := maxi(7, roundi(rad * 0.47))
		while fs > 7 and font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > rad * 1.85:
			fs -= 1
		var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, pos + Vector2(-width * 0.5, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, minf(1.0, alpha + 0.40)))
		if _dragging and selected == region["id"]:
			var ghost := _screen(_ghost)
			draw_circle(ghost, rad, Color(color, 0.25))
			draw_arc(ghost, rad, 0, TAU, 40, Color.WHITE, 1.0, true)
