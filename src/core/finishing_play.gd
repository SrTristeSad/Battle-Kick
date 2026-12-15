class_name FinishingPlay
extends RefCounted
## Grounded finishing and second-ball decisions. Keep the original input,
## speed ranges, shot randomness, collision geometry and keeper reactions.

const REBOUND_WINDOW := 2.4
const REBOUND_SPEED_MAX := 14.0


static func goal_opening(sim: MatchSim, team: int, from: Vector2) -> float:
	var goal := sim.goal_pos(team)
	if (goal.x - from.x) * sim.attack_dir(team) <= C.BALL_R:
		return 0.0
	var half := maxf(0.05, C.goal_half_width(sim.field_type) - C.BALL_R)
	var left := Vector2(goal.x, -half) - from
	var right := Vector2(goal.x, half) - from
	return absf(left.angle_to(right))


static func pressure(sim: MatchSim, p: SimPlayer) -> float:
	var gap := 4.0
	for obj in sim.team_players(1 - p.team, true):
		var rival := obj as SimPlayer
		if rival.can_act():
			gap = minf(gap, p.pos.distance_to(rival.pos))
	return 1.0 - smoothstep(0.8, 2.8, gap)


static func profile(sim: MatchSim, p: SimPlayer, charge: float, distance: float, direction: Vector2) -> Dictionary:
	var street := sim.field_type == C.FIELD_STREET
	var effort := clampf(charge, 0.0, 1.0)
	var balance := smoothstep(-0.25, 0.85, p.facing.dot(direction))
	var pace := clampf(p.vel.length() / maxf(p.max_speed(), 0.1), 0.0, 1.0)
	var strain := maxf(pressure(sim, p), pace * (1.0 - balance))
	# Short touches trade power for a lower, more accurate finish.
	# Precision fades with distance and poor balance; it is not a lock-on.
	var close := 1.0 - smoothstep(5.0 if street else 8.0, 12.0 if street else 18.0, distance)
	var placement := (1.0 - smoothstep(0.25, 0.65, effort)) * close * lerpf(0.45, 1.0, balance)
	var sigma_scale := lerpf(1.0, 0.68, placement * (1.0 - strain * 0.65))
	sigma_scale *= 1.0 + strain * (0.08 + effort * 0.12)
	var low := 0.19 if street else 0.25
	var high := 0.42 if street else 1.9
	return {"sigma_scale": sigma_scale, "height_low": low,
		"height_high": lerpf(high, 0.30 if street else 0.82, placement),
		"height_noise": lerpf(1.0, 0.68, placement),
		"placed": placement > 0.4}


static func outfield_lane(sim: MatchSim, team: int, start: Vector2, finish: Vector2) -> float:
	var clearance := 4.0
	for obj in sim.team_players(1 - team, true):
		var rival := obj as SimPlayer
		if not rival.can_act() and not rival.can_touch():
			continue
		var future := rival.pos + (rival.vel * 0.18).limit_length(0.85)
		var nearest := Geometry2D.get_closest_point_to_segment(future, start, finish)
		clearance = minf(clearance, nearest.distance_to(future))
	return clearance


static func keeper_gap(sim: MatchSim, team: int, start: Vector2, finish: Vector2) -> float:
	if sim.field_type == C.FIELD_STREET:
		return 2.0 # no keeper in Gozinho
	var keeper := sim.keeper(1 - team)
	if not keeper.active or (not keeper.can_act() and not keeper.can_touch()):
		return 2.0
	var span := finish.x - start.x
	if absf(span) < 0.001:
		return 0.0
	# Estimate where the ball passes the keeper's actual depth, not only
	# where it crosses the goal line. Never read his random save outcome.
	var flight := start.distance_to(finish) / C.SHOT_MAX
	var horizon := clampf(flight * 0.5, 0.0, 0.22)
	var future := keeper.pos + (keeper.vel * horizon).limit_length(0.8)
	var along := clampf((future.x - start.x) / span, 0.0, 1.0)
	return future.distance_to(start.lerp(finish, along))


static func option_at(sim: MatchSim, p: SimPlayer, start: Vector2) -> Dictionary:
	var goal := sim.goal_pos(p.team)
	var width := C.goal_half_width(sim.field_type)
	var reach := maxf(0.0, width - minf(0.55, width * 0.35))
	var opening := goal_opening(sim, p.team, start)
	var result := {"aim": 0.0, "lane": 0.0, "keeper_gap": 0.0, "opening": opening, "score": -INF}
	if opening <= 0.0:
		return result
	for z: float in [0.0, -reach, reach, -reach * 0.5, reach * 0.5]:
		var finish := Vector2(goal.x, z)
		var lane := outfield_lane(sim, p.team, start, finish)
		var gap := keeper_gap(sim, p.team, start, finish)
		var score := minf(lane, 2.8) * 1.1 + minf(gap, 2.2) * 0.75 - absf(z) * 0.10
		if lane < 0.6:
			score -= 2.0
		if score > float(result["score"]):
			result = {"aim": z, "lane": lane, "keeper_gap": gap, "opening": opening, "score": score}
	return result


static func ai_charge(sim: MatchSim, p: SimPlayer, option: Dictionary, gap: float) -> float:
	var distance := sim.ball_flat().distance_to(sim.goal_pos(p.team))
	var street := sim.field_type == C.FIELD_STREET
	var toward := (Vector2(sim.goal_pos(p.team).x, float(option["aim"])) - sim.ball_flat()).normalized()
	if distance <= (6.5 if street else 10.0) and float(option["lane"]) >= 1.0 and float(option.get("keeper_gap", 0.0)) >= 1.0 and float(option.get("opening", 0.0)) >= (0.14 if street else 0.22) and gap >= 1.3 and p.facing.dot(toward) >= 0.45:
		return 0.28
	return 0.85


static func rebound_contact(sim: MatchSim, p: SimPlayer) -> Dictionary:
	if not sim.rebound_active(p.team) or p.human >= 0 or p.is_gk() or not p.can_act() or p.buf_action != C.ACT_NONE:
		return {}
	if sim.presser[p.team] != p.index or sim.ball.ground_speed() > REBOUND_SPEED_MAX:
		return {}
	var street := sim.field_type == C.FIELD_STREET
	var window := minf(C.BUFFER_TIME, sim.rebound_remaining)
	# Only prepare a low contact that is within the existing movement and
	# reception reach. Higher contacts use the established aerial system.
	for i in range(-1, mini(sim.ball_path.size(), floori(window / MatchSim.PATH_DT))):
		var t := (i + 1) * MatchSim.PATH_DT
		var sample := sim.ball.pos if i < 0 else sim.ball_path[i]
		if sample.y > C.AERIAL_MIN_Y or p.touch_cd > t:
			continue
		var at := Vector2(sample.x, sample.z)
		if at.distance_to(sim.goal_pos(p.team)) > (8.0 if street else 12.0):
			continue
		if p.pos.distance_to(at) > MatchSim.interception_reach(p, at, t, p.max_speed()):
			continue
		var option := option_at(sim, p, at)
		if float(option["lane"]) < (0.7 if street else 0.9) or float(option["opening"]) < (0.10 if street else 0.16):
			continue
		return {"spot": at, "aim": option["aim"]}
	return {}
