class_name AerialPlay
extends RefCounted
## Crosses and aerial contacts retain the existing reach, kick statistics,
## ball integrator and input buffer. No forced receiving or guaranteed goal.

const CROSS_ARRIVAL_Y := 1.70
const HEADER_IDEAL_Y := 1.83
const VOLLEY_IDEAL_Y := 0.90
const BICYCLE_IDEAL_Y := 1.42
const BICYCLE_MAX_Y := 2.25


static func interactive(sim: MatchSim) -> bool:
	return not sim.humans.is_empty()


static func wide_origin(sim: MatchSim, passer: SimPlayer) -> bool:
	return absf(passer.pos.y) >= sim.half_width() * 0.55 and passer.pos.x * sim.attack_dir(passer.team) >= sim.half_length() * 0.15


static func arrival_space(sim: MatchSim, team: int, spot: Vector2, flight: float) -> float:
	var space := 4.0
	# Conservative short prediction, including the active court keeper.
	# No teleporting defenders or perfect knowledge of future input.
	var horizon := clampf(flight, 0.0, 0.85)
	for obj in sim.team_players(1 - team):
		var rival := obj as SimPlayer
		if rival.can_act() or rival.can_touch():
			var future := rival.pos + (rival.vel * horizon).limit_length(2.2)
			space = minf(space, future.distance_to(spot))
	return space


static func cross_plan(sim: MatchSim, passer: SimPlayer, receiver: SimPlayer) -> Dictionary:
	if not interactive(sim) or sim.phase != C.PH_PLAY or sim.penalty_lock or sim.ball.owner != passer.index:
		return {}
	if receiver.team != passer.team or receiver.index == passer.index or not receiver.can_act() or receiver.is_gk():
		return {}
	var street := sim.field_type == C.FIELD_STREET
	if not wide_origin(sim, passer):
		return {}
	var distance := passer.pos.distance_to(receiver.pos)
	if distance < (3.0 if street else 4.5) or distance > (13.0 if street else 19.0):
		return {}
	var t := clampf(distance / C.LOB_SPEED_H, 0.75, 1.6)
	var lead := (receiver.vel * (t * 0.65 + C.KICK_WINDUP)).limit_length(1.5 if street else 2.5)
	var spot := OffensiveCombination.limit_receiver_lead(sim, receiver, receiver.pos + lead)
	spot.x = clampf(spot.x, -sim.half_length() + 1.0, sim.half_length() - 1.0)
	spot.y = clampf(spot.y, -sim.half_width() + 1.0, sim.half_width() - 1.0)
	if absf(spot.y) > absf(passer.pos.y) - 1.0 or spot.distance_to(sim.goal_pos(passer.team)) > (9.0 if street else 12.0):
		return {}
	var space := TeamAI.receiving_space(sim, spot, passer.team)
	if OffensiveCombination.enabled(sim):
		space = minf(space, arrival_space(sim, passer.team, spot, t))
	if space < 1.1:
		return {}
	return {"index": receiver.index, "spot": spot, "score": space * 1.3 - spot.distance_to(sim.goal_pos(passer.team)) * 0.25 - distance * 0.07}


static func best_cross(sim: MatchSim, passer: SimPlayer) -> Dictionary:
	var best := {}
	var score := -INF
	for obj in sim.team_players(passer.team, true):
		var receiver := obj as SimPlayer
		var option := cross_plan(sim, passer, receiver)
		if not option.is_empty() and float(option["score"]) > score:
			best = option
			score = float(option["score"])
	return best


static func technique(height: float, alignment: float) -> int:
	if height < C.AERIAL_MIN_Y or height > C.AERIAL_MAX_Y:
		return -1
	if height >= C.HEADER_MIN_Y and alignment > -0.3:
		return MatchSim.AER_HEADER
	if alignment < 0.15:
		return MatchSim.AER_BICYCLE if height <= BICYCLE_MAX_Y else -1
	return MatchSim.AER_VOLLEY if height < C.HEADER_MIN_Y else -1


static func ideal_height(kind: int) -> float:
	match kind:
		MatchSim.AER_HEADER:
			return HEADER_IDEAL_Y
		MatchSim.AER_BICYCLE:
			return BICYCLE_IDEAL_Y
	return VOLLEY_IDEAL_Y


static func contact_kind(sim: MatchSim, p: SimPlayer, height: float, hint: Vector2 = Vector2.ZERO) -> int:
	var toward := MatchSim.manual_street_direction(p, hint) if sim.field_type == C.FIELD_STREET and p.human >= 0 else (sim.goal_pos(p.team) - p.pos).normalized()
	return technique(height, p.facing.dot(toward))


static func choose_contact(sim: MatchSim) -> int:
	if sim.ball.owner >= 0:
		return -1
	var selected := -1
	var best := INF
	for obj in sim.players:
		var p := obj as SimPlayer
		if p.buf_action != C.ACT_AERIAL or not p.buffer_valid(sim.touch_id, sim.ball.owner) or p.buf_possession or not p.can_act() or p.is_gk() or p.touch_cd > 0.0:
			continue
		var distance := p.pos.distance_to(sim.ball_flat())
		if distance > C.AERIAL_REACH:
			continue
		var kind := contact_kind(sim, p, sim.ball.pos.y, p.buf_dir)
		if kind < 0:
			continue
		var cost := distance / C.AERIAL_REACH + absf(sim.ball.pos.y - ideal_height(kind)) * 0.18
		if cost < best:
			selected = p.index
			best = cost
	return selected


static func can_buffer(sim: MatchSim, p: SimPlayer, hint: Vector2 = Vector2.ZERO) -> bool:
	if sim.ball.owner >= 0 or not p.can_act() or p.is_gk():
		return false
	if p.touch_cd <= 0.0 and p.pos.distance_to(sim.ball_flat()) <= C.AERIAL_REACH and contact_kind(sim, p, sim.ball.pos.y, hint) >= 0:
		return true
	# Reuse the current trajectory prediction. A buffer only arms the
	# input; the real contact still has to occur within the old radius.
	for i in mini(sim.ball_path.size(), floori(C.BUFFER_TIME / MatchSim.PATH_DT)):
		var t := (i + 1) * MatchSim.PATH_DT
		var sample := sim.ball_path[i]
		if p.touch_cd > t or contact_kind(sim, p, sample.y, hint) < 0:
			continue
		var target := Vector2(sample.x, sample.z)
		if p.pos.distance_to(target) <= C.AERIAL_REACH + p.max_speed() * t:
			return true
	return false


static func name_for(kind: int) -> String:
	match kind:
		MatchSim.AER_HEADER:
			return "CABEÇADA"
		MatchSim.AER_BICYCLE:
			return "BICICLETA"
	return "VOLEIO"


static func pose_progress(remaining: float) -> float:
	return 1.0 - clampf(remaining / C.AERIAL_TIME, 0.0, 1.0)
