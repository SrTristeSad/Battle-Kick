class_name DefensiveTransition
extends RefCounted
## Tactical decisions for interactive matches. No changes to attributes,
## controls, tackle probabilities, ball physics, or CPU-only formations.

const COUNTER_SECONDS := 2.2
const LOOSE_MEMORY := 3.0
const COVER_MARGIN := 0.25
const MARK_MEMORY := 0.85


static func enabled(sim: MatchSim) -> bool:
	return not sim.humans.is_empty() and not sim.practice


# Reserve an attacking lane only for a verified, still-live directed pass.
static func live_pass_receiver(sim: MatchSim) -> int:
	if sim.ball.owner >= 0 or sim.shot_live or sim.pass_t <= 0.0 or sim.pass_target < 0 or sim.pass_target >= sim.players.size():
		return -1
	var p := sim.players[sim.pass_target] as SimPlayer
	return p.index if p.can_act() and not p.is_gk() and sim.verified_pass_from(p) >= 0 else -1


static func human_pressing(sim: MatchSim, p: SimPlayer) -> bool:
	if p.human < 0 or not p.can_act():
		return false
	var h := sim.human_of(p.human)
	if h.is_empty() or int(h["player"]) != p.index:
		return false
	var to_ball := sim.ball_flat() - p.pos
	if to_ball.length() <= C.STEAL_DIST:
		return true
	var input: InputFrame = h["input"]
	var toward := sim.intercept_point(p) - p.pos
	if toward.length_squared() < 0.01:
		toward = to_ball
	return input.move.length_squared() >= 0.09 and input.move.normalized().dot(toward.normalized()) >= 0.35


static func choose_presser(sim: MatchSim, team: int, order: Array, times: Dictionary, previous: int) -> int:
	var eligible: Array[int] = []
	var fastest := INF
	for id in order:
		var p := sim.players[int(id)] as SimPlayer
		if p.team != team or p.is_gk() or not p.can_act() or not times.has(p.index):
			continue
		if p.human >= 0 and not human_pressing(sim, p):
			continue
		eligible.append(p.index)
		fastest = minf(fastest, float(times[p.index]))
	var best := -1
	var best_time := INF
	var best_manual := false
	for id in eligible:
		var p := sim.players[id] as SimPlayer
		var time := float(times[id])
		var manual := p.human >= 0
		if manual and time > fastest + 0.60:
			continue
		if best < 0 or (manual and not best_manual) or (manual == best_manual and (time < best_time or (is_equal_approx(time, best_time) and id < best))):
			best = id
			best_time = time
			best_manual = manual
	# Hysteresis only retains eligible, genuinely participating players.
	if best >= 0 and not best_manual and eligible.has(previous) and float(times[previous]) <= best_time + 0.35:
		return previous
	return best


static func press_spot(sim: MatchSim, p: SimPlayer) -> Vector2:
	var target := sim.intercept_point(p)
	if sim.ball.owner >= 0:
		var carrier := sim.players[sim.ball.owner] as SimPlayer
		if carrier.team != p.team:
			var future := sim.ball_flat() + (carrier.vel * 0.18).limit_length(0.90)
			var toward_goal := (sim.own_goal(p.team) - future).normalized()
			target = future
			var relative := p.pos - future
			# Far wrong-side defender approaches the inside shoulder.
			# At actual tackle distance, return to the exposed ball.
			if relative.length() > 2.0 and relative.dot(toward_goal) < -0.7:
				var side := signf(relative.dot(toward_goal.orthogonal()))
				if is_zero_approx(side):
					side = -1.0 if p.slot % 2 == 0 else 1.0
				target += toward_goal * minf(0.85, future.distance_to(sim.own_goal(p.team)) * 0.25)
				target += toward_goal.orthogonal() * side * 0.60
	return TeamAI._street_position(sim, target) if sim.field_type == C.FIELD_STREET else TeamAI.court_position(sim, target)


static func street_goal_cover(sim: MatchSim, team: int, predicted: Vector2, origin: Vector2) -> Vector2:
	# With no goalkeeper, protect the actual centre shooting lane. In
	# particular, clamping X near the end line must also recalculate Y.
	var goal := sim.own_goal(team)
	var distance := predicted.distance_to(goal)
	var direction := sim.attack_dir(team)
	var depth := minf(3.1, distance * 0.58)
	var desired := predicted + (goal - predicted).normalized() * depth
	var x := clampf(desired.x, -sim.half_length() + 0.9, sim.half_length() - 0.9)
	if (x - origin.x) * direction > 0.0:
		x = clampf(origin.x, -sim.half_length() + 0.9, sim.half_length() - 0.9)
	var span := predicted.x - goal.x
	var ratio := clampf((x - goal.x) / span, 0.0, 1.0) if absf(span) > 0.001 else 0.0
	return TeamAI._street_position(sim, Vector2(x, lerpf(goal.y, predicted.y, ratio)))


