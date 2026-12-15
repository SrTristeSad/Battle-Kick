class_name SimBall
extends RefCounted
## Ball physics: gravity, drag, rolling friction, boards, posts, crossbar and nets.

var pos := Vector3(0, C.BALL_R, 0)
var vel := Vector3.ZERO
var owner: int = -1          # index of the player in possession, -1 = loose
var last_touch: int = -1
var in_goal: int = 0         # 0 = no, +1 = ball inside the +x goal, -1 = inside the -x goal
var spin: float = 0.0        # visual only
var field_type := C.FIELD_COURT
var surface_type := C.SURFACE_ASPHALT
var out_of_play := false
var exit_axis := C.EXIT_NONE
var in_box := false          # entered a goal through the mouth (only then can it be a goal)


func reset(at: Vector2) -> void:
	pos = Vector3(at.x, C.BALL_R, at.y)
	vel = Vector3.ZERO
	owner = -1
	in_goal = 0
	out_of_play = false
	exit_axis = C.EXIT_NONE
	in_box = false


func roll_decel() -> float:
	if field_type == C.FIELD_COURT:
		return C.BALL_ROLL_DECEL
	return C.DIRT_ROLL_DECEL if surface_type == C.SURFACE_DIRT or field_type == C.FIELD_STONES else C.ASPHALT_ROLL_DECEL


func floor_restitution() -> float:
	if field_type == C.FIELD_COURT:
		return C.BALL_FLOOR_REST
	return C.DIRT_FLOOR_REST if surface_type == C.SURFACE_DIRT or field_type == C.FIELD_STONES else C.ASPHALT_FLOOR_REST


func on_ground() -> bool:
	return pos.y <= C.BALL_R + 0.02 and absf(vel.y) < 0.6


func ground_speed() -> float:
	return Vector2(vel.x, vel.z).length()


## Advances the ball by dt. Returns a list of collision event names.
## Fast balls are integrated in sub-steps of at most MAX_STEP metres so they can never
## tunnel through a post or the end board next to the goal.
const MAX_STEP := 0.1


func step(dt: float) -> Array:
	var ev: Array = []
	if owner >= 0 or (field_type != C.FIELD_COURT and (out_of_play or in_goal != 0)):
		return ev
	var sp := vel.length()
	if sp > C.BALL_MAX_SPEED:
		vel = vel / sp * C.BALL_MAX_SPEED
		sp = C.BALL_MAX_SPEED
	var n := maxi(1, ceili(sp * dt / MAX_STEP))
	var h := dt / n
	for i in n:
		_sub_step(h, ev)
		if in_goal != 0 or out_of_play:
			break
	return ev


func _sub_step(dt: float, ev: Array) -> void:
	var before := pos
	vel.y -= C.GRAVITY * dt
	vel *= 1.0 - C.BALL_AIR_DRAG * dt
	pos += vel * dt
	# floor
	if pos.y < C.BALL_R:
		pos.y = C.BALL_R
		if vel.y < -1.5:
			vel.y = -vel.y * floor_restitution()
			vel.x *= 0.92
			vel.z *= 0.92
			if not ev.has("bounce"):
				ev.append("bounce")
		else:
			vel.y = 0.0
	if pos.y <= C.BALL_R + 0.001 and vel.y == 0.0:
		var hv := Vector2(vel.x, vel.z)
		var s := hv.length()
		if s > 0.0:
			var ns := maxf(0.0, s - roll_decel() * dt)
			hv = hv / s * ns
			vel.x = hv.x
			vel.z = hv.y
	spin += ground_speed() * dt / C.BALL_R
	if field_type == C.FIELD_COURT:
		_collide_arena(ev)
	else:
		_open_boundary(before, ev)


func _open_boundary(before: Vector3, ev: Array) -> void:
	# An improvised goal has no physical crossbar, net or rebound wall.
	# Evaluate the first fully crossed boundary, including diagonal corner exits.
	var tx := INF
	var tz := INF
	var delta := pos - before
	var hx := C.field_half_length(field_type)
	var hz := C.field_half_width(field_type)
	var end_x := signf(pos.x) * (hx + C.BALL_R)
	var end_z := signf(pos.z) * (hz + C.BALL_R)
	if absf(pos.x) >= hx + C.BALL_R and absf(delta.x) > 0.00001:
		tx = clampf((end_x - before.x) / delta.x, 0.0, 1.0)
	if absf(pos.z) >= hz + C.BALL_R and absf(delta.z) > 0.00001:
		tz = clampf((end_z - before.z) / delta.z, 0.0, 1.0)
	if tx == INF and tz == INF:
		return
	var crossing := before.lerp(pos, minf(tx, tz))
	var goal := tx <= tz and absf(crossing.z) <= C.goal_half_width(field_type) - C.BALL_R and crossing.y <= C.goal_height(field_type) - C.BALL_R
	pos = crossing
	vel = Vector3.ZERO
	if goal:
		in_goal = int(signf(end_x))
	else:
		out_of_play = true
		exit_axis = C.EXIT_END if tx <= tz else C.EXIT_SIDE
		ev.append("ball_out")


func _reflect(n: Vector3, rest: float) -> void:
	var vn := vel.dot(n)
	if vn < 0.0:
		vel -= n * vn * (1.0 + rest)
		# tangential damping
		vel *= 0.96


