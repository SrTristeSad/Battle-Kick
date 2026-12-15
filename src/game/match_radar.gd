class_name MatchRadar
extends Control
## Lightweight tactical overview of the actual positions, not AI target positions.
## X is always the length of the field. No extra 3D camera or viewport.
## Personal view heading is an overlay, never a rotation of the map.

const REFRESH_INTERVAL := 0.05
const PANEL_SIZE := Vector2(224, 84)
var field_type := C.FIELD_STREET
var colors: Array[Color] = []
var goal_types: Array[int] = []
var marks: Array[Dictionary] = []
var ball_at := Vector2.ZERO
var ball_owned := false
var ball_owner := -1
var camera_subject := -1
var camera_heading := Vector2.ZERO
var refresh_left := 0.0
const CAMERA_TINT := Color("a5e9f3")
const POSSESSION_TINT := Color("f6d57c")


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


# The map itself remains fixed. The triangle's direction is world-space
# camera forward (the same vector used by the movement input conversion).
static func heading_triangle(panel: Rect2, origin: Vector2, direction: Vector2) -> PackedVector2Array:
	if not direction.is_finite() or direction.length_squared() < 0.001 or panel.size.x < 18.0 or panel.size.y < 18.0:
		return PackedVector2Array()
	var forward := direction.normalized()
	var tip := (origin + forward * 14.0).clamp(panel.position + Vector2(8, 8), panel.end - Vector2(8, 8))
	var back := tip - forward * 6.0
	var side := forward.orthogonal() * 4.0
	return PackedVector2Array([tip, back + side, back - side])


static func active_index(sim: MatchSim, index: int, controlled: bool = false) -> int:
	if index < 0 or index >= sim.players.size():
		return -1
	var player := sim.players[index] as SimPlayer
	if not player.active or (controlled and player.human < 0):
		return -1
	return index


func present(sim: MatchSim, enabled: bool, dt: float, subject: int = -1, heading: Vector2 = Vector2.ZERO) -> void:
	if not enabled:
		hide()
		refresh_left = 0.0
		camera_subject = -1
		camera_heading = Vector2.ZERO
		ball_owner = -1
		ball_owned = false
		return
	var next_subject := active_index(sim, subject, true)
	var next_heading := heading.normalized() if next_subject >= 0 and heading.is_finite() else Vector2.ZERO
	if next_heading.is_zero_approx():
		next_subject = -1
	var next_owner := active_index(sim, sim.ball.owner)
	# A switch or a change of possession updates immediately. Camera yaw
	# alone only redraws the overlay, retaining the 20 Hz position sampler.
	var force := not visible or next_subject != camera_subject or next_owner != ball_owner
	var turned := not camera_heading.is_equal_approx(next_heading)
	camera_subject = next_subject
	camera_heading = next_heading
	ball_owner = next_owner
	ball_owned = ball_owner >= 0
	show()
	refresh_left -= maxf(dt, 0.0)
	if not force and refresh_left > 0.0:
		if turned:
			queue_redraw()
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
	# Draw the view cue before the athlete dots to keep all player markers legible.
	if camera_subject >= 0:
		for mark in marks:
			if int(mark["index"]) != camera_subject:
				continue
			var triangle := heading_triangle(Rect2(Vector2.ZERO, size), map_point(mark["at"]), camera_heading)
			if triangle.size() == 3:
				draw_colored_polygon(triangle, CAMERA_TINT)
				draw_polyline(PackedVector2Array([triangle[0], triangle[1], triangle[2], triangle[0]]), Color("111827"), 1.3, true)
			break
	for mark in marks:
		var p := map_point(mark["at"])
		var team: int = mark["team"]
		var color := colors[team]
		if bool(mark["unavailable"]):
			color = color.darkened(0.45)
		if int(mark["index"]) == ball_owner:
			draw_arc(p, 8.1, 0.0, TAU, 20, POSSESSION_TINT, 1.7, true)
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
