class_name PlayGuide
extends Control
## Minimal screen-space indicators. Uses actual simulated pass intent and
## actual rendered positions; no extra cameras, prediction or physics.
const GOLD := Color("f6d57c")
const CONFIRMED := Color("a5e9f3")
const OUTLINE := Color(0.035, 0.055, 0.075, 0.92)
var receiver_index := -1
var receiver_at := Vector2.ZERO
var source_at := Vector2.ZERO
var has_source := false
var confirmed := false
var ball_at := Vector2.ZERO
var ball_radius := 8.0
var show_ball := false
var ball_arrow := false
var arrow_dir := Vector2.ZERO
var safe := Rect2()
var _had_drawables := false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


static func behind_indicator(area: Rect2, local: Vector3) -> Dictionary:
	var direction := Vector2(local.x, maxf(0.5, local.z)).normalized()
	return edge_indicator(area, area.get_center() + direction * maxf(area.size.length(), 1.0))


static func edge_indicator(area: Rect2, point: Vector2, padding: float = 18.0) -> Dictionary:
	var inside := area.grow(-padding)
	if inside.size.x <= 0.0 or inside.size.y <= 0.0:
		return {}
	if inside.has_point(point):
		return {}
	var delta := point - inside.get_center()
	if delta.length_squared() < 0.001:
		return {}
	var half := inside.size * 0.5
	var factor := minf(half.x / maxf(absf(delta.x), 0.001), half.y / maxf(absf(delta.y), 0.001))
	return {"at": inside.get_center() + delta * factor, "dir": delta.normalized()}


func present(sim: MatchSim, camera: Camera3D, views: Array, ball_world: Vector3, play_area: Rect2, enabled: bool, preview_enabled: bool) -> void:
	receiver_index = -1
	has_source = false
	confirmed = false
	show_ball = false
	ball_arrow = false
	safe = play_area
	visible = enabled
	if not enabled:
		_refresh_drawing()
		return
	if not camera.is_position_behind(ball_world):
		var projected := camera.unproject_position(ball_world)
		var edge := edge_indicator(safe, projected)
		if not edge.is_empty():
			ball_at = edge["at"]
			arrow_dir = edge["dir"]
			ball_arrow = true
			show_ball = true
		else:
			var side := camera.unproject_position(ball_world + camera.global_basis.x * C.BALL_R * 1.18)
			var screen_radius := side.distance_to(projected)
			# Only surround the ball when it becomes hard to see at a wide zoom.
			ball_at = projected
			ball_radius = maxf(7.5, screen_radius + 3.5)
			show_ball = screen_radius < 8.0
	elif camera is CameraRig and (camera as CameraRig).player_subject >= 0:
		var edge := behind_indicator(safe, camera.global_transform.affine_inverse() * ball_world)
		if not edge.is_empty():
			ball_at = edge["at"]
			arrow_dir = edge["dir"]
			ball_arrow = true
			show_ball = true
	if not preview_enabled:
		_refresh_drawing()
		return
	var target := sim.visible_pass_receiver()
	var from := -1
	if target >= 0:
		confirmed = true
	else:
		var preview := sim.human_pass_preview()
		if not preview.is_empty():
			target = int(preview["to"])
			from = int(preview["from"])
	if target >= 0 and target < views.size():
		var receiver := views[target] as PlayerView
		if receiver.visible:
			var point := receiver.global_position + Vector3.UP * 0.17
			if not camera.is_position_behind(point):
				var p := camera.unproject_position(point)
				if safe.grow(-15.0).has_point(p):
					receiver_index = target
					receiver_at = p
					if from >= 0 and from < views.size():
						var carrier := views[from] as PlayerView
						var start := carrier.global_position + Vector3.UP * 0.17
						if carrier.visible and not camera.is_position_behind(start):
							source_at = camera.unproject_position(start)
							has_source = safe.has_point(source_at)
	_refresh_drawing()


func _refresh_drawing() -> void:
	var has_drawables := show_ball or receiver_index >= 0
	# Clear old geometry once, then stop requesting redraws for an empty guide.
	if has_drawables or _had_drawables:
		queue_redraw()
	_had_drawables = has_drawables


func _draw() -> void:
	if receiver_index >= 0:
		var tint := CONFIRMED if confirmed else GOLD
		# A short directional cue instead of drawing a line over the whole pitch.
		if has_source:
			var difference := receiver_at - source_at
			var distance := difference.length()
			if distance > 45.0:
				var direction := difference / distance
				var start := source_at + direction * 22.0
				var length := minf(46.0, distance - 42.0)
				if length > 3.0:
					draw_line(start, start + direction * length, OUTLINE, 4.0, true)
					draw_line(start, start + direction * length, tint, 2.0, true)
		var center := receiver_at
		draw_arc(center, 15.5, 0.0, TAU, 32, OUTLINE, 4.5, true)
		if confirmed:
			draw_arc(center, 15.5, 0.0, TAU, 32, tint, 2.5, true)
		else:
			for i in 4:
				var angle := float(i) * PI * 0.5 + 0.18
				draw_arc(center, 15.5, angle, angle + 0.92, 10, tint, 2.5, true)
	if show_ball:
		if ball_arrow:
			var perpendicular := arrow_dir.orthogonal()
			var tip := ball_at + arrow_dir * 9.0
			var base := ball_at - arrow_dir * 6.0
			var points := PackedVector2Array([tip, base + perpendicular * 8.0, base - perpendicular * 8.0])
			draw_colored_polygon(points, Color("fff1b2"))
			var border := PackedVector2Array([points[0], points[1], points[2], points[0]])
			draw_polyline(border, OUTLINE, 2.0, true)
			draw_circle(base - arrow_dir * 7.0, 4.0, Color.WHITE)
		else:
			draw_arc(ball_at, ball_radius, 0.0, TAU, 24, OUTLINE, 3.5, true)
			draw_arc(ball_at, ball_radius, 0.0, TAU, 24, Color("fff1b2"), 1.6, true)
