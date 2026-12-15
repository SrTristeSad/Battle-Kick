class_name TeamAI
extends RefCounted
## Outfield decision making for players without a human controller.
## Team shape: a block that slides with the ball, roles keep their lanes and depth,
## one player presses, one covers, the rest hold zones and mark runners inside them.

const SPACING := 8.0         # wanted distance between team-mates in the shape


static func think(sim: MatchSim, p: SimPlayer, dt: float) -> void:
	if not p.can_act():
		return
	var lvl := sim.level(p.team)
	p.think_t -= dt
	var owner := sim.ball.owner
	if owner == p.index:
		_carrier(sim, p, dt, lvl)
		return
	p.ai_run_dir = Vector2.ZERO
	if not sim.humans.is_empty() and not sim.practice:
		# A lost ball cancels an AI dribble; human input remains independent.
		p.cancel_skill()
	var team_has := owner >= 0 and (sim.players[owner] as SimPlayer).team == p.team
	var opp_has := owner >= 0 and not team_has
	var bf := sim.ball_flat()
	var target: Vector2
	var mul := 0.8
	var spread := true
	var is_presser: bool = sim.presser[p.team] == p.index
	var is_cover: bool = sim.cover[p.team] == p.index
	var coordinated := DefensiveTransition.enabled(sim)
	var pass_receiver := DefensiveTransition.live_pass_receiver(sim) if coordinated else sim.pass_target
	var incoming_team_pass := owner < 0 and pass_receiver >= 0 and (sim.players[pass_receiver] as SimPlayer).team == p.team
	if sim.street_combat and is_presser and not team_has and not incoming_team_pass:
		if street_press(sim, p):
			return
	if team_has:
		target = attack_spot(sim, p)
		if sim.attack_run_active(p.index):
			target = sim.combination_spot
			mul = 0.95
			spread = false
		elif sim.street_support_targets.has(p.index) or sim.court_support_targets.has(p.index):
			spread = false
			mul = OffensiveCombination.support_pace(sim, p, sim.players[owner] as SimPlayer, target)
	elif incoming_team_pass and pass_receiver == p.index:
		target = sim.intercept_point(p)
		mul = 1.0
		spread = false
		_maybe_first_time(sim, p, lvl)
	elif incoming_team_pass:
		# a team-mate is about to receive: keep the shape instead of running at the ball
		target = attack_spot(sim, p)
		if sim.street_support_targets.has(p.index) or sim.court_support_targets.has(p.index):
			spread = false
	elif is_presser:
		target = DefensiveTransition.press_spot(sim, p) if coordinated else sim.intercept_point(p)
		mul = float(lvl["pace"])
		spread = false
		if opp_has:
			var c := sim.players[owner] as SimPlayer
			var d := p.pos.distance_to(c.pos)
			var from_behind := (c.pos - p.pos).dot(c.facing) > 0.2
			var aim := c.pos + c.vel * 0.15
			if DefensiveTransition.enabled(sim):
				aim = bf + (c.vel * 0.12).limit_length(0.75)
			var delta := aim - p.pos
			var exposed := not DefensiveTransition.enabled(sim) or (delta.length() <= 2.0 and (not sim.fouls_on or not from_behind))
			if exposed and d < 1.8 and d > 0.7 and p.facing.dot((c.pos - p.pos).normalized()) > 0.6 and (not from_behind or sim.rng.randf() < 0.03):
				if sim.rng.randf() < float(lvl["tackle"]) * dt:
					sim.start_slide(p, delta)
					return
	elif is_cover and (coordinated or p.pos.distance_to(bf) < 18.0):
		# cover: goal-side of the ball, 5 m behind the presser, on the inside lane
		var g := sim.own_goal(p.team)
		target = bf + (g - bf).normalized() * minf(5.0, bf.distance_to(g) * 0.45)
		target.y = lerpf(target.y, 0.0, 0.25)
		mul = 0.85
		if sim.field_type == C.FIELD_STREET:
			target = street_cover_spot(sim, p)
			if coordinated:
				mul = DefensiveTransition.street_cover_pace(sim, p)
			spread = false
		elif coordinated:
			target = defensive_cover_spot(sim, p)
			spread = false
	else:
		# Unassigned interactive defenders hold their zone rather than
		# independently marking a rival already assigned to a teammate.
		target = defend_spot(sim, p, not DefensiveTransition.enabled(sim))
		if sim.field_type == C.FIELD_STREET:
			target = street_mark_spot(sim, p)
			spread = false
		elif sim.court_mark_targets.has(p.index):
			target = sim.court_mark_targets[p.index]
			if DefensiveTransition.enabled(sim) and sim.court_mark_assignments.has(p.index):
				var rival := sim.players[int(sim.court_mark_assignments[p.index])] as SimPlayer
				if rival.can_act() and rival.index != owner:
					target = DefensiveTransition.mark_spot(sim, p, rival)
					if sim.cover[p.team] >= 0:
						target = DefensiveTransition.separate_from_cover(sim, p, target, defensive_cover_spot(sim, p))
			spread = false
	if not team_has and not incoming_team_pass and not is_presser and sim.recovering_shape(p.team):
		mul = maxf(mul, 0.92)
	if spread:
		target = _spread(sim, p, target)
	# aerial chance: high loose ball dropping near this player
	if coordinated and is_presser and not incoming_team_pass and sim.rebound_active(p.team):
		var rebound := FinishingPlay.rebound_contact(sim, p)
		if not rebound.is_empty():
			p.buffer(C.ACT_SHOOT, Vector2.ZERO, sim.touch_id)
			p.buf_t = minf(p.buf_t, sim.rebound_remaining)
	var aerial_responsible := not coordinated or (p.index == pass_receiver if incoming_team_pass else is_presser)
	if owner < 0 and sim.ball.pos.y > 0.7 and p.buf_action == C.ACT_NONE and aerial_responsible:
		var d2 := p.pos.distance_to(bf)
		if d2 < 2.2 and sim.ball.vel.y < 1.0 and sim.rng.randf() < 0.08:
			var near_goal := p.pos.distance_to(sim.goal_pos(p.team)) < 14.0
			var near_own := p.pos.distance_to(sim.own_goal(p.team)) < 12.0
			if near_goal or near_own:
				p.buffer(C.ACT_AERIAL, Vector2.ZERO, sim.touch_id if coordinated else -1)
	_move_to(p, target, dt, mul * (0.55 if sim.street_combat and p.blocking else 1.0))


