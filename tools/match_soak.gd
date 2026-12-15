class_name MatchSoak
extends RefCounted
## Deterministic, headless stability probe; never changes gameplay.
## Suspicious inactivity is reported separately from hard invariant failures.

const SAMPLE_TICKS := 30
const TRACE_LIMIT := 16
const STALL_SECONDS := 3.0


static func scenarios(duration: float = 120.0) -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for surface_case in 3:
		var field := C.FIELD_COURT if surface_case == 0 else C.FIELD_STREET
		var surface := C.SURFACE_DIRT if surface_case == 2 else C.SURFACE_ASPHALT
		for controlled in [false, true]:
			var seed := 701 + surface_case * 17 + int(controlled)
			cases.append({"seed": seed, "length": duration, "field_type": field,
				"surface_type": surface, "street_combat": true, "traffic": true,
				"difficulty": [surface_case % 4, (surface_case + 1) % 4],
				"controlled": controlled})
	return cases


static func controller_input(sim: MatchSim) -> InputFrame:
	var input := InputFrame.new()
	var human := sim.human_of(0)
	var index := int(human.get("player", -1))
	if index < 0 or index >= sim.players.size() or sim.phase != C.PH_PLAY:
		return input
	var p := sim.players[index] as SimPlayer
	var step := sim.tick_n
	var distance := p.pos.distance_to(sim.ball_flat())
	if sim.ball.owner == index:
		var goal := sim.goal_pos(p.team)
		var target := goal - p.pos
		target.y += sin(float(step) * 0.035) * 1.4
		input.move = target.normalized()
		var cycle := step % 180
		# Use real pressed/held/released edges, never call a kick directly.
		input.shoot_pressed = cycle == 60
		input.shoot_held = cycle >= 60 and cycle < 82
		input.shoot_released = cycle == 82
		input.pass_pressed = cycle == 15
		input.lob_pressed = cycle == 120
		input.aerial_pressed = cycle == 158
		input.skill_pressed = cycle == 35
	else:
		input.move = (sim.ball_flat() - p.pos).normalized()
		input.switch_pressed = distance > 4.0 and step % 73 == 0
		input.shoot_pressed = distance < 2.0 and step % 47 == 0
		input.attack_pressed = distance < 2.0 and step % 89 == 0
		input.aerial_pressed = sim.ball.owner < 0 and sim.ball.pos.y > C.AERIAL_MIN_Y and distance < 4.0 and step % 31 == 0
		input.block_held = step % 240 >= 200 and distance < 3.0
	input.power_pressed = step % 191 == 0
	return input


static func invariant_error(sim: MatchSim) -> String:
	if not sim.ball.pos.is_finite() or not sim.ball.vel.is_finite() or not is_finite(sim.ball.spin):
		return "non-finite ball"
	if not is_finite(sim.clock) or not is_finite(sim.time_played) or not is_finite(sim.phase_t):
		return "non-finite match clock"
	if sim.ball.owner < -1 or sim.ball.owner >= sim.players.size():
		return "invalid ball owner"
	if sim.ball.owner >= 0 and not (sim.players[sim.ball.owner] as SimPlayer).active:
		return "inactive ball owner"
	if sim.ball.last_touch < -1 or sim.ball.last_touch >= sim.players.size():
		return "invalid last touch"
	if sim.ball.pos.y < C.BALL_R - 0.03:
		return "ball below floor: %s" % sim.ball.pos
	# Allow the actual goal depth and the fully crossed street boundary.
	# Small temporary contact/separation excursions are sampled separately.
	var end_margin := C.GOAL_DEPTH + 0.6 if sim.field_type == C.FIELD_COURT else C.BALL_R + 0.6
	if absf(sim.ball.pos.x) > sim.half_length() + end_margin or absf(sim.ball.pos.z) > sim.half_width() + C.BALL_R + 0.6:
		return "ball outside gross bounds: %s" % sim.ball.pos
	for obj in sim.players:
		var p := obj as SimPlayer
		if not p.active:
			continue
		if not p.pos.is_finite() or not p.vel.is_finite() or not p.facing.is_finite() or not is_finite(p.state_t) or not is_finite(p.power_energy) or not is_finite(p.resistance):
			return "non-finite athlete %d" % p.index
		if absf(p.pos.x) > sim.half_length() + 1.0 or absf(p.pos.y) > sim.half_width() + 1.0:
			return "athlete %d outside gross bounds: %s" % [p.index, p.pos]
		if p.state < C.ST_RUN or p.state > C.ST_STAGGER:
			return "invalid state for athlete %d" % p.index
		if p.power_energy < -0.01 or p.power_energy > C.POWER_MAX + 0.01 or p.resistance < -0.01 or p.resistance > C.COMBAT_MAX + 0.01:
			return "invalid resource for athlete %d" % p.index
		if sim.field_type == C.FIELD_STREET and p.is_gk():
			return "active street goalkeeper"
	var assigned := {}
	for h in sim.humans:
		var idx := int(h["player"])
		if idx < -1 or idx >= sim.players.size():
			return "invalid controller assignment"
		if idx >= 0:
			if assigned.has(idx):
				return "duplicate controller assignment"
			assigned[idx] = int(h["id"])
			var p := sim.players[idx] as SimPlayer
			if not p.active or p.team != int(h["team"]) or p.human != int(h["id"]):
				return "inconsistent controller assignment"
	for obj in sim.players:
		var p := obj as SimPlayer
		if p.human >= 0 and int(assigned.get(p.index, -1)) != p.human:
			return "orphaned athlete controller"
	if sim.score[0] < 0 or sim.score[1] < 0 or sim.score[0] + sim.score[1] != sim.goals_log.size():
		return "score differs from goal log"
	if sim.replay_buf.size() > MatchSim.REPLAY_TICKS or sim.replay_head < 0 or sim.replay_head >= MatchSim.REPLAY_TICKS:
		return "invalid replay ring buffer"
	return ""


