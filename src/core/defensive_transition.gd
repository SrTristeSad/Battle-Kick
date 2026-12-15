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


static func cover_cost(sim: MatchSim, p: SimPlayer, spot: Vector2) -> float:
	var travel := p.pos.distance_to(spot) / maxf(p.max_speed(), 0.1)
	var forward := maxf(0.0, (p.pos.x - sim.ball_flat().x) * sim.attack_dir(p.team))
	var role_cost := 0.38 if p.role == "FWD" and sim.field_type == C.FIELD_COURT else 0.0
	return travel + forward * 0.09 + role_cost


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