# Street tactics are layered on top of the original formation AI.
# Only the assigned presser attacks; the rest of the team keeps its shape.
static func should_block(sim: MatchSim, p: SimPlayer) -> bool:
	if not sim.street_combat or sim.penalty_lock or not p.active or p.state != C.ST_RUN or p.is_gk():
		return false
	if sim.ball.owner != p.index and p.pos.distance_to(sim.ball_flat()) > 3.0:
		p.ai_guard_until_tick = -1
		return false
	var threshold := float(CombatPolicy.profile(sim, p)["guard_threshold"]) if CombatPolicy.interactive(sim) else C.AI_COMBAT_GUARD_RESISTANCE
	var threatened := false
	if p.resistance > threshold and sim.tick_n >= p.ai_guard_until_tick:
		return false
	for obj in sim.players:
		var rival := obj as SimPlayer
		if rival.team == p.team or not rival.active or rival.state != C.ST_RUN:
			continue
		if rival.resistance < C.COMBAT_COST:
			continue
		var delta := rival.pos - p.pos
		var dist := delta.length()
		if dist <= 0.001 or dist > C.COMBAT_REACH:
			continue
		var dir := delta / dist
		if p.facing.dot(dir) > 0.25 and rival.facing.dot(-dir) > 0.25 and rival.combat_cd <= 0.12:
			threatened = true
			break
	return CombatPolicy.guard(sim, p, threatened)


static func street_press(sim: MatchSim, p: SimPlayer) -> bool:
	# Returns true only when the player actually attacks; buffs preserve movement.
	if not sim.street_combat or sim.penalty_lock or p.human >= 0 or p.is_gk() or not p.can_act():
		return false
	if sim.presser[p.team] != p.index or sim.possession_team() == p.team or p.blocking:
		return false
	var distance := p.pos.distance_to(sim.ball_flat())
	if p.power_kind == C.POWER_SPEED and distance > C.AI_SPEED_CHASE_MIN and distance < C.AI_SPEED_CHASE_MAX and CombatPolicy.power_ready(sim, p):
		if CombatPolicy.useful_speed_chase(sim, p, distance):
			CombatPolicy.try_power(sim, p)
	if sim.ball.owner < 0:
		return false
	var carrier := sim.players[sim.ball.owner] as SimPlayer
	var reserve := float(CombatPolicy.profile(sim, p)["reserve"]) if CombatPolicy.interactive(sim) else C.AI_COMBAT_MIN_RESISTANCE
	if carrier.team == p.team or carrier.combat_protected() or p.resistance < reserve:
		return false
	var delta := carrier.pos - p.pos
	var d := delta.length()
	if d > C.AI_COMBAT_ATTACK_DIST or d < 0.001 or p.facing.dot(delta / d) < 0.6:
		return false
	# A blocked opponent is better tackled or contained than repeatedly punched.
	if carrier.blocking and carrier.facing.dot(-delta / d) > 0.0:
		return false
	if p.combat_cd > 0.0:
		return false
	if not CombatPolicy.read_attack(sim, p, carrier.index) or not CombatPolicy.attack_ready(sim, p):
		return false
	if p.power_kind == C.POWER_STRENGTH and carrier.resistance > C.COMBAT_HIT:
		CombatPolicy.try_power(sim, p)
	var potential := C.COMBAT_HIT
	if p.power_kind == C.POWER_STRENGTH and p.power_t > 0.0:
		potential *= p.strength_multiplier()
	# Prefer a finishing hit, an empowered hit, or stopping a dangerous attack.
	var danger := carrier.pos.distance_to(sim.own_goal(p.team)) < (7.5 if sim.field_type == C.FIELD_STREET else 12.0)
	if carrier.resistance <= potential or potential > C.COMBAT_HIT or danger:
		return CombatPolicy.try_attack(sim, p, carrier.index)
	return false


static func street_carrier_power(sim: MatchSim, p: SimPlayer, dist_goal: float, pressure: float) -> bool:
	# A fire shot consumes the ball action. Speed just assists the normal dribble.
	if not sim.street_combat or p.human >= 0 or p.is_gk() or sim.ball.owner != p.index or p.blocking:
		return false
	if p.power_kind == C.POWER_FIRE and dist_goal < (12.0 if sim.field_type == C.FIELD_STREET else C.AI_FIRE_SHOT_RANGE) and (absf(p.pos.y) < 7.0 or dist_goal < 8.0):
		if not CombatPolicy.power_ready(sim, p):
			return false
		if CombatPolicy.interactive(sim):
			var shot := individual_shot_option(sim, p)
			if float(shot["lane"]) < float(CombatPolicy.profile(sim, p)["fire_lane"]):
				return false
			return CombatPolicy.try_power(sim, p, float(shot["aim"]))
		return CombatPolicy.try_power(sim, p)
	if p.power_kind == C.POWER_SPEED and dist_goal > 9.0 and pressure >= 2.5 and CombatPolicy.power_ready(sim, p):
		if CombatPolicy.useful_speed_dribble(sim, p):
			CombatPolicy.try_power(sim, p)
	return false


static func _move_to(p: SimPlayer, target: Vector2, dt: float, mul: float) -> void:
	var to := target - p.pos
	var l := to.length()
	var desired := Vector2.ZERO
	if l > 0.35:
		desired = to / l * minf(l * 2.5, p.max_speed() * mul)
	p.steer(desired, dt)


static func _maybe_first_time(sim: MatchSim, p: SimPlayer, lvl: Dictionary) -> void:
	if p.buf_action != C.ACT_NONE:
		return
	if sim.is_cross_for(p):
		# Buffer a real header/volley only within the existing input window.
		# A low or unreachable cross remains an ordinary receiving chance.
		if AerialPlay.can_buffer(sim, p) and p.pos.distance_to(sim.goal_pos(p.team)) < (9.0 if sim.field_type == C.FIELD_STREET else 12.0):
			p.buffer(C.ACT_AERIAL, Vector2.ZERO, sim.touch_id if OffensiveCombination.enabled(sim) else -1)
		return
	var dg := p.pos.distance_to(sim.goal_pos(p.team))
	var db := p.pos.distance_to(sim.ball_flat())
	if dg < 11.0 and db < 4.0 and sim.rng.randf() < float(lvl["onetouch"]) * 0.2:
		p.buffer(C.ACT_SHOOT, Vector2.ZERO, sim.touch_id if OffensiveCombination.enabled(sim) else -1)