func _collide_arena(ev: Array) -> void:
	var r := C.BALL_R
	var ax := absf(pos.x)
	var sx := signf(pos.x) if pos.x != 0.0 else 1.0
	# --- goal frame and nets ---
	var mouth := absf(pos.z) < C.GOAL_HW - r * 0.5 and pos.y < C.GOAL_H - r * 0.5
	if ax < C.HX - r:
		in_box = false
	elif mouth:
		in_box = true
	if ax > C.HX - r and in_box:
		# inside or entering the goal box
		if ax > C.HX + C.GOAL_DEPTH - r:
			pos.x = sx * (C.HX + C.GOAL_DEPTH - r)
			_reflect(Vector3(-sx, 0, 0), C.BALL_NET_REST)
			ev.append("net")
		# sloping back net: from the roof edge (NET_TOP_DEPTH, GOAL_H) down to (GOAL_DEPTH, 0)
		var run := C.GOAL_DEPTH - C.NET_TOP_DEPTH
		var a := absf(pos.x) - C.HX - C.NET_TOP_DEPTH
		if a > -r:
			var n2 := Vector2(C.GOAL_H, run).normalized()   # outward normal in (depth, height)
			var dist := (a * C.GOAL_H + pos.y * run - C.GOAL_H * run) / Vector2(C.GOAL_H, run).length()
			if dist > -r:
				var push := dist + r
				pos.x -= sx * n2.x * push
				pos.y -= n2.y * push
				_reflect(Vector3(-sx * n2.x, -n2.y, 0), C.BALL_NET_REST)
				pos.y = maxf(pos.y, r)
				ev.append("net")
		if ax > C.HX:
			if absf(pos.z) > C.GOAL_HW - r:
				var sz := signf(pos.z)
				pos.z = sz * (C.GOAL_HW - r)
				_reflect(Vector3(0, 0, -sz), C.BALL_NET_REST)
				ev.append("net")
			if pos.y > C.GOAL_H - r:
				pos.y = C.GOAL_H - r
				_reflect(Vector3(0, -1, 0), C.BALL_NET_REST)
				ev.append("net")
		if absf(pos.x) > C.HX + r:
			in_goal = int(sx)
	elif ax > C.HX - r:
		# end board around the goal (also catches a ball that never entered the mouth)
		pos.x = sx * (C.HX - r)
		_reflect(Vector3(-sx, 0, 0), C.BALL_WALL_REST)
		ev.append("wall")
	# posts (vertical cylinders at the mouth edges)
	if pos.y < C.GOAL_H + r:
		for pz: float in [-C.GOAL_HW, C.GOAL_HW]:
			var d := Vector2(pos.x - sx * C.HX, pos.z - pz)
			var mind := r + C.POST_R
			if d.length_squared() < mind * mind and d.length_squared() > 0.000001:
				var dl := d.length()
				var n2 := d / dl
				pos.x = sx * C.HX + n2.x * mind
				pos.z = pz + n2.y * mind
				_reflect(Vector3(n2.x, 0, n2.y), C.BALL_WALL_REST)
				ev.append("post")
	# crossbar (horizontal cylinder along z)
	if absf(pos.z) < C.GOAL_HW + r:
		var d2 := Vector2(pos.x - sx * C.HX, pos.y - C.GOAL_H)
		var mind2 := r + C.POST_R
		if d2.length_squared() < mind2 * mind2 and d2.length_squared() > 0.000001:
			var dl2 := d2.length()
			var n3 := d2 / dl2
			pos.x = sx * C.HX + n3.x * mind2
			pos.y = C.GOAL_H + n3.y * mind2
			_reflect(Vector3(n3.x, n3.y, 0), C.BALL_WALL_REST)
			ev.append("post")
	# --- side boards ---
	if absf(pos.z) > C.HZ - r:
		var sz2 := signf(pos.z)
		pos.z = sz2 * (C.HZ - r)
		_reflect(Vector3(0, 0, -sz2), C.BALL_WALL_REST)
		ev.append("wall")
	# --- rounded corners ---
	var cx := C.HX - C.CORNER_R
	var cz := C.HZ - C.CORNER_R
	if absf(pos.x) > cx and absf(pos.z) > cz and absf(pos.x) <= C.HX:
		var c := Vector2(signf(pos.x) * cx, signf(pos.z) * cz)
		var d3 := Vector2(pos.x, pos.z) - c
		var lim := C.CORNER_R - r
		if d3.length() > lim:
			var n4 := d3.normalized()
			pos.x = c.x + n4.x * lim
			pos.z = c.y + n4.y * lim
			_reflect(Vector3(-n4.x, 0, -n4.y), C.BALL_WALL_REST)
			ev.append("wall")


## Predicted ground-plane positions for the next n samples of step dt (ignores boards).
func predict(n: int, dt: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(maxi(0, n))
	var p := pos
	var v := vel
	# These constants are invariant over the entire prediction. Keep the exact
	# integration order and sample times, but avoid repeating field lookups.
	var gravity_step := C.GRAVITY * dt
	var drag := 1.0 - C.BALL_AIR_DRAG * dt
	var restitution := floor_restitution()
	var friction := roll_decel() * dt
	var limit_x := C.field_half_length(field_type) - 0.3
	var limit_z := C.field_half_width(field_type) - 0.3
	for i in n:
		v.y -= gravity_step
		v *= drag
		p += v * dt
		if p.y < C.BALL_R:
			p.y = C.BALL_R
			if v.y < -1.5:
				v.y = -v.y * restitution
			else:
				v.y = 0.0
		if p.y <= C.BALL_R + 0.001 and v.y == 0.0:
			var h := Vector2(v.x, v.z)
			var s := h.length()
			if s > 0.0:
				var ns := maxf(0.0, s - friction)
				h = h / s * ns
				v.x = h.x
				v.z = h.y
		# clamp into the arena so targets stay reachable
		p.x = clampf(p.x, -limit_x, limit_x)
		p.z = clampf(p.z, -limit_z, limit_z)
		out[i] = p
	return out
