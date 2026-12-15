class_name MatchSoak
extends RefCounted
## Deterministic, headless stability probe; never changes gameplay.
## Suspicious inactivity is reported separately from hard invariant failures.

const SAMPLE_TICKS := 30
const TRACE_LIMIT := 16
const STALL_SECONDS := 3.0
const COMMAND_EDGES := ["pass_pressed", "lob_pressed", "shoot_pressed", "aerial_pressed", "switch_pressed", "skill_pressed", "attack_pressed", "power_pressed"]
const COMBAT_EVENTS := ["combat_attack", "combat_hit", "combat_down", "combat_stagger", "power_activate", "fire_shot", "skill"]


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
				"controlled": controlled, "controller_mode": "solo" if controlled else "cpu"})
	# Preserve the original six seeds and append independent co-op and
	# head-to-head cases, with the latter exercising the standard foul rules.
	for surface_case in 3:
		var field := C.FIELD_COURT if surface_case == 0 else C.FIELD_STREET
		var surface := C.SURFACE_DIRT if surface_case == 2 else C.SURFACE_ASPHALT
		for mode in ["coop", "versus"]:
			var versus: bool = mode == "versus"
			cases.append({"seed": 801 + surface_case * 17 + int(versus),
				"length": duration, "field_type": field, "surface_type": surface,
				"street_combat": not versus, "traffic": true, "fouls": true,
				"difficulty": [3 - surface_case, surface_case],
				"controlled": true, "controller_mode": mode})
	return cases


# Independent, paired balance experiment. Keep the 12 regression
# scenarios and their original scripted controller behavior intact.
static func balance_scenarios(duration: float = 60.0) -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for surface: int in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		for equal: bool in [true, false]:
			var seed := 1101 + surface * 31 + (0 if equal else 1)
			for mirrored: bool in [false, true]:
				var difficulty := [1, 1] if equal else ([3, 0] if mirrored else [0, 3])
				cases.append({"seed": seed, "length": duration, "field_type": C.FIELD_STREET,
					"surface_type": surface, "street_combat": false, "traffic": true, "fouls": true,
					"difficulty": difficulty, "controlled": true, "controller_mode": "versus",
					"balance_pair": str(seed), "mirror_roster": mirrored, "mirror_input": mirrored})
	return cases


# All 16 starting-profile combinations, in both home/away assignments,
# plus eight mid-match instructions. Keep the same roster seed and
# difficulty across each mirrored pair to avoid confounding the profiles.
static func tactics_scenarios(duration: float = 45.0) -> Array[Dictionary]:
	var cases: Array[Dictionary] = []
	for own in 4:
		for opponent in 4:
			for home in [true, false]:
				cases.append({"seed": 1301, "length": duration, "field_type": C.FIELD_COURT,
					"surface_type": C.SURFACE_ASPHALT, "street_combat": false, "traffic": false,
					"fouls": true, "difficulty": [1, 1], "controlled": true, "controller_mode": "solo",
					"human_team": 0 if home else 1, "career_opponent": 1 if home else 0,
					"career_user_style": own, "opponent_style": opponent,
					"mirror_roster": not home, "kickoff": 0 if home else 1})
	for own in 4:
		for home in [true, false]:
			cases.append({"seed": 1301, "length": duration, "field_type": C.FIELD_COURT,
				"surface_type": C.SURFACE_ASPHALT, "street_combat": false, "traffic": false,
				"fouls": true, "difficulty": [1, 1], "controlled": true, "controller_mode": "solo",
				"human_team": 0 if home else 1, "career_opponent": 1 if home else 0,
				"career_user_style": own, "opponent_style": ClubTactics.POSSESSION,
				"mirror_roster": not home, "kickoff": 0 if home else 1,
				"switch_style": (own + 1) % 4})
	return cases


static func controller_roster(config: Dictionary) -> Array:
	var mode := str(config.get("controller_mode", "solo" if bool(config.get("controlled", false)) else "cpu"))
	match mode:
		"coop": return [{"id": 0, "team": 0}, {"id": 1, "team": 0}]
		"versus": return [{"id": 0, "team": 0}, {"id": 1, "team": 1}]
		"solo": return [{"id": 0, "team": int(config.get("human_team", 0))}]
	return []