static func _spread(sim: MatchSim, p: SimPlayer, spot: Vector2) -> Vector2:
	## Pushes a shape position away from team-mates so the team never bunches.
	var push := Vector2.ZERO
	var spacing := 3.2 if sim.field_type == C.FIELD_STREET else SPACING
	for so in sim.team_players(p.team, true):
		var q := so as SimPlayer
		if q.index == p.index:
			continue
		var d := spot - q.pos
		var l := d.length()
		if l < spacing and l > 0.01:
			push += d / l * (spacing - l) * 0.8
	spot += push
	spot.x = clampf(spot.x, -sim.half_length() + 1.0, sim.half_length() - 1.0)
	spot.y = clampf(spot.y, -sim.half_width() + 1.0, sim.half_width() - 1.0)
	return spot


static func _depth_limits(role: String, attacking: bool) -> Vector2:
	if attacking:
		match role:
			"DEF":
				return Vector2(-0.82, 0.2)
			"MID":
				return Vector2(-0.45, 0.6)
			_:
				return Vector2(0.15, 0.82)
	match role:
		"DEF":
			return Vector2(-0.9, -0.1)
		"MID":
			return Vector2(-0.78, 0.3)
		_:
			return Vector2(-0.35, 0.55)


static func attack_spot(sim: MatchSim, p: SimPlayer) -> Vector2:
	if sim.attack_run_active(p.index):
		return sim.combination_spot
	if sim.field_type == C.FIELD_STREET and sim.street_support_targets.has(p.index):
		return sim.street_support_targets[p.index]
	if sim.field_type == C.FIELD_COURT and sim.court_support_targets.has(p.index):
		return sim.court_support_targets[p.index]
	var s: Array = sim.formation_slot(p)
	var role: String = s[0]
	var dirx := sim.attack_dir(p.team)
	var bf := sim.ball_flat()
	var ball_d := bf.x * dirx / sim.half_length()
	var lim := _depth_limits(role, true)
	var style := sim.club_style(p.team)
	var order := sim.individual_order(p)
	var x_rel := clampf(float(s[1]) * 0.5 + ball_d * 0.55 + 0.22 + ClubTactics.attack_depth(style, role, sim.counterattacking(p.team)) + IndividualTactics.attack_depth(order), lim.x, lim.y)
	# width: stretch the pitch when we have the ball
	var w: float = float(s[2])
	var z := w * sim.half_width() * 0.8
	if role == "FWD":
		z = w * sim.half_width() * 0.6 + bf.y * 0.15 + sin(sim.time_played * 0.6 + p.index) * 1.5
		x_rel += sin(sim.time_played * 0.45 + p.index * 1.7) * 0.06
	if order == IndividualTactics.WIDE:
		z = clampf(z + IndividualTactics.attacking_width(order, w, p.slot), -sim.half_width() + 1.2, sim.half_width() - 1.2)
	var spot := Vector2(dirx * x_rel * sim.half_length(), z)
	# the closest team-mate offers a short, open option to the carrier
	if sim.ball.owner >= 0:
		var c := sim.players[sim.ball.owner] as SimPlayer
		if sim.court_support_targets.is_empty() and _closest_mate(sim, c) == p.index:
			var side := signf(p.pos.y - c.pos.y)
			if side == 0.0:
				side = 1.0
			var support_scale := 0.5 if sim.field_type == C.FIELD_STREET else 1.0
			var a := c.pos + Vector2(dirx * 6.0, side * 6.0) * support_scale
			if sim.lane_open(c.pos, a, p.team) > 1.2:
				spot = a
			else:
				spot = c.pos + Vector2(-dirx * 2.0, side * 6.5) * support_scale
	return spot


# ------------------------------------------------------------------ three-a-side positioning

static func _street_position(sim: MatchSim, at: Vector2) -> Vector2:
	return Vector2(clampf(at.x, -sim.half_length() + 0.9, sim.half_length() - 0.9),
		clampf(at.y, -sim.half_width() + 0.85, sim.half_width() - 0.85))


static func _street_options(sim: MatchSim, anchor: SimPlayer, p: SimPlayer, advance: bool) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	var dirx := sim.attack_dir(p.team)
	var depths: Array = [2.2, 3.6, 5.0] if advance else [-2.0, -3.2, -4.5]
	var origin := OffensiveCombination.support_origin(sim, anchor) if advance else anchor.pos
	for dx: float in depths:
		for lane: float in OffensiveCombination.support_lanes(sim, anchor, origin, advance):
			var spot := _street_position(sim, origin + Vector2(dirx * dx, lane))
			var offset := spot - anchor.pos
			if offset.length() < 1.8:
				continue
			var clear := 3.5
			for obj in sim.team_players(1 - p.team, true):
				var rival := obj as SimPlayer
				if rival.can_act():
					clear = minf(clear, rival.pos.distance_to(spot))
			var lane_open := sim.lane_open(anchor.pos, spot, p.team)
			var score := lane_open * 1.35 + clear * 0.9 - p.pos.distance_to(spot) * 0.22
			score += OffensiveCombination.support_adjustment(sim, p, anchor, spot, lane_open)
			score += OffensiveCombination.movement_bonus(sim, p, anchor, spot, advance)
			score += OffensiveCombination.cross_support_bonus(sim, p, anchor, spot, advance)
			score -= absf(offset.length() - (4.0 if advance else 3.2)) * 0.32
			score += clampf(offset.x * dirx * (1.0 if advance else -1.0), 0.0, 4.0) * 0.24
			if advance and sim.counterattacking(p.team):
				score += DefensiveTransition.counter_bonus(offset.x * dirx, lane_open, clear, C.FIELD_STREET)
			if p.role == "DEF" and not advance:
				score += 0.35
			if p.role == "FWD" and advance:
				score += 0.35
			if sim.street_support_targets.has(p.index):
				var previous: Vector2 = sim.street_support_targets[p.index]
				score -= previous.distance_to(spot) * 0.13
			# A human or unavailable teammate is not moved by this plan.
			for obj in sim.team_players(p.team, true):
				var mate := obj as SimPlayer
				if mate.index != p.index and mate.index != anchor.index and (mate.human >= 0 or not mate.can_act()):
					score -= maxf(0.0, 2.7 - mate.pos.distance_to(spot)) * 2.0
			options.append({"spot": spot, "score": score})
	return options


