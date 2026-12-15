class_name OffensiveCombination
extends RefCounted
## A single give-and-go opportunity after an actual ground-pass reception.
## Ordinary movement, passing, accuracy and player control remain intact.

const WINDOW := 1.8
const MIN_RUN := 1.35
const MIN_LANE := 1.35
const MIN_SPACE := 1.2


static func enabled(sim: MatchSim) -> bool:
	return not sim.humans.is_empty() and not sim.practice and not sim.penalty_lock and sim.phase == C.PH_PLAY


static func eligible_runner(p: SimPlayer) -> bool:
	return p.active and p.human < 0 and not p.is_gk() and (p.state == C.ST_RUN or (p.state == C.ST_KICK and p.kick_t <= 0.0))


static func choose_run(sim: MatchSim, runner: SimPlayer, receiver: SimPlayer) -> Dictionary:
	if not enabled(sim) or not eligible_runner(runner) or runner.team != receiver.team or runner.index == receiver.index or not receiver.can_act() or receiver.is_gk():
		return {}
	var street := sim.field_type == C.FIELD_STREET
	var direction := sim.attack_dir(receiver.team)
	var depths := [2.0, 3.4] if street else [3.0, 4.8]
	var widths := [-2.1, 0.0, 2.1] if street else [-3.5, 0.0, 3.5]
	var max_travel := runner.max_speed() * (WINDOW - (C.KICK_RECOVERY_TIME if runner.state == C.ST_KICK else 0.0)) * 0.88
	var best := -INF
	var result := {}
	for depth: float in depths:
		for width: float in widths:
			var raw := receiver.pos + Vector2(direction * depth, width)
			var spot := TeamAI._street_position(sim, raw) if street else TeamAI.court_position(sim, raw)
			var gain := (spot.x - receiver.pos.x) * direction
			var travel := runner.pos.distance_to(spot)
			if gain < MIN_RUN or travel > max_travel or (spot.x - runner.pos.x) * direction < MIN_RUN:
				continue
			var lane := TeamAI.live_lane(sim, receiver.pos, spot, receiver.team)
			var space := TeamAI.receiving_space(sim, spot, receiver.team)
			if lane < MIN_LANE or space < MIN_SPACE or TeamAI.live_lane(sim, runner.pos, spot, runner.team) < 0.72:
				continue
			var crowd := 0.0
			for obj in sim.team_players(runner.team, true):
				var mate := obj as SimPlayer
				if mate.index != runner.index and mate.index != receiver.index:
					crowd += maxf(0.0, 2.0 - mate.pos.distance_to(spot))
			if crowd > 1.1:
				continue
			var score := lane * 1.5 + space * 0.8 + gain * 0.32 - travel * 0.36 - crowd
			if score > best:
				best = score
				result = {"spot": spot, "score": score}
	return result


static func return_bonus(sim: MatchSim, receiver: SimPlayer, mate: SimPlayer, gain: float, lane: float, space: float) -> float:
	if not sim.attack_run_active(mate.index) or sim.combination_receiver != receiver.index:
		return 0.0
	if gain < MIN_RUN or lane < MIN_LANE or space < MIN_SPACE:
		return 0.0
	# A real run must have begun; merely planning a spot is not a reason
	# to ping the ball back to the original passer.
	var advanced := (mate.pos.x - sim.combination_origin.x) * sim.attack_dir(mate.team)
	return 2.6 if advanced >= 0.75 else 0.0


static func support_adjustment(sim: MatchSim, p: SimPlayer, carrier: SimPlayer, spot: Vector2, static_lane: float) -> float:
	if not enabled(sim):
		return 0.0
	# Prefer lanes that remain open under nearby defenders' current
	# movement. Discourage occupying a manual teammate's space.
	var predicted := TeamAI.live_lane(sim, carrier.pos, spot, p.team)
	var adjustment := (predicted - static_lane) * 0.65
	for obj in sim.team_players(p.team, true):
		var mate := obj as SimPlayer
		if mate.index != p.index and mate.index != carrier.index and (mate.human >= 0 or not mate.can_act()):
			adjustment -= maxf(0.0, 2.6 - mate.pos.distance_to(spot)) * 0.9
	return adjustment