static func controller_input(sim: MatchSim, id: int = 0, mirrored: bool = false) -> InputFrame:
	var input := InputFrame.new()
	var human := sim.human_of(id)
	var index := int(human.get("player", -1))
	if index < 0 or index >= sim.players.size() or sim.phase != C.PH_PLAY:
		return input
	var p := sim.players[index] as SimPlayer
	# Each controller has independent button timing, so releases and
	# switching do not occur in lockstep. Controller zero retains old seeds.
	var timing_id := 1 - id if mirrored else id
	var step := sim.tick_n + timing_id * 67
	var distance := p.pos.distance_to(sim.ball_flat())
	if sim.ball.owner == index:
		var goal := sim.goal_pos(p.team)
		var target := goal - p.pos
		target.y += sin(float(step) * 0.035) * ( -1.4 if mirrored else 1.4)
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
		var teammate_has_ball := sim.ball.owner >= 0 and (sim.players[sim.ball.owner] as SimPlayer).team == p.team
		if sim.humans.size() > 1 and teammate_has_ball:
			# Move into a passing lane while another player carries the ball.
			var side := -1.0 if id % 2 == 0 else 1.0
			var support := sim.ball_flat() + Vector2(sim.attack_dir(p.team) * 2.8, side * 2.0)
			support.x = clampf(support.x, -sim.half_length() + 0.9, sim.half_length() - 0.9)
			support.y = clampf(support.y, -sim.half_width() + 0.9, sim.half_width() - 0.9)
			var offset := support - p.pos
			input.move = offset.limit_length(1.0)
			input.pass_pressed = step % 53 == 0
			input.power_pressed = step % 191 == 0
			return input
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


# Summarize mirrored cases by roster identity rather than home/away.
# Large margins are diagnostic flags, never hard invariant failures.
static func balance_summary(results: Array) -> Dictionary:
	var pairs := {}
	for result in results:
		var config: Dictionary = result["config"]
		if not config.has("balance_pair"):
			continue
		var key := str(config["balance_pair"])
		var pair: Dictionary = pairs.get(key, {"games": 0, "roster_goals": [0, 0], "home_goals": 0, "away_goals": 0, "largest_margin": 0})
		var score: Array = result["score"]
		var mirrored := bool(config.get("mirror_roster", false))
		pair["games"] += 1
		pair["home_goals"] += int(score[0])
		pair["away_goals"] += int(score[1])
		pair["roster_goals"][0] += int(score[1] if mirrored else score[0])
		pair["roster_goals"][1] += int(score[0] if mirrored else score[1])
		pair["largest_margin"] = maxi(int(pair["largest_margin"]), absi(int(score[0]) - int(score[1])))
		pairs[key] = pair
	return pairs