static func street_support_plan(sim: MatchSim, anchor: SimPlayer) -> Dictionary:
	## One advanced outlet and one safe backwards outlet, evaluated together.
	## Replanning is throttled by MatchSim, keeping the simulation deterministic.
	var mates: Array[SimPlayer] = []
	var manual: SimPlayer = null
	for obj in sim.team_players(anchor.team, true):
		var p := obj as SimPlayer
		if p.index == anchor.index or not p.can_act():
			continue
		if p.human >= 0:
			manual = p
		else:
			mates.append(p)
	if mates.is_empty():
		return {}
	var result := {}
	var best_score := -INF
	if sim.attack_run_active(sim.combination_runner) and sim.combination_receiver == anchor.index:
		var run := sim.players[sim.combination_runner] as SimPlayer
		if mates.has(run):
			result[run.index] = sim.combination_spot
			for p in mates:
				if p.index == run.index:
					continue
				for option in _street_options(sim, anchor, p, false):
					var spot: Vector2 = option["spot"]
					if spot.distance_to(sim.combination_spot) >= 2.5 and (spot.x - anchor.pos.x) * sim.attack_dir(anchor.team) < -0.5 and float(option["score"]) > best_score:
						best_score = float(option["score"])
						result[p.index] = spot
			return result
	if mates.size() == 1:
		var p := mates[0]
		for advance in [true, false]:
			var bias := 0.0
			if manual != null:
				var manual_ahead := (manual.pos.x - anchor.pos.x) * sim.attack_dir(anchor.team) > 0.0
				bias = 2.2 if advance != manual_ahead else 0.0
			for option in _street_options(sim, anchor, p, advance):
				var score := float(option["score"]) + bias
				if score > best_score:
					best_score = score
					result[p.index] = option["spot"]
		return result
	for order in 2:
		var forward := mates[order]
		var outlet := mates[1 - order]
		var ahead := _street_options(sim, anchor, forward, true)
		var behind := _street_options(sim, anchor, outlet, false)
		for a in ahead:
			var ap: Vector2 = a["spot"]
			for b in behind:
				var bp: Vector2 = b["spot"]
				var separation := ap.distance_to(bp)
				if separation < 2.5:
					continue
				var angle := (ap - anchor.pos).normalized().dot((bp - anchor.pos).normalized())
				# Distinct lanes form a triangle rather than lining both outlets up.
				var score := float(a["score"]) + float(b["score"]) - angle * 0.9
				score += minf(absf(ap.y - bp.y), 4.0) * 0.24
				if score > best_score:
					best_score = score
					result = {forward.index: ap, outlet.index: bp}
	return result


static func street_cover_spot(sim: MatchSim, p: SimPlayer) -> Vector2:
	if DefensiveTransition.enabled(sim):
		return defensive_cover_spot(sim, p)
	var ball := sim.ball_flat()
	var goal := sim.own_goal(p.team)
	var to_goal := goal - ball
	var target := ball + to_goal.normalized() * minf(3.1, to_goal.length() * 0.58)
	target.y = lerpf(target.y, 0.0, 0.36)
	# Cover is a field player, never a stationary goalkeeper.
	target.x = clampf(target.x, -sim.half_length() + 1.5, sim.half_length() - 1.5)
	return _street_position(sim, target)


static func street_mark_spot(sim: MatchSim, p: SimPlayer) -> Vector2:
	var ball := sim.ball_flat()
	var goal := sim.own_goal(p.team)
	var cover_spot := street_cover_spot(sim, p)
	var best: SimPlayer = null
	var best_score := -INF
	for obj in sim.team_players(1 - p.team, true):
		var rival := obj as SimPlayer
		if rival.index == sim.ball.owner or not rival.can_act():
			continue
		var danger := -rival.pos.distance_to(goal) * 0.45
		danger += sim.lane_open(ball, rival.pos, rival.team) * 0.8
		danger -= rival.pos.distance_to(p.pos) * 0.2
		if DefensiveTransition.enabled(sim):
			danger += DefensiveTransition.threat(sim, p.team, rival)
		if danger > best_score:
			best_score = danger
			best = rival
	var coordinated := DefensiveTransition.enabled(sim)
	var target := defend_spot(sim, p, not coordinated)
	if best != null:
		target = DefensiveTransition.mark_spot(sim, p, best) if coordinated else best.pos + (goal - best.pos).normalized() * 1.25
		if not coordinated:
			target = target.lerp(cover_spot, 0.12)
	if coordinated:
		target = _street_position(sim, target)
		return DefensiveTransition.separate_from_cover(sim, p, target, cover_spot, DefensiveTransition.street_mark_spacing(sim, p.team)) if sim.cover[p.team] >= 0 else target
	var delta := target - cover_spot
	if delta.length() < 2.5:
		var side := signf(delta.y)
		if side == 0.0:
			side = -1.0 if p.slot % 2 == 0 else 1.0
		var a := _street_position(sim, cover_spot + Vector2(0, side * 2.8))
		var b := _street_position(sim, cover_spot - Vector2(0, side * 2.8))
		target = a if a.distance_to(cover_spot) >= b.distance_to(cover_spot) else b
	return _street_position(sim, target)


static func _closest_mate(sim: MatchSim, c: SimPlayer) -> int:
	var best := -1
	var bd := INF
	for so in sim.team_players(c.team, true):
		var q := so as SimPlayer
		if q.index == c.index or q.human >= 0 or not q.can_act():
			continue
		var d := q.pos.distance_squared_to(c.pos)
		if d < bd:
			bd = d
			best = q.index
	return best


static func defend_spot(sim: MatchSim, p: SimPlayer, mark_runner: bool = true) -> Vector2:
	var s: Array = sim.formation_slot(p)
	var role: String = s[0]
	var dirx := sim.attack_dir(p.team)
	var bf := sim.ball_flat()
	var ball_d := bf.x * dirx / sim.half_length()
	var lim := _depth_limits(role, false)
	var style := sim.club_style(p.team)
	var x_rel := clampf(float(s[1]) * 0.45 + ball_d * 0.5 - 0.15 + ClubTactics.defensive_depth(style) + IndividualTactics.defensive_depth(sim.individual_order(p)), lim.x, lim.y)
	if role != "FWD":
		# stay goal-side of the ball
		x_rel = maxf(minf(x_rel, ball_d - 0.1), lim.x)
	# the block shifts towards the ball side but keeps its width
	var z := float(s[2]) * sim.half_width() * 0.55 * ClubTactics.defensive_width(style) + bf.y * 0.3
	var spot := Vector2(dirx * x_rel * sim.half_length(), z)
	spot = DefensiveTransition.recovery_zone(sim, p, spot, lim.x)
	# The coordinated court planner uses this same zone as its reference.
	if not mark_runner:
		return spot
	# mark a runner inside this zone (not the carrier: the presser has him)
	var best: SimPlayer = null
	var bd := 5.0
	for so in sim.team_players(1 - p.team, true):
		var o := so as SimPlayer
		if o.index == sim.ball.owner or not o.can_act() or o.pos.distance_to(bf) < 5.0:
			continue
		var d := o.pos.distance_to(spot)
		if d < bd:
			bd = d
			best = o
	if best != null:
		var g := sim.own_goal(p.team)
		var mark := best.pos + (g - best.pos).normalized() * 1.6
		spot = spot.lerp(mark, 0.6)
	return spot


