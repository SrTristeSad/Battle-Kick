class_name DribbleControl
extends RefCounted
## Human footwork, based on travelled distance rather than absolute match
## time. No bonus speed, invulnerability, additional resource or RNG.

const COURT_STRIDE := 2.20
const STREET_STRIDE := 1.85
const ARC_MIN_RADIUS := 0.30
const ARC_MAX_TURN := 19.0
const LEAN_MAX := 0.14
const PRESSURE_RANGE := 1.65
const PRESSURE_BIAS_MAX := 0.14
const PRESSURE_RESPONSE := 2.0


static func advance_phase(phase: float, distance: float, field: int) -> float:
	var stride := STREET_STRIDE if field == C.FIELD_STREET else COURT_STRIDE
	# Ignore implausible distances from corrections/teleports.
	if distance < 0.0 or distance > 0.45:
		return phase
	return fposmod(phase + TAU * distance / stride, TAU)


static func turn_amount(velocity: Vector2, input: Vector2) -> float:
	if velocity.length_squared() < 0.25 or input.length_squared() < 0.04:
		return 0.0
	var alignment := velocity.normalized().dot(input.normalized())
	return smoothstep(0.15, 1.25, 1.0 - alignment)


static func steering_response(velocity: Vector2, desired: Vector2) -> float:
	if desired.length_squared() < 0.0001:
		return C.CONTROL_BRAKE_MUL
	if velocity.length_squared() <= 0.16:
		return 1.0
	# Gradual assistance for diagonal changes rather than a discontinuous
	# multiplier which only switches on when the dot product reaches zero.
	return lerpf(1.0, C.CONTROL_TURN_MUL, smoothstep(0.15, 1.0, 1.0 - velocity.normalized().dot(desired.normalized())))


static func target(p: SimPlayer, field: int) -> Vector2:
	var street := field == C.FIELD_STREET
	var close := C.STREET_DRIBBLE_CLOSE if street else C.DRIBBLE_OFFSET
	var running := C.STREET_DRIBBLE_RUN if street else C.COURT_DRIBBLE_RUN
	var lateral := C.STREET_DRIBBLE_LATERAL if street else C.COURT_DRIBBLE_LATERAL
	var ratio := clampf(p.vel.length() / maxf(p.max_speed(), 0.01), 0.0, 1.0)
	var turn := turn_amount(p.vel, p.control_move)
	# On a sharp cut, shorten the next touch, then naturally extend it
	# again as the running direction aligns. Never exceed normal reach.
	var extension := lerpf(close, running, ratio * (1.0 - 0.82 * turn))
	return p.pos + p.facing * extension + p.facing.orthogonal() * (lateral * sin(p.dribble_phase) * ratio * (1.0 - 0.55 * turn))


# A short, input-directed touch away from an exposed foot. It is not an
# automatic dodge: neutral input, movement towards the marker, distant
# rivals and a ball already protected by the carrier give no correction.
static func pressure_offset(p: SimPlayer, ordinary: Vector2, rival: SimPlayer) -> Vector2:
	if p.control_move.length_squared() < 0.04 or not rival.can_act() or rival.is_gk() or rival.team == p.team:
		return Vector2.ZERO
	var separation := p.pos - rival.pos
	var distance := separation.length()
	if distance <= 0.001 or distance >= PRESSURE_RANGE:
		return Vector2.ZERO
	var away := separation / distance
	var intent := smoothstep(0.2, 0.8, p.control_move.normalized().dot(away))
	var close := 1.0 - smoothstep(0.8, PRESSURE_RANGE, distance)
	var exposure := 1.0 - smoothstep(0.45, 1.25, ordinary.distance_to(rival.pos))
	var normal := ordinary - p.pos
	if normal.length_squared() < 0.09:
		return Vector2.ZERO
	var desired := (normal + away * (PRESSURE_BIAS_MAX * intent * close * exposure)).limit_length(normal.length())
	return (desired - normal).limit_length(PRESSURE_BIAS_MAX)


static func pressure_step(previous: Vector2, desired: Vector2, dt: float) -> Vector2:
	return previous.move_toward(desired.limit_length(PRESSURE_BIAS_MAX), maxf(dt, 0.0) * PRESSURE_RESPONSE).limit_length(PRESSURE_BIAS_MAX)


static func pressure_target(p: SimPlayer, ordinary: Vector2) -> Vector2:
	var normal := ordinary - p.pos
	# Never extend the original touch reach, or drag the ball through the
	# player's centre. Smooth bias is bounded even during a sharp turn.
	var offset := (normal + p.pressure_bias).limit_length(normal.length())
	if offset.length() < ARC_MIN_RADIUS and normal.length() >= ARC_MIN_RADIUS:
		offset = (offset.normalized() if offset.length_squared() > 0.000001 else normal.normalized()) * ARC_MIN_RADIUS
	return p.pos + offset


