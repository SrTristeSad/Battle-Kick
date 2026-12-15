class_name OffensiveCombination
extends RefCounted
## A single give-and-go opportunity after an actual ground-pass reception.
## Ordinary movement, passing, accuracy and player control remain intact.

const WINDOW := 1.8
const MIN_RUN := 1.35
const MIN_LANE := 1.35
const MIN_SPACE := 1.2
const RUN_RECHECK := 0.18
const MIN_REPLAN_TIME := 0.55


static func enabled(sim: MatchSim) -> bool:
	return not sim.humans.is_empty() and not sim.practice and not sim.penalty_lock and sim.phase == C.PH_PLAY


static func eligible_runner(p: SimPlayer) -> bool:
	return p.active and p.human < 0 and not p.is_gk() and (p.state == C.ST_RUN or (p.state == C.ST_KICK and p.kick_t <= 0.0))


static func rear_cover_available(sim: MatchSim, runner: SimPlayer, receiver: SimPlayer) -> bool:
	# A holding player should not voluntarily leave the last outfield
	# cover. A keeper is not a substitute for that cover. The receiver
	# has the ball and the runner is about to move, so exclude both.
	var direction := sim.attack_dir(runner.team)
	for obj in sim.team_players(runner.team, true):
		var mate := obj as SimPlayer
		if mate.index == runner.index or mate.index == receiver.index or not mate.can_act():
			continue
		if (receiver.pos.x - mate.pos.x) * direction >= 1.5 and absf(mate.pos.y) <= sim.half_width() * 0.85:
			return true
	return false


static func choose_run(sim: MatchSim, runner: SimPlayer, receiver: SimPlayer, remaining: float = WINDOW) -> Dictionary:
	if not enabled(sim) or not eligible_runner(runner) or runner.team != receiver.team or runner.index == receiver.index or not receiver.can_act() or receiver.is_gk():
		return {}
	var street := sim.field_type == C.FIELD_STREET
	var direction := sim.attack_dir(receiver.team)
	var order := sim.individual_order(runner)
	if order == IndividualTactics.HOLD and not rear_cover_available(sim, runner, receiver):
		return {}
	var wing := 0.0
	if order == IndividualTactics.WIDE:
		wing = IndividualTactics.wing_direction(float(sim.formation_slot(runner)[2]), runner.slot)
	var depths := [2.0, 3.4] if street else [3.0, 4.8]
	var widths := [-2.1, 0.0, 2.1] if street else [-3.5, 0.0, 3.5]
	var max_travel := runner.max_speed() * maxf(0.0, minf(remaining, WINDOW) - (C.KICK_RECOVERY_TIME if runner.state == C.ST_KICK else 0.0)) * 0.88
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
			var space := minf(TeamAI.receiving_space(sim, spot, receiver.team), future_space(sim, runner, spot))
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
			score += IndividualTactics.combination_bias(order, gain, spot.y - receiver.pos.y, wing)
			if score > best:
				best = score
				result = {"spot": spot, "score": score}
	return result


# Reconsider a lane when it actually closes, not on every small movement.
# The caller has a fixed time budget and a single permitted redirection.
static func run_obstructed(sim: MatchSim, runner: SimPlayer, receiver: SimPlayer, spot: Vector2) -> bool:
	if sim.individual_order(runner) == IndividualTactics.HOLD and not rear_cover_available(sim, runner, receiver):
		return true
	return (spot.x - receiver.pos.x) * sim.attack_dir(runner.team) < 0.5 or minf(TeamAI.receiving_space(sim, spot, runner.team), future_space(sim, runner, spot)) < 0.9 or TeamAI.live_lane(sim, receiver.pos, spot, runner.team) < 0.9


static func support_lanes(sim: MatchSim, carrier: SimPlayer, origin: Vector2, ahead: bool) -> Array[float]:
	var lanes: Array[float] = []
	var street := sim.field_type == C.FIELD_STREET
	if street:
		lanes.assign([-2.4, 0.0, 2.4])
	else:
		lanes.assign([-5.0, 0.0, 5.0])
	# Wide attacks need a central and far-side option, not only offsets
	# around the carrier's own flank. Keep the existing safe back outlet.
	if ahead and enabled(sim) and sim.ball.owner == carrier.index and AerialPlay.wide_origin(sim, carrier):
		var far := -signf(carrier.pos.y) * (1.35 if street else 3.0)
		for target_y: float in [0.0, far]:
			var offset := target_y - origin.y
			var duplicate := false
			for lane in lanes:
				if absf(lane - offset) < 0.1:
					duplicate = true
					break
			if not duplicate:
				lanes.append(offset)
	return lanes


static func cross_support_bonus(sim: MatchSim, runner: SimPlayer, carrier: SimPlayer, spot: Vector2, ahead: bool) -> float:
	if not ahead or not enabled(sim) or sim.ball.owner != carrier.index or not AerialPlay.wide_origin(sim, carrier):
		return 0.0
	var street := sim.field_type == C.FIELD_STREET
	var distance := carrier.pos.distance_to(spot)
	if distance < (3.0 if street else 4.5) or distance > (13.0 if street else 19.0):
		return 0.0
	if absf(spot.y) > absf(carrier.pos.y) - 1.0 or spot.distance_to(sim.goal_pos(carrier.team)) > (9.0 if street else 12.0):
		return 0.0
	if runner.pos.distance_to(spot) > runner.max_speed() * 1.6:
		return 0.0
	var flight := clampf(distance / C.LOB_SPEED_H, 0.75, 1.6)
	var space := minf(TeamAI.receiving_space(sim, spot, runner.team), AerialPlay.arrival_space(sim, runner.team, spot, flight))
	if space < 1.35:
		return 0.0
	return 0.75 + minf(space, 3.0) * 0.30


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