static func _carrier(sim: MatchSim, p: SimPlayer, dt: float, lvl: Dictionary) -> void:
	if sim.penalty_lock:
		# penalty: compose, then shoot
		p.steer(Vector2.ZERO, dt)
		if p.think_t <= 0.0:
			sim.shoot(p, Vector2.ZERO, sim.rng.randf_range(0.75, 1.0))
		return
	if not sim.humans.is_empty() and not sim.practice:
		_interactive_carrier(sim, p, dt, lvl)
		return
	var g := sim.goal_pos(p.team)
	var to_goal := g - p.pos
	var dist_goal := to_goal.length()
	var dirx := sim.attack_dir(p.team)
	# dribble direction: to goal, away from opponents and boards
	var dir := to_goal.normalized()
	var pressure := 99.0
	for so in sim.team_players(1 - p.team):
		var o := so as SimPlayer
		var d := o.pos - p.pos
		var l := d.length()
		if l < pressure and d.dot(dir) > -0.5:
			pressure = l
		if l < 4.0 and l > 0.01:
			dir -= d / l * (4.0 - l) * 0.35
	if absf(p.pos.y) > sim.half_width() - 2.0:
		dir.y -= signf(p.pos.y) * 0.6
	if dir.length() < 0.1:
		dir = Vector2(dirx, 0)
	dir = dir.normalized()
	p.steer(dir * p.max_speed() * C.CARRY_SPEED_MUL * float(lvl["pace"]) * (0.55 if sim.street_combat and p.blocking else 1.0), dt)
	if p.think_t > 0.0:
		return
	p.think_t = float(lvl["react"]) * sim.rng.randf_range(0.7, 1.3)
	var rng := sim.rng
	if sim.street_combat and street_carrier_power(sim, p, dist_goal, pressure):
		return
	# shoot
	var shoot_range := 9.5 + p.data.stat("sht") * 0.3
	var angle_ok := absf(p.pos.y) < 8.0 or dist_goal < 9.0
	if sim.field_type == C.FIELD_STREET:
		# Small goal: look for a pass instead of firing from a tight angle.
		shoot_range = 7.5 + p.data.stat("sht") * 0.25
		angle_ok = absf(p.pos.y) < 2.1 or (dist_goal < 5.0 and absf(p.pos.y) < 2.8)
	if dist_goal < shoot_range and angle_ok:
		var want := float(lvl["shoot"]) * (1.3 - dist_goal / shoot_range)
		if pressure < 2.0:
			want += 0.25
		if rng.randf() < want:
			sim.shoot(p, Vector2.ZERO, rng.randf_range(0.7, 1.0))
			return
	# pass: forward and open first, the safe ball under pressure
	var t := sim.choose_pass_target(p, Vector2.ZERO, true)
	if t >= 0:
		var q := sim.players[t] as SimPlayer
		var open := sim.lane_open(p.pos, q.pos, p.team)
		var gain := (q.pos.x - p.pos.x) * dirx
		var wide := absf(p.pos.y) > sim.half_width() * 0.45 and (p.pos.x * dirx) > sim.half_length() * 0.45
		if wide and absf(q.pos.y) < C.goal_half_width(sim.field_type) * 2.0 and (q.pos.x * dirx) > sim.half_length() * 0.5 and rng.randf() < 0.3:
			sim.lob_to(p, q.pos + q.vel * 0.7, t)
			return
		if pressure < 3.0 and rng.randf() < 0.8:
			if open < 0.8 and not q.is_gk() and sim.field_type == C.FIELD_COURT and rng.randf() < 0.4:
				sim.lob_to(p, q.pos, t)
			else:
				sim.pass_to(p, q)
			return
		if gain > 2.0 and open > 1.6 and rng.randf() < 0.55:
			sim.pass_to(p, q)
			return
	# deep in own half under pressure: clear it
	if (p.pos.x * dirx) < -sim.half_length() * 0.6 and pressure < 1.5 and rng.randf() < 0.5:
		sim.lob_to(p, p.pos + Vector2(dirx * 18.0, rng.randf_range(-6.0, 6.0)), -1)


# ------------------------------------------------------------------ coordinated six-a-side play

static func court_position(sim: MatchSim, at: Vector2) -> Vector2:
	return Vector2(clampf(at.x, -sim.half_length() + 1.2, sim.half_length() - 1.2),
		clampf(at.y, -sim.half_width() + 1.2, sim.half_width() - 1.2))


static func _court_outlet(sim: MatchSim, carrier: SimPlayer, mates: Array[SimPlayer], ahead: bool, reserved: Vector2, has_reserved: bool) -> Dictionary:
	var direction := sim.attack_dir(carrier.team)
	var style := sim.club_style(carrier.team)
	var depths := ClubTactics.outlet_depths(style, ahead, sim.counterattacking(carrier.team))
	var origin := OffensiveCombination.support_origin(sim, carrier) if ahead else carrier.pos
	var best := -INF
	var result := {}
	var rivals := sim.team_players(1 - carrier.team)
	for p in mates:
		var order := sim.individual_order(p)
		# Reserve the last holding outfielder for rest defence when there
		# are other support candidates. The rear outlet remains available.
		if ahead and order == IndividualTactics.HOLD and mates.size() > 1 and not OffensiveCombination.rear_cover_available(sim, p, carrier):
			var alternative := false
			for mate in mates:
				if mate.index != p.index and sim.individual_order(mate) != IndividualTactics.HOLD:
					alternative = true
					break
			if alternative:
				continue
		for dx: float in depths:
			for lane: float in OffensiveCombination.support_lanes(sim, carrier, origin, ahead):
				var spot := court_position(sim, origin + Vector2(direction * dx, lane))
				if spot.distance_to(carrier.pos) < 3.0:
					continue
				if has_reserved and spot.distance_to(reserved) < 4.5:
					continue
				var clearance := 4.0
				for obj in rivals:
					var rival := obj as SimPlayer
					if rival.can_act():
						clearance = minf(clearance, rival.pos.distance_to(spot))
				var lane_clear := sim.lane_open(carrier.pos, spot, carrier.team)
				var score := lane_clear * 1.4 + clearance * 0.8
				score += IndividualTactics.outlet_bias(order, ahead, spot.y - carrier.pos.y, lane_clear, clearance)
				score += OffensiveCombination.support_adjustment(sim, p, carrier, spot, lane_clear)
				score += OffensiveCombination.movement_bonus(sim, p, carrier, spot, ahead)
				score += OffensiveCombination.cross_support_bonus(sim, p, carrier, spot, ahead)
				if ahead and sim.counterattacking(p.team):
					score += DefensiveTransition.counter_bonus((spot.x - carrier.pos.x) * direction, lane_clear, clearance, C.FIELD_COURT)
				score -= p.pos.distance_to(spot) * 0.34
				score -= absf(spot.distance_to(carrier.pos) - ClubTactics.outlet_distance(style, sim.counterattacking(carrier.team))) * 0.16
				if p.role == "DEF":
					score += -2.4 if ahead else 0.6
				elif p.role == "FWD":
					score += 0.6 if ahead else -0.7
				if has_reserved:
					score += minf(absf(spot.y - reserved.y), 7.0) * 0.14
				if sim.court_support_targets.has(p.index):
					var previous: Vector2 = sim.court_support_targets[p.index]
					score -= previous.distance_to(spot) * 0.10
				if score > best:
					best = score
					result = {"index": p.index, "spot": spot}
	return result