# Short-horizon support planning: predict the carrier only while the ball
# is actually controlled, not during a pass to that player.
static func support_origin(sim: MatchSim, carrier: SimPlayer) -> Vector2:
	if not enabled(sim) or sim.ball.owner != carrier.index:
		return carrier.pos
	var limit := 0.85 if sim.field_type == C.FIELD_STREET else 1.45
	var future := carrier.pos + (carrier.vel * 0.30).limit_length(limit)
	return TeamAI._street_position(sim, future) if sim.field_type == C.FIELD_STREET else TeamAI.court_position(sim, future)


static func future_space(sim: MatchSim, p: SimPlayer, spot: Vector2) -> float:
	var horizon := clampf(p.pos.distance_to(spot) / maxf(p.max_speed(), 0.1), 0.15, 0.65)
	var space := 4.0
	for obj in sim.team_players(1 - p.team, true):
		var rival := obj as SimPlayer
		if rival.can_act():
			var future := rival.pos + (rival.vel * horizon).limit_length(2.0)
			space = minf(space, future.distance_to(spot))
	return space


static func movement_bonus(sim: MatchSim, p: SimPlayer, carrier: SimPlayer, spot: Vector2, ahead: bool) -> float:
	if not enabled(sim) or sim.ball.owner != carrier.index:
		return 0.0
	var lane := TeamAI.live_lane(sim, carrier.pos, spot, p.team)
	var future := future_space(sim, p, spot)
	var score := (future - TeamAI.receiving_space(sim, spot, p.team)) * 0.85
	var gain := (spot.x - carrier.pos.x) * sim.attack_dir(p.team)
	if ahead and gain > 1.5 and lane >= 1.35 and future >= 1.4:
		# Reward a reachable overlap, not simply the deepest destination.
		var travel := p.pos.distance_to(spot)
		if travel <= p.max_speed() * 1.25 and TeamAI.live_lane(sim, p.pos, spot, p.team) >= 0.8:
			score += 0.65 + clampf(gain * 0.12, 0.0, 0.7)
			var move := (spot - p.pos).normalized()
			score += maxf(0.0, p.vel.dot(move)) * 0.08
	return score


static func support_pace(sim: MatchSim, p: SimPlayer, carrier: SimPlayer, spot: Vector2) -> float:
	if not enabled(sim) or sim.ball.owner != carrier.index:
		return 0.8
	var gain := (spot.x - carrier.pos.x) * sim.attack_dir(p.team)
	if gain <= 1.5 or (spot.x - p.pos.x) * sim.attack_dir(p.team) < 0.75 or p.pos.distance_to(spot) < 1.0:
		return 0.8
	if TeamAI.live_lane(sim, carrier.pos, spot, p.team) < 1.35 or future_space(sim, p, spot) < 1.4 or TeamAI.live_lane(sim, p.pos, spot, p.team) < 0.8:
		return 0.8
	return 1.0 if sim.counterattacking(p.team) else 0.95


# A coordinated AI runner brakes at its support destination. Do not lead a
# moving recipient beyond that spot, or constrain a manually steered athlete.
static func limit_receiver_lead(sim: MatchSim, receiver: SimPlayer, aim: Vector2) -> Vector2:
	if not enabled(sim) or receiver.human >= 0:
		return aim
	var targets := sim.street_support_targets if sim.field_type == C.FIELD_STREET else sim.court_support_targets
	if not targets.has(receiver.index) and not sim.attack_run_active(receiver.index):
		return aim
	var destination: Vector2 = sim.combination_spot if sim.attack_run_active(receiver.index) else targets[receiver.index]
	var remaining := destination - receiver.pos
	var lead := aim - receiver.pos
	if remaining.length() < 0.25:
		return receiver.pos
	if lead.length_squared() < 0.001 or remaining.normalized().dot(lead.normalized()) < 0.75:
		return aim
	return receiver.pos + lead.limit_length(remaining.length())