static func street_cover_pace(sim: MatchSim, p: SimPlayer) -> float:
	var goal := sim.own_goal(p.team)
	var danger := 1.0 - smoothstep(4.0, 9.0, sim.ball_flat().distance_to(goal))
	# Use the athlete's own speed and the chosen difficulty. No score-
	# based boost; both teams receive exactly the same decision rule.
	return lerpf(0.85, maxf(0.85, float(sim.level(p.team)["pace"])), danger)


static func street_mark_spacing(sim: MatchSim, team: int) -> float:
	# Deep defending needs a compact second lane, not a marker pushed
	# several metres away from a potential receiver by rigid spacing.
	return lerpf(1.65, 2.5, smoothstep(3.5, 8.0, sim.ball_flat().distance_to(sim.own_goal(team))))


static func separate_from_cover(sim: MatchSim, p: SimPlayer, desired: Vector2, cover_spot: Vector2, spacing: float = -1.0) -> Vector2:
	var street := sim.field_type == C.FIELD_STREET
	var minimum := spacing if spacing > 0.0 else (2.5 if street else 2.8)
	if desired.distance_to(cover_spot) >= minimum:
		return desired
	var preferred_side := signf(desired.y - cover_spot.y)
	if is_zero_approx(preferred_side):
		preferred_side = -1.0 if p.slot % 2 == 0 else 1.0
	var best := desired
	var cost := INF
	for side: float in [preferred_side, -preferred_side]:
		for depth: float in [0.0, minimum * 0.65, minimum]:
			var lateral := sqrt(maxf(0.0, minimum * minimum - depth * depth)) + 0.12
			var candidate := cover_spot + Vector2(-sim.attack_dir(p.team) * depth, side * lateral)
			candidate = TeamAI._street_position(sim, candidate) if street else TeamAI.court_position(sim, candidate)
			if candidate.distance_to(cover_spot) < minimum - 0.02:
				continue
			var value := candidate.distance_to(desired) + (0.15 if side != preferred_side else 0.0)
			if value < cost:
				cost = value
				best = candidate
	return best


# The regular formation still supplies the reference zone. Only voluntary
# attacking/wing movement receives a temporary recovery adjustment; never
# override the presser, the cover assignment or the actual marking target.
static func recovery_zone(sim: MatchSim, p: SimPlayer, zone: Vector2, min_depth: float) -> Vector2:
	var order := sim.individual_order(p)
	if order not in [IndividualTactics.ADVANCE, IndividualTactics.WIDE] or not sim.recovering_shape(p.team):
		return zone
	var direction := sim.attack_dir(p.team)
	var ball_depth := sim.ball_flat().x * direction
	var depth := zone.x * direction
	var floor_depth := minf(depth, min_depth * sim.half_length())
	var target_depth := maxf(floor_depth, minf(depth - 1.2, ball_depth - 1.25))
	# Preserve the formation's lateral distinction; compact instead of
	# bringing every athlete into the same central lane.
	var width_scale := 0.78 if order == IndividualTactics.WIDE else 0.90
	return TeamAI.court_position(sim, Vector2(target_depth * direction, zone.y * width_scale))


static func cover_cost(sim: MatchSim, p: SimPlayer, spot: Vector2) -> float:
	var travel := p.pos.distance_to(spot) / maxf(p.max_speed(), 0.1)
	var forward := maxf(0.0, (p.pos.x - sim.ball_flat().x) * sim.attack_dir(p.team))
	var role_cost := 0.38 if p.role == "FWD" and sim.field_type == C.FIELD_COURT else 0.0
	var preference := 0.0
	# A holder already on the defensive side can take a near-tied cover
	# assignment. Do not reward a distant holder or override interception.
	if sim.individual_order(p) == IndividualTactics.HOLD and sim.recovering_shape(p.team) and forward <= 0.001:
		preference = 0.24
	return travel + forward * 0.09 + role_cost - preference


static func choose_cover(sim: MatchSim, team: int, order: Array, presser_id: int, previous: int) -> int:
	var selected := -1
	var best := INF
	var previous_cost := INF
	for id in order:
		var p := sim.players[int(id)] as SimPlayer
		if p.team != team or p.index == presser_id or p.human >= 0 or not p.can_act() or p.is_gk():
			continue
		var spot := TeamAI.defensive_cover_spot(sim, p)
		var cost := cover_cost(sim, p, spot)
		if p.index == previous:
			previous_cost = cost
		if cost < best or (is_equal_approx(cost, best) and p.index < selected):
			best = cost
			selected = p.index
	if selected >= 0 and previous_cost <= best + COVER_MARGIN:
		return previous
	return selected