static func court_support_plan(sim: MatchSim, carrier: SimPlayer) -> Dictionary:
	# Two distinct passing outlets; leave the other outfield players in their
	# formation rather than drawing the entire six-a-side team towards the ball.
	var mates: Array[SimPlayer] = []
	for obj in sim.team_players(carrier.team, true):
		var p := obj as SimPlayer
		if p.index != carrier.index and p.human < 0 and p.can_act():
			mates.append(p)
	if mates.is_empty():
		return {}
	var result := {}
	if sim.attack_run_active(sim.combination_runner) and sim.combination_receiver == carrier.index:
		var runner := sim.players[sim.combination_runner] as SimPlayer
		if mates.has(runner):
			mates.erase(runner)
			result[runner.index] = sim.combination_spot
			var outlet := _court_outlet(sim, carrier, mates, false, sim.combination_spot, true)
			if not outlet.is_empty():
				result[int(outlet["index"])] = outlet["spot"]
			return result
	var first := _court_outlet(sim, carrier, mates, true, Vector2.ZERO, false)
	if first.is_empty():
		first = _court_outlet(sim, carrier, mates, false, Vector2.ZERO, false)
	if first.is_empty():
		return result
	var idx := int(first["index"])
	var spot: Vector2 = first["spot"]
	result[idx] = spot
	for i in range(mates.size() - 1, -1, -1):
		if mates[i].index == idx:
			mates.remove_at(i)
	var first_ahead := (spot.x - carrier.pos.x) * sim.attack_dir(carrier.team) > 0.0
	var second := _court_outlet(sim, carrier, mates, not first_ahead, spot, true)
	if not second.is_empty():
		result[int(second["index"])] = second["spot"]
	return result


static func court_mark_plan(sim: MatchSim, team: int, anchor: int, previous: Dictionary = {}) -> Dictionary:
	if DefensiveTransition.enabled(sim):
		return DefensiveTransition.court_marks(sim, team, anchor, previous)
	# The presser and cover already have explicit responsibilities. Allocate
	# remaining runners once, so two AI defenders don't independently mark
	# the same opponent. Keep humans, keepers and unavailable players untouched.
	var result := {}
	var claimed := {}
	var goal := sim.own_goal(team)
	var opponents := sim.team_players(1 - team, true)
	var defenders := sim.team_players(team, true)
	for obj in defenders:
		var p := obj as SimPlayer
		if not p.can_act() or p.human >= 0 or p.index == sim.presser[team] or p.index == sim.cover[team]:
			continue
		var zone := defend_spot(sim, p, false)
		var best: SimPlayer = null
		var score := -INF
		for rival_obj in opponents:
			var rival := rival_obj as SimPlayer
			if not rival.can_act() or rival.index == anchor or claimed.has(rival.index):
				continue
			var distance := rival.pos.distance_to(zone)
			if distance > 8.0:
				continue
			var value := -distance - rival.pos.distance_to(goal) * 0.12 - rival.pos.distance_to(p.pos) * 0.12
			if value > score:
				score = value
				best = rival
		if best != null:
			claimed[best.index] = true
			result[p.index] = {"rival": best.index, "spot": court_position(sim, zone.lerp(best.pos + (goal - best.pos).normalized() * 1.6, 0.72))}
	return result


# ------------------------------------------------------------------ individual arcade decisions

static func live_lane(sim: MatchSim, start: Vector2, finish: Vector2, team: int) -> float:
	# Short motion prediction lets an approaching defender contest a lane.
	# Include only active athletes that can actually touch or pursue the ball.
	var clearance := 4.0
	for obj in sim.team_players(1 - team):
		var rival := obj as SimPlayer
		if not rival.can_act() and not rival.can_touch():
			continue
		var future := rival.pos + (rival.vel * 0.22).limit_length(1.0)
		var nearest := Geometry2D.get_closest_point_to_segment(future, start, finish)
		clearance = minf(clearance, nearest.distance_to(future))
	return clearance


static func receiving_space(sim: MatchSim, spot: Vector2, team: int) -> float:
	var space := 4.0
	for obj in sim.team_players(1 - team):
		var rival := obj as SimPlayer
		if rival.can_act():
			space = minf(space, rival.pos.distance_to(spot))
	return space


static func individual_pass_option(sim: MatchSim, p: SimPlayer, pressure: float) -> Dictionary:
	var best := -INF
	var result := {}
	var direction := sim.attack_dir(p.team)
	var street := sim.field_type == C.FIELD_STREET
	var start := sim.ball_flat()
	for obj in sim.team_players(p.team, true):
		var mate := obj as SimPlayer
		if mate.index == p.index or not mate.can_act():
			continue
		var distance := start.distance_to(mate.pos)
		if distance < (C.STREET_PASS_DISTANCE if street else 2.0) or distance > (16.0 if street else 27.0):
			continue
		var aim := sim.pass_aim(p, mate)
		var lane := live_lane(sim, start, aim, p.team)
		var space := receiving_space(sim, aim, p.team)
		var gain := (aim.x - p.pos.x) * direction
		# A nearby outlet under pressure beats a spectacular but blocked pass.
		# Forward runs are still rewarded when there is a genuinely open lane.
		var score := lane * 1.8 + space * 0.85 + clampf(gain, -7.0, 12.0) * 0.21 - distance * 0.11
		score += ClubTactics.pass_adjustment(sim.club_style(p.team), gain, distance, lane, space, sim.counterattacking(p.team))
		if pressure < 2.5:
			score -= distance * 0.06
			if gain < 0.0 and lane > 1.3:
				score += 0.55
		if lane < 0.65:
			score -= 4.0
		if sim.counterattacking(p.team):
			score += DefensiveTransition.counter_bonus(gain, lane, space, sim.field_type)
		var combination := OffensiveCombination.return_bonus(sim, p, mate, gain, lane, space)
		score += combination
		if sim.pass_from == mate.index and gain < 0.5 and pressure > 2.5:
			score -= 1.1 # discourage needless immediate return passes
		if score > best:
			best = score
			result = {"index": mate.index, "aim": aim, "lane": lane, "space": space, "gain": gain, "score": score, "combination": combination > 0.0}
	return result