static func run_case(config: Dictionary) -> Dictionary:
	var seed := int(config["seed"])
	var duration := float(config["length"])
	var roster := controller_roster(config)
	var controlled := not roster.is_empty()
	var pair := TeamFactory.quick_pair(seed)
	if bool(config.get("mirror_roster", false)):
		pair.reverse()
	var tactic_case := config.has("opponent_style") and int(config.get("career_opponent", -1)) in [0, 1]
	var opponent_side := int(config.get("career_opponent", -1))
	if tactic_case:
		(pair[opponent_side] as TeamData).id = 20 + int(config["opponent_style"])
	var sim := MatchSim.new()
	var opts := config.duplicate(true)
	opts["humans"] = roster
	sim.setup(pair[0], pair[1], opts)
	var started := Time.get_ticks_msec()
	var event_counts := {}
	var command_counts := {}
	var controller_stats := {}
	var pressure_samples := [0, 0]
	var open_central_lanes := [0, 0]
	var no_goal_side := [0, 0]
	var controlled_possession_ticks := [0, 0]
	var ai_possession_ticks := [0, 0]
	var loose_play_ticks := 0
	for h in roster:
		controller_stats[str(h["id"])] = {"team": h["team"], "edges": {}, "assigned_play_ticks": 0, "unassigned_play_ticks": 0, "possession_ticks": 0}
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
	var switched := false
	var own_style_ticks := [0, 0, 0, 0]
	var opponent_style_ticks := [0, 0, 0, 0]
	var tactic_trace: Array[Dictionary] = []
	var tick_limit := ceili((duration * 3.0 + 90.0) / C.TICK)
	for i in tick_limit:
		var prior_phase := sim.phase
		var clock := sim.clock
		var time_played := sim.time_played
		var ball_at := sim.ball.pos
		var owner := sim.ball.owner
		var replay_size := sim.replay_buf.size()
		var inputs := {}
		var expected_opponent := -1
		if tactic_case:
			if sim.career_opponent != opponent_side:
				error = "career opponent not configured"
				break
			if not switched and config.has("switch_style") and prior_phase == C.PH_PLAY and sim.time_played >= duration * 0.5:
				var previous_style := sim.career_user_style
				var old_rng := sim.rng.state
				var old_score := sim.score.duplicate()
				var positions: Array[Vector2] = []
				for obj in sim.players:
					positions.append((obj as SimPlayer).pos)
				if not sim.change_career_tactic(config["switch_style"]):
					error = "live tactic switch rejected"
					break
				if sim.ball.pos != ball_at or sim.ball.owner != owner or sim.clock != clock or sim.rng.state != old_rng or sim.score != old_score:
					error = "live tactic switch changed physical match state"
					break
				for j in sim.players.size():
					if (sim.players[j] as SimPlayer).pos != positions[j]:
						error = "live tactic switch moved athlete"
						break
				if error != "":
					break
				switched = true
				tactic_trace.append({"tick": sim.tick_n, "team": 1 - opponent_side, "from": previous_style, "to": sim.career_user_style, "clock": clock, "score": sim.score.duplicate()})
			expected_opponent = sim.career_opponent_style
			if prior_phase == C.PH_PLAY and not sim.penalty_lock:
				expected_opponent = ClubTactics.adaptive_style(int(config["opponent_style"]), int(sim.score[opponent_side]) - int(sim.score[1 - opponent_side]), clock, duration, sim.overtime)
		var old_opponent_style := sim.career_opponent_style
		if prior_phase == C.PH_PLAY:
			if owner < 0:
				loose_play_ticks += 1
			else:
				var carrier := sim.players[owner] as SimPlayer
				if carrier.human >= 0:
					controlled_possession_ticks[carrier.team] += 1
				else:
					ai_possession_ticks[carrier.team] += 1
		for h in sim.humans:
			var id := int(h["id"])
			var inp := controller_input(sim, id, bool(config.get("mirror_input", false)))
			inputs[id] = inp
			var record: Dictionary = controller_stats[str(id)]
			var edges: Dictionary = record["edges"]
			if sim.phase == C.PH_PLAY:
				var key := "assigned_play_ticks" if int(h["player"]) >= 0 else "unassigned_play_ticks"
				record[key] = int(record[key]) + 1
				if owner >= 0 and owner == int(h["player"]):
					record["possession_ticks"] = int(record["possession_ticks"]) + 1
			for name in COMMAND_EDGES:
				if inp.get(name):
					command_counts[name] = int(command_counts.get(name, 0)) + 1
					edges[name] = int(edges.get(name, 0)) + 1
		sim.tick(inputs)
		if tactic_case:
			var expected_user := int(config["switch_style"]) if switched else int(config["career_user_style"])
			if sim.club_style(1 - opponent_side) != expected_user or sim.club_style(opponent_side) != expected_opponent:
				error = "unexpected effective tactical profile"
				break
			if prior_phase == C.PH_PLAY:
				own_style_ticks[expected_user] += 1
				opponent_style_ticks[expected_opponent] += 1
			if old_opponent_style != sim.career_opponent_style:
				tactic_trace.append({"tick": sim.tick_n, "team": opponent_side, "from": old_opponent_style, "to": sim.career_opponent_style, "clock": clock, "score": sim.score.duplicate()})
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
			if sim.field_type == C.FIELD_STREET and sim.ball.owner >= 0:
				var carrier := sim.players[sim.ball.owner] as SimPlayer
				var defending := 1 - carrier.team
				var at := sim.ball_flat()
				var goal := sim.own_goal(defending)
				if at.distance_to(goal) <= 8.0:
					pressure_samples[defending] += 1
					if FinishingPlay.outfield_lane(sim, carrier.team, at, goal) >= 0.65:
						open_central_lanes[defending] += 1
					var protected := false
					for obj in sim.team_players(defending, true):
						var p := obj as SimPlayer
						if p.can_act() and (p.pos.x - at.x) * sim.attack_dir(defending) <= 0.0:
							protected = true
							break
					if not protected:
						no_goal_side[defending] += 1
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
	if error == "" and not sim.street_combat:
		for kind in COMBAT_EVENTS:
			if int(event_counts.get(kind, 0)) > 0:
				error = "combat event with combat disabled: " + kind
				break
		if error == "":
			for team in sim.stats:
				if int(team["combat_hits"]) > 0 or int(team["powers"]) > 0 or int(team["skills"]) > 0 or int(team["guards"]) > 0:
					error = "combat statistics with combat disabled"
					break
	if error == "" and tactic_case and (sim.career_tactic_changes != int(config.has("switch_style")) or (config.has("switch_style") and not switched)):
		error = "expected live switch count not observed"
	var warnings := []
	if longest_stuck >= STALL_SECONDS:
		warnings.append("AI movement with little displacement: inspect athlete %d" % longest_stuck_player)
	if longest_ball_idle >= STALL_SECONDS:
		warnings.append("stationary ball: inspect AI possession/recovery")
	if boundary_samples > 0:
		warnings.append("athlete center sampled outside nominal field")
	if controlled:
		for id in controller_stats:
			var record: Dictionary = controller_stats[id]
			if (record["edges"] as Dictionary).is_empty():
				warnings.append("no action edges for controller " + id)
			if int(record["unassigned_play_ticks"]) > 60:
				warnings.append("controller %s unassigned for more than one second of play" % id)
	if sim.field_type == C.FIELD_STREET and duration >= 90.0 and traffic_entries == 0:
		warnings.append("no traffic interruption observed")
	if sim.stats[0]["shots"] + sim.stats[1]["shots"] == 0:
		warnings.append("no shots registered")
	return {
		"config": config.duplicate(true), "passed": error == "", "error": error,
		"tick": sim.tick_n, "play_seconds": sim.time_played, "clock": sim.clock,
		"score": sim.score.duplicate(), "team_stats": sim.stats.duplicate(true),
		"event_counts": event_counts, "controller_edges": command_counts, "controllers": controller_stats,
		"phase_ticks": phase_ticks, "traffic_entries": traffic_entries,
		"balance": {"controlled_possession_ticks": controlled_possession_ticks, "ai_possession_ticks": ai_possession_ticks,
			"loose_play_ticks": loose_play_ticks, "near_goal_samples": pressure_samples,
			"open_central_lane_samples": open_central_lanes, "no_goal_side_samples": no_goal_side,
			"goal_margin": absi(int(sim.score[0]) - int(sim.score[1]))},
		"replay_peak": replay_peak, "boundary_samples": boundary_samples,
		"longest_suspect_ai_seconds": longest_stuck, "suspect_ai_player": longest_stuck_player,
		"longest_ball_idle_seconds": longest_ball_idle, "warnings": warnings,
		"tactics": {"user_ticks": own_style_ticks, "opponent_ticks": opponent_style_ticks, "user_changes": sim.career_tactic_changes, "opponent_changes": sim.career_opponent_changes, "trace": tactic_trace} if tactic_case else {},
		"recent_events": recent, "execution_ms": Time.get_ticks_msec() - started,
	}
