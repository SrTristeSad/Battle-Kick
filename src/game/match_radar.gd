class_name MatchRadar
extends Control
## Lightweight tactical overview of the actual positions, not AI target positions.
## X is always the length of the street. No extra 3D camera or viewport.

const REFRESH_INTERVAL := 0.05
const PANEL_SIZE := Vector2(224, 84)
var field_type := C.FIELD_STREET
var colors: Array[Color] = []
var goal_types: Array[int] = []
var marks: Array[Dictionary] = []
var ball_at := Vector2.ZERO
var ball_owned := false
var refresh_left := 0.0


func configure(field: int, shirts: Array, markers: Array) -> void:
	field_type = field
	colors.clear()
	for shirt in shirts:
		var color: Color = shirt
		# Very dark kits need a brighter dot on a dark background.
		if color.get_luminance() < 0.18:
			color = color.lerp(Color.WHITE, 0.35)
		colors.append(color)
	goal_types.assign(markers)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = PANEL_SIZE
	size = PANEL_SIZE
	hide()


func set_display_size(extent: Vector2) -> void:
	if size.is_equal_approx(extent):
		return
	custom_minimum_size = extent
	size = extent
	queue_redraw()


func pitch_rect() -> Rect2:
	var dims := Vector2(C.field_half_length(field_type), C.field_half_width(field_type)) * 2.0
	var available := (size - Vector2(26, 20)).max(Vector2.ONE)
	var factor := minf(available.x / dims.x, available.y / dims.y)
	var extent := dims * maxf(factor, 0.01)
	return Rect2((size - extent) * 0.5, extent)


func map_point(at: Vector2) -> Vector2:
	var half := Vector2(C.field_half_length(field_type), C.field_half_width(field_type))
	var uv := (at / half + Vector2.ONE) * 0.5
	uv = uv.clamp(Vector2.ZERO, Vector2.ONE)
	var pitch := pitch_rect()
	return pitch.position + uv * pitch.size


func present(sim: MatchSim, enabled: bool, dt: float) -> void:
	if not enabled:
		hide()
		refresh_left = 0.0
		return
	var force := not visible
	show()
	refresh_left -= dt
	if not force and refresh_left > 0.0:
		return
	refresh_left = REFRESH_INTERVAL
	marks.clear()
	for obj in sim.players:
		var p := obj as SimPlayer
		if not p.active:
			continue
		marks.append({
			"index": p.index,
			"team": p.team,
			"at": p.pos,
			"controlled": p.human >= 0,
			"unavailable": not p.can_act(),
		})
	ball_at = sim.ball_flat()
	ball_owned = sim.ball.owner >= 0
	queue_redraw()


func _draw() -> void:
	if colors.size() < 2:
		return
	var pitch := pitch_rect()
	var center := pitch.get_center()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.035, 0.05, 0.07, 0.84))
	draw_rect(pitch, Color("373e44"))
	draw_rect(pitch, Color("b3b8b9"), false, 1.0)
	draw_line(Vector2(center.x, pitch.position.y), Vector2(center.x, pitch.end.y), Color(0.85, 0.87, 0.9, 0.24), 1.0)
	if field_type == C.FIELD_STREET:
		for side in 2:
			var x := -C.STREET_HX if side == 0 else C.STREET_HX
			for j in 2:
				var z := -C.IMPROVISED_GOAL_HW if j == 0 else C.IMPROVISED_GOAL_HW
				var point := map_point(Vector2(x, z))
				var index := side * 2 + j
				var kind: int = goal_types[index] if index < goal_types.size() else C.MARKER_STONE
				var color := Color("d8ab68") if kind == C.MARKER_SANDAL else Color("bac3cc")
				draw_circle(point, 2.3, color)
	else:
		for side: float in [-1.0, 1.0]:
			var a := map_point(Vector2(side * C.HX, -C.GOAL_HW))
			var b := map_point(Vector2(side * C.HX, C.GOAL_HW))
			draw_line(a, b, Color.WHITE, 2.4)
		draw_arc(center, 9.0, 0.0, TAU, 32, Color(1, 1, 1, 0.3), 1.0, true)
	for mark in marks:
		var p := map_point(mark["at"])
		var team: int = mark["team"]
		var color := colors[team]
		if bool(mark["unavailable"]):
			color = color.darkened(0.45)
		if bool(mark["controlled"]):
			draw_arc(p, 6.5, 0.0, TAU, 20, Color.WHITE, 1.6, true)
		if team == 0:
			draw_circle(p, 4.7, Color("111827"))
			draw_circle(p, 3.7, color)
		else:
			var diamond := PackedVector2Array([p + Vector2(0, -5), p + Vector2(5, 0), p + Vector2(0, 5), p + Vector2(-5, 0)])
			draw_colored_polygon(diamond, Color("111827"))
			var inner := PackedVector2Array([p + Vector2(0, -3.6), p + Vector2(3.6, 0), p + Vector2(0, 3.6), p + Vector2(-3.6, 0)])
			draw_colored_polygon(inner, color)
	var bp := map_point(ball_at)
	draw_circle(bp, 3.5 if not ball_owned else 3.0, Color("111827"))
	draw_circle(bp, 2.6 if not ball_owned else 2.0, Color.WHITE)