# Prefer an ordinary ground pass. Only look for an aerial outlet when
# the ground lane is obstructed and a forward runner has room to receive.
static func individual_lob_option(sim: MatchSim, p: SimPlayer) -> Dictionary:
	if not OffensiveCombination.enabled(sim) or sim.ball.owner != p.index:
		return {}
	var street := sim.field_type == C.FIELD_STREET
	var start := sim.ball_flat()
	var direction := sim.attack_dir(p.team)
	var best := {}
	var best_score := -INF
	for obj in sim.team_players(p.team, true):
		var mate := obj as SimPlayer
		if mate.index == p.index or not mate.can_act():
			continue
		var spot := sim.moving_lob_aim(mate, C.KICK_WINDUP)
		var distance := start.distance_to(spot)
		var gain := (spot.x - p.pos.x) * direction
		if distance < (5.0 if street else 8.0) or distance > (12.0 if street else 21.0) or gain < (3.0 if street else 5.0):
			continue
		if mate.vel.x * direction < 0.7:
			continue
		var lane := live_lane(sim, start, sim.pass_aim(p, mate), p.team)
		if lane >= 1.0:
			continue
		var space := receiving_space(sim, spot, p.team)
		var future := OffensiveCombination.future_space(sim, mate, spot)
		if minf(space, future) < 1.8:
			continue
		var score := minf(space, future) * 1.5 + gain * 0.18 - distance * 0.10
		if score > best_score:
			best_score = score
			best = {"index": mate.index, "spot": spot}
	return best


static func individual_shot_option(sim: MatchSim, p: SimPlayer) -> Dictionary:
	if OffensiveCombination.enabled(sim):
		return FinishingPlay.option_at(sim, p, sim.ball_flat())
	var start := sim.ball_flat()
	var goal := sim.goal_pos(p.team)
	var width := C.goal_half_width(sim.field_type)
	var margin := minf(0.55, width * 0.35)
	var reach := maxf(0.0, width - margin)
	var result := {"aim": 0.0, "lane": 0.0}
	var best := -INF
	# Check both sides and centre. No guaranteed goal: normal shot spread,
	# goalkeeper reactions, power and physical collisions remain in force.
	for z: float in [0.0, -reach, reach]:
		var finish := Vector2(goal.x, z)
		var lane := live_lane(sim, start, finish, p.team)
		var score := lane - absf(z) * 0.04
		if score > best:
			best = score
			result = {"aim": z, "lane": lane}
	return result


static func individual_dribble_direction(sim: MatchSim, p: SimPlayer) -> Vector2:
	var forward := (sim.goal_pos(p.team) - p.pos).normalized()
	if forward.length_squared() < 0.01:
		forward = Vector2(sim.attack_dir(p.team), 0)
	var street := sim.field_type == C.FIELD_STREET
	var length := 2.4 if street else 3.6
	var best := -INF
	var result := forward
	for angle: float in [0.0, -0.58, 0.58, -1.05, 1.05]:
		var direction := forward.rotated(angle)
		var spot := p.pos + direction * length
		if absf(spot.x) > sim.half_length() - C.PLAYER_R or absf(spot.y) > sim.half_width() - C.PLAYER_R:
			continue
		var lane := live_lane(sim, p.pos, spot, p.team)
		var space := receiving_space(sim, spot, p.team)
		var progress := direction.x * sim.attack_dir(p.team)
		var score := lane * 0.8 + space * 0.65 + progress * 0.95
		score -= absf(direction.y) * 0.12
		if score > best:
			best = score
			result = direction
	if best == -INF:
		# At the corner aim towards a legal point rather than pushing the wall.
		var target := Vector2(clampf(p.pos.x + forward.x * length, -sim.half_length() + 0.8, sim.half_length() - 0.8),
			clampf(p.pos.y + forward.y * length, -sim.half_width() + 0.8, sim.half_width() - 0.8))
		result = (target - p.pos).normalized()
	return result


static func _individual_pressure(sim: MatchSim, p: SimPlayer) -> float:
	var distance := 99.0
	for obj in sim.team_players(1 - p.team):
		var rival := obj as SimPlayer
		if rival.can_act():
			distance = minf(distance, p.pos.distance_to(rival.pos))
	return distance


static func _individual_skill(sim: MatchSim, p: SimPlayer, direction: Vector2, pressure: float, lvl: Dictionary) -> bool:
	if not sim.street_combat or p.human >= 0 or p.blocking or p.skill_t > 0.0 or p.skill_cd > 0.0:
		return false
	if pressure < 0.65 or pressure > 2.7 or p.resistance < C.SKILL_COST + 18.0:
		return false
	if float(lvl["react"]) > 0.34 or direction.length_squared() < 0.1:
		return false
	var forward := (sim.goal_pos(p.team) - p.pos).normalized()
	# Only spend resistance if a meaningful cut opens a better corridor.
	if absf(forward.cross(direction)) < 0.32:
		return false
	var old_lane := live_lane(sim, p.pos, p.pos + forward * 2.3, p.team)
	var new_lane := live_lane(sim, p.pos, p.pos + direction * 2.3, p.team)
	if new_lane < old_lane + 0.30:
		return false
	return sim.try_skill(p, direction)


static func street_finish_desire(shoot_factor: float, distance: float, shoot_range: float, pressure: float, clear_shot: bool) -> float:
	# Preserve a useful close-range attempt on Easy while retaining a
	# difficulty gradient even at the best finishing distance.
	var factor := clampf(shoot_factor, 0.35, 0.90)
	var desire := factor * (1.35 - distance / maxf(shoot_range, 0.1))
	if pressure < 2.0:
		desire += 0.22 * lerpf(0.65, 1.0, inverse_lerp(0.35, 0.90, factor))
	if distance < 4.5 and clear_shot:
		desire = maxf(desire, lerpf(0.48, 0.90, inverse_lerp(0.35, 0.90, factor)))
	return clampf(desire, 0.0, 0.98)