# Guard is an explicit player action. Evaluate the space around the
# carrier against every nearby active rival rather than the nearest one
# alone. Never change the carrier's position or enlarge the shield radius.
static func shield_target(p: SimPlayer, threats: Array[Vector2], current: Vector2, field_limit: Vector2) -> Vector2:
	var facing := p.facing.normalized()
	if facing.is_zero_approx():
		facing = Vector2.RIGHT
	var prior := current - p.pos
	var continuity := prior.normalized() if prior.length() >= ARC_MIN_RADIUS and prior.length() <= C.CONTROL_BALL_MAX_REACH else Vector2.ZERO
	var directions: Array[Vector2] = [facing]
	if not threats.is_empty():
		if not continuity.is_zero_approx():
			directions.append(continuity)
		for rival in threats:
			var away := (p.pos - rival).normalized()
			if not away.is_zero_approx():
				directions.append(away)
	for i in range(1, 16):
		directions.append(facing.rotated(float(i) * TAU / 16.0))
	var best := (p.pos + facing * C.STREET_SHIELD_OFFSET).clamp(-field_limit, field_limit)
	var best_score := -INF
	for direction in directions:
		var candidate := p.pos + direction * C.STREET_SHIELD_OFFSET
		if absf(candidate.x) > field_limit.x or absf(candidate.y) > field_limit.y:
			continue
		var clearance := 0.0 if threats.is_empty() else INF
		for rival in threats:
			clearance = minf(clearance, candidate.distance_to(rival))
		# The worst-exposed foot dominates. A small continuity preference
		# avoids alternating equivalent feet when rivals have similar distance.
		var score := clearance + 0.08 * direction.dot(facing)
		if not threats.is_empty():
			score += 0.10 * direction.dot(continuity)
		if score > best_score + 0.00001:
			best_score = score
			best = candidate
	return best


static func arc_follow(current: Vector2, target_position: Vector2, carrier: Vector2, velocity: Vector2, ordinary: Vector2, dt: float) -> Vector2:
	# For a large direction change, transport the old touch with the
	# runner and guide it around the feet instead of directly through
	# the player's centre. Ordinary running and freshly won/distant
	# balls retain the existing bounded control correction.
	if dt <= 0.0:
		return ordinary
	var from := current + velocity * dt * C.CONTROL_BALL_LEAD - carrier
	var to := target_position - carrier
	var radius := from.length()
	if radius < ARC_MIN_RADIUS or radius > C.CONTROL_BALL_MAX_REACH or to.length() < ARC_MIN_RADIUS:
		return ordinary
	var angle := from.angle_to(to)
	if absf(angle) <= PI / 3.0:
		return ordinary
	# At exact reversal choose a stable side; tiny float noise should
	# not flip the chosen path between successive ticks.
	if absf(absf(angle) - PI) < 0.0001:
		angle = PI
	var next_radius := clampf(lerpf(radius, to.length(), C.CONTROL_BALL_CORRECTION), ARC_MIN_RADIUS, C.CONTROL_BALL_MAX_REACH)
	var next_dir := from.normalized().rotated(clampf(angle, -ARC_MAX_TURN * dt, ARC_MAX_TURN * dt))
	return carrier + next_dir * next_radius


static func lean_target(previous: float, current: float, speed: float, dt: float) -> float:
	if dt <= 0.0 or speed <= 0.5:
		return 0.0
	var rate := angle_difference(previous, current) / maxf(dt, 0.001)
	return clampf(rate / 9.0, -1.0, 1.0) * LEAN_MAX * clampf(speed / 4.5, 0.0, 1.0)


static func football_priority(input: InputFrame, charge: float) -> bool:
	return input.pass_pressed or input.shoot_pressed or input.lob_pressed or input.aerial_pressed or input.attack_pressed or input.power_pressed or (charge >= 0.0 and not input.shoot_held)


# A real descending pass can be cushioned on the chest, but a fast ball
# arriving from behind is harder to trap. Keep the original foot threshold.
const CHEST_DESCENT_SPEED := 7.5


static func chest_control_limit(foot_limit: float, front: float) -> float:
	return foot_limit * lerpf(0.55, 0.85, clampf((front + 1.0) * 0.5, 0.0, 1.0))


static func chest_height_step(height: float, dt: float) -> float:
	return move_toward(maxf(height, C.BALL_R), C.BALL_R, CHEST_DESCENT_SPEED * maxf(dt, 0.0))


static func reception_phase(side: float) -> float:
	if absf(side) < 0.05:
		return 0.0
	return PI * 0.5 if side > 0.0 else PI * 1.5