static func projected_rival(sim: MatchSim, rival: SimPlayer) -> Vector2:
	var future := rival.pos + (rival.vel * 0.23).limit_length(1.35)
	return TeamAI._street_position(sim, future) if sim.field_type == C.FIELD_STREET else TeamAI.court_position(sim, future)


static func mark_spot(sim: MatchSim, p: SimPlayer, rival: SimPlayer) -> Vector2:
	var street := sim.field_type == C.FIELD_STREET
	var future := projected_rival(sim, rival)
	var goal := sim.own_goal(p.team)
	var toward := goal - future
	var depth := minf(1.25 if street else 1.60, toward.length() * 0.70)
	var target := future + toward.normalized() * depth
	var incoming := sim.ball_flat() - future
	if incoming.length_squared() > 0.01:
		var across := toward.normalized().orthogonal()
		target += across * clampf(incoming.normalized().dot(across) * 0.42, -0.42, 0.42)
	if (target.x - rival.pos.x) * sim.attack_dir(p.team) > 0.0:
		target.x = rival.pos.x
	return TeamAI._street_position(sim, target) if street else TeamAI.court_position(sim, target)


static func threat(sim: MatchSim, team: int, rival: SimPlayer) -> float:
	var goal := sim.own_goal(team)
	var future := projected_rival(sim, rival)
	var danger := 1.0 - clampf(future.distance_to(goal) / (sim.half_length() * 2.0), 0.0, 1.0)
	var lane := sim.lane_open(sim.ball_flat(), future, rival.team)
	var run := clampf(-rival.vel.x * sim.attack_dir(team) / maxf(rival.max_speed(), 0.1), 0.0, 1.0)
	return danger * 2.6 + clampf(lane, 0.0, 4.0) * 0.25 + run * 0.55


static func court_marks(sim: MatchSim, team: int, anchor: int, previous: Dictionary) -> Dictionary:
	var pairs: Array[Dictionary] = []
	var opponents := sim.team_players(1 - team, true)
	var danger := {}
	for obj in opponents:
		var rival := obj as SimPlayer
		if rival.can_act() and rival.index != anchor:
			danger[rival.index] = threat(sim, team, rival)
	for obj in sim.team_players(team, true):
		var p := obj as SimPlayer
		if p.human >= 0 or not p.can_act() or p.index == sim.presser[team] or p.index == sim.cover[team]:
			continue
		var zone := TeamAI.defend_spot(sim, p, false)
		for rival_obj in opponents:
			var rival := rival_obj as SimPlayer
			if not danger.has(rival.index):
				continue
			var distance := projected_rival(sim, rival).distance_to(zone)
			if distance > 8.0:
				continue
			var value := float(danger[rival.index]) - distance * 0.85 - p.pos.distance_to(rival.pos) * 0.16
			if int(previous.get(p.index, -1)) == rival.index:
				value += MARK_MEMORY
			pairs.append({"defender": p.index, "rival": rival.index, "value": value})
	# Rank pair opportunities globally before assigning. Roster order
	# does not give the first defender priority over a better candidate.
	pairs.sort_custom(func(a, b):
		if not is_equal_approx(float(a["value"]), float(b["value"])):
			return float(a["value"]) > float(b["value"])
		if int(a["defender"]) != int(b["defender"]):
			return int(a["defender"]) < int(b["defender"])
		return int(a["rival"]) < int(b["rival"]))
	var result := {}
	var claimed := {}
	for pair in pairs:
		var id := int(pair["defender"])
		var rival_id := int(pair["rival"])
		if result.has(id) or claimed.has(rival_id):
			continue
		claimed[rival_id] = true
		var p := sim.players[id] as SimPlayer
		var rival := sim.players[rival_id] as SimPlayer
		result[id] = {"rival": rival_id, "spot": mark_spot(sim, p, rival)}
	return result


static func counter_bonus(gain: float, lane: float, space: float, field: int) -> float:
	var minimum := 1.8 if field == C.FIELD_STREET else 3.0
	if gain < minimum or lane < 1.4 or space < 1.2:
		return 0.0
	# Reward forward lanes only when genuinely open. The backwards
	# support remains available in the existing support planner.
	return minf(2.0, 0.40 + gain * 0.18)