static func _interactive_carrier(sim: MatchSim, p: SimPlayer, dt: float, lvl: Dictionary) -> void:
	if p.blocking:
		p.cancel_skill()
	elif p.skill_t > 0.0:
		var burst := C.STREET_SKILL_SPEED_MUL if sim.field_type == C.FIELD_STREET else C.SKILL_SPEED_MUL
		p.steer(p.skill_dir * p.max_speed() * burst * C.CARRY_SPEED_MUL, dt, burst)
		return
	var decide := p.think_t <= 0.0 or p.ai_run_dir.length_squared() < 0.01
	if decide:
		p.ai_run_dir = individual_dribble_direction(sim, p)
	p.steer(p.ai_run_dir * p.max_speed() * C.CARRY_SPEED_MUL * float(lvl["pace"]) * (0.55 if p.blocking else 1.0), dt)
	if not decide:
		return
	p.think_t = float(lvl["react"]) * sim.rng.randf_range(0.7, 1.3)
	var pressure := _individual_pressure(sim, p)
	var goal := sim.goal_pos(p.team)
	var distance := p.pos.distance_to(goal)
	var street := sim.field_type == C.FIELD_STREET
	var direction := sim.attack_dir(p.team)
	var shoot_range := (7.5 + p.data.stat("sht") * 0.25) if street else (9.5 + p.data.stat("sht") * 0.3)
	var angle_ok := (absf(p.pos.y) < 2.1 or (distance < 5.0 and absf(p.pos.y) < 2.8)) if street else (absf(p.pos.y) < 8.0 or distance < 9.0)
	var shot := individual_shot_option(sim, p)
	var pass_option := individual_pass_option(sim, p, pressure)
	var safe_pass := not pass_option.is_empty() and float(pass_option["lane"]) >= 1.0 and float(pass_option["space"]) >= 1.1
	var clear_shot := float(shot["lane"]) >= (0.60 if street else 0.85)
	var opening := float(shot.get("opening", 1.0))
	var can_shoot := distance < shoot_range and angle_ok and opening >= (0.10 if street else 0.16)
	if can_shoot and (clear_shot or (distance < 4.5 and not safe_pass)):
		if sim.street_combat and street_carrier_power(sim, p, distance, pressure):
			return
		var desire := float(lvl["shoot"]) * (1.35 - distance / shoot_range)
		if pressure < 2.0:
			desire += 0.22
		if distance < 4.5 and clear_shot:
			desire = maxf(desire, 0.85)
		if street:
			desire = street_finish_desire(float(lvl["shoot"]), distance, shoot_range, pressure, clear_shot)
		if sim.rng.randf() < desire:
			var charge := FinishingPlay.ai_charge(sim, p, shot, pressure) if OffensiveCombination.enabled(sim) else sim.rng.randf_range(0.7, 1.0)
			sim.shoot(p, Vector2.ZERO, charge, float(shot["aim"]))
			return
	if safe_pass:
		var mate := sim.players[int(pass_option["index"])] as SimPlayer
		var gain := float(pass_option["gain"])
		var forward_open := gain > (1.8 if street else 3.0) and float(pass_option["lane"]) > 1.6
		var counter_open := sim.counterattacking(p.team) and DefensiveTransition.counter_bonus(gain, float(pass_option["lane"]), float(pass_option["space"]), sim.field_type) > 0.0
		var recycle := ClubTactics.recycle_possession(sim.club_style(p.team), p.pos.distance_to(mate.pos), float(pass_option["lane"]), float(pass_option["space"]), pressure, mate.index == sim.pass_from)
		if pressure < 2.5 or (can_shoot and not clear_shot) or counter_open or bool(pass_option.get("combination", false)) or (forward_open and sim.rng.randf() < 0.72) or recycle:
			sim.pass_to(p, mate)
			return
	if not safe_pass and (not can_shoot or not clear_shot):
		var cross := AerialPlay.best_cross(sim, p)
		if not cross.is_empty():
			sim.lob_to(p, cross["spot"], int(cross["index"]), true)
			return
		if pressure < 3.0 or sim.counterattacking(p.team):
			var lob := individual_lob_option(sim, p)
			if not lob.is_empty():
				sim.lob_to(p, lob["spot"], int(lob["index"]))
				return
	if _individual_skill(sim, p, p.ai_run_dir, pressure, lvl):
		return
	if p.power_kind == C.POWER_SPEED and pressure >= 2.5 and distance > 9.0:
		street_carrier_power(sim, p, distance, pressure)
	# A blocked shot does not become a compulsory kick. Recycle possession
	# or keep moving; only clear a dangerous ball deep in the defending half.
	if p.pos.x * direction < -sim.half_length() * 0.60 and pressure < 1.4 and not safe_pass:
		sim.lob_to(p, p.pos + Vector2(direction * (10.0 if street else 18.0), 0), -1)


static func defensive_cover_spot(sim: MatchSim, p: SimPlayer) -> Vector2:
	# Stay on the inside lane of the carrier's projected run, between the
	# danger and our goal. The presser remains responsible for the ball.
	var origin := sim.ball_flat()
	var predicted := origin
	if sim.ball.owner >= 0:
		var carrier := sim.players[sim.ball.owner] as SimPlayer
		predicted += (carrier.vel * 0.26).limit_length(1.5)
	elif DefensiveTransition.enabled(sim):
		var receiver := DefensiveTransition.live_pass_receiver(sim)
		if receiver >= 0:
			var rival := sim.players[receiver] as SimPlayer
			if rival.team != p.team:
				predicted += ((sim.intercept_point(rival) - origin) * 0.60).limit_length(3.0 if sim.field_type == C.FIELD_STREET else 5.0)
	var goal := sim.own_goal(p.team)
	var street := sim.field_type == C.FIELD_STREET
	if street and DefensiveTransition.enabled(sim):
		return DefensiveTransition.street_goal_cover(sim, p.team, predicted, origin)
	var toward := goal - predicted
	var distance := minf(3.1 if street else ClubTactics.cover_distance(sim.club_style(p.team)), toward.length() * 0.52)
	var target := predicted + toward.normalized() * distance
	target.y = lerpf(target.y, 0.0, 0.30)
	# Do not run in front of the actual carrier when he changes direction.
	var direction := sim.attack_dir(p.team)
	if (target.x - origin.x) * direction > 0.0:
		target.x = origin.x
	if street:
		target.x = clampf(target.x, -sim.half_length() + 1.5, sim.half_length() - 1.5)
		return _street_position(sim, target)
	return court_position(sim, target)