static func _event_summary(e: Dictionary, tick: int) -> Dictionary:
	var line := {"tick": tick, "type": str(e.get("type", ""))}
	for key in ["kind", "by", "team", "from", "target", "scorer", "won_ball"]:
		if e.has(key):
			var value: Variant = e[key]
			if value is int or value is float or value is String or value is bool:
				line[key] = value
	return line


static func run_case(config: Dictionary) -> Dictionary:
	var seed := int(config["seed"])
	var duration := float(config["length"])
	var controlled := bool(config.get("controlled", false))
	var pair := TeamFactory.quick_pair(seed)
	var sim := MatchSim.new()
	var opts := config.duplicate(true)
	if controlled:
		opts["humans"] = [{"id": 0, "team": 0}]
	sim.setup(pair[0], pair[1], opts)
	var started := Time.get_ticks_msec()
	var event_counts := {}
	var command_counts := {}
	var recent: Array[Dictionary] = []
	var phase_ticks := {}
	var previous_positions: Dictionary = {}
	var stuck_seconds: Dictionary = {}
	var longest_stuck := 0.0
	var longest_stuck_player := -1
	var longest_ball_idle := 0.0
	var ball_idle := 0.0
	var last_ball := sim.ball.pos
	var last_touch := sim.touch_id
	var last_owner := sim.ball.owner
	var boundary_samples := 0
	var replay_peak := 0
	var error := ""
	var traffic_entries := 0
	var tick_limit := ceili((duration * 3.0 + 90.0) / C.TICK)
	for i in tick_limit:
		var prior_phase := sim.phase
		var clock := sim.clock
		var time_played := sim.time_played
		var ball_at := sim.ball.pos
		var owner := sim.ball.owner
		var replay_size := sim.replay_buf.size()
		var inputs := {}
		if controlled:
			var inp := controller_input(sim)
			inputs[0] = inp
			for name in ["pass_pressed", "lob_pressed", "shoot_pressed", "aerial_pressed", "switch_pressed", "skill_pressed", "attack_pressed", "power_pressed"]:
				if inp.get(name):
					command_counts[name] = int(command_counts.get(name, 0)) + 1
		sim.tick(inputs)
		var phase_key := str(sim.phase)
		phase_ticks[phase_key] = int(phase_ticks.get(phase_key, 0)) + 1
		replay_peak = maxi(replay_peak, sim.replay_buf.size())
		for e in sim.events:
			var kind := str(e.get("type", ""))
			event_counts[kind] = int(event_counts.get(kind, 0)) + 1
			if kind not in ["bounce", "wall", "net", "netsfx"]:
				recent.append(_event_summary(e, sim.tick_n))
				if recent.size() > TRACE_LIMIT:
					recent.pop_front()
		error = invariant_error(sim)
		if error != "":
			break
		if sim.phase == C.PH_TRAFFIC and prior_phase != C.PH_TRAFFIC:
			traffic_entries += 1
		if prior_phase == C.PH_TRAFFIC or sim.phase == C.PH_TRAFFIC:
			if not is_equal_approx(sim.clock, clock) or not is_equal_approx(sim.time_played, time_played) or sim.ball.owner != owner or not sim.ball.pos.is_equal_approx(ball_at) or sim.replay_buf.size() != replay_size:
				error = "traffic changed frozen match state"
				break
		if sim.clock > clock + 0.001 or sim.time_played < time_played - 0.001:
			error = "match clock reversed"
			break
		if sim.phase != C.PH_PLAY or prior_phase != C.PH_PLAY:
			previous_positions.clear()
			stuck_seconds.clear()
			ball_idle = 0.0
			last_ball = sim.ball.pos
			last_touch = sim.touch_id
			last_owner = sim.ball.owner
		elif i % SAMPLE_TICKS == 0:
			var interval := SAMPLE_TICKS * C.TICK
			for obj in sim.players:
				var p := obj as SimPlayer
				if not p.active:
					continue
				if absf(p.pos.x) > sim.half_length() or absf(p.pos.y) > sim.half_width():
					boundary_samples += 1
				var previous: Vector2 = previous_positions.get(p.index, p.pos)
				var suspect := previous_positions.has(p.index) and p.human < 0 and p.state == C.ST_RUN and p.vel.length() > 0.8 and p.pos.distance_to(previous) < 0.10
				stuck_seconds[p.index] = float(stuck_seconds.get(p.index, 0.0)) + interval if suspect else 0.0
				if float(stuck_seconds[p.index]) > longest_stuck:
					longest_stuck = float(stuck_seconds[p.index])
					longest_stuck_player = p.index
				previous_positions[p.index] = p.pos
			var stationary := sim.ball.pos.distance_to(last_ball) < 0.10 and sim.ball.vel.length() < 0.3 and sim.touch_id == last_touch and sim.ball.owner == last_owner
			ball_idle = ball_idle + interval if stationary else 0.0
			longest_ball_idle = maxf(longest_ball_idle, ball_idle)
			last_ball = sim.ball.pos
			last_touch = sim.touch_id
			last_owner = sim.ball.owner
		if sim.phase == C.PH_FULLTIME:
			break
	if error == "" and sim.phase != C.PH_FULLTIME:
		error = "match failed to reach full time within tick budget"
	if error == "" and sim.field_type == C.FIELD_STREET and int(sim.stats[0]["saves"]) + int(sim.stats[1]["saves"]) != 0:
		error = "keeper save registered in street match"
	var warnings := []
	if longest_stuck >= STALL_SECONDS:
		warnings.append("AI movement with little displacement: inspect athlete %d" % longest_stuck_player)
	if longest_ball_idle >= STALL_SECONDS:
		warnings.append("stationary ball: inspect AI possession/recovery")
	if boundary_samples > 0:
		warnings.append("athlete center sampled outside nominal field")
	if controlled and command_counts.is_empty():
		warnings.append("no controller action edges generated")
	if sim.field_type == C.FIELD_STREET and duration >= 90.0 and traffic_entries == 0:
		warnings.append("no traffic interruption observed")
	if sim.stats[0]["shots"] + sim.stats[1]["shots"] == 0:
		warnings.append("no shots registered")
	return {
		"config": config.duplicate(true), "passed": error == "", "error": error,
		"tick": sim.tick_n, "play_seconds": sim.time_played, "clock": sim.clock,
		"score": sim.score.duplicate(), "team_stats": sim.stats.duplicate(true),
		"event_counts": event_counts, "controller_edges": command_counts,
		"phase_ticks": phase_ticks, "traffic_entries": traffic_entries,
		"replay_peak": replay_peak, "boundary_samples": boundary_samples,
		"longest_suspect_ai_seconds": longest_stuck, "suspect_ai_player": longest_stuck_player,
		"longest_ball_idle_seconds": longest_ball_idle, "warnings": warnings,
		"recent_events": recent, "execution_ms": Time.get_ticks_msec() - started,
	}
