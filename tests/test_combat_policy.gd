extends RefCounted
var runner


func _sim(level: int = 1, field: int = C.FIELD_STREET, interactive: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(539)
	var sim := MatchSim.new()
	var humans := [{"id": 9, "team": 1}] if interactive else []
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true,
		"difficulty": [level, level], "humans": humans, "traffic": false})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-sim.half_length() + 1.0, sim.half_width() - 0.5)
		p.vel = Vector2.ZERO
		p.human = -1
	if interactive:
		sim.humans[0]["player"] = 7
		(sim.players[7] as SimPlayer).human = 9
	return sim


func test_combat_ai_reaction_scales_with_difficulty_and_breaks_on_lost_target() -> void:
	var delays := []
	for level in 4:
		var sim := _sim(level)
		var p := sim.players[3] as SimPlayer
		var delay := CombatPolicy.ticks(float(CombatPolicy.profile(sim, p)["reaction"]))
		delays.append(delay)
		runner.check(not CombatPolicy.read_attack(sim, p, 7), "no instantaneous AI strike")
		for tick in range(1, delay):
			sim.tick_n = tick
			runner.check(not CombatPolicy.read_attack(sim, p, 7), "read before reaction time")
		sim.tick_n = delay
		runner.check(CombatPolicy.read_attack(sim, p, 7), "continuous target becomes readable")
		sim.tick_n += 1
		runner.check(not CombatPolicy.read_attack(sim, p, 8), "new opponent needs fresh read")
		sim.tick_n += delay + 2
		runner.check(not CombatPolicy.read_attack(sim, p, 8), "lost contact resets read")
	runner.check(delays[0] > delays[1] and delays[1] > delays[2] and delays[2] > delays[3], "progressive difficulty")


func test_combat_ai_team_pacing_does_not_limit_human_commands() -> void:
	for field in [C.FIELD_STREET, C.FIELD_COURT]:
		var sim := _sim(1, field)
		var first := sim.players[1] as SimPlayer
		var second := sim.players[3] as SimPlayer
		var victim := sim.players[7] as SimPlayer
		first.pos = Vector2.ZERO
		first.facing = Vector2.RIGHT
		second.pos = Vector2(0, 0.4)
		second.facing = Vector2.RIGHT
		victim.pos = Vector2.RIGHT
		victim.facing = Vector2.LEFT
		runner.check(CombatPolicy.try_attack(sim, first, victim.index), "first tactical attack succeeds")
		runner.check(not CombatPolicy.try_attack(sim, second, victim.index) and second.resistance == C.COMBAT_MAX, "rotating AI cannot bypass team attack interval")
		var next := int(sim.ai_next_attack_tick[0])
		sim.tick_n = next
		victim.set_state(C.ST_RUN, 0.0)
		victim.combat_guard_t = 0.0
		runner.check(CombatPolicy.try_attack(sim, second, victim.index), "team can attack after interval")
		victim.set_state(C.ST_RUN, 0.0)
		victim.combat_guard_t = 0.0
		sim.ai_next_attack_tick[1] = sim.tick_n + 1000
		runner.check(sim.try_combat_attack(victim, first.index), "human command independent of AI lock")


func test_combat_ai_power_pacing_and_energy_preservation() -> void:
	var sim := _sim()
	var speed := sim.players[1] as SimPlayer
	var strength := sim.players[3] as SimPlayer
	runner.check(CombatPolicy.try_power(sim, speed), "AI speed activates")
	runner.check(not CombatPolicy.try_power(sim, strength) and strength.power_energy == C.POWER_START, "another teammate cannot immediately spend power")
	sim.tick_n = int(sim.ai_next_power_tick[0])
	runner.check(CombatPolicy.try_power(sim, strength), "second power available after shared interval")
	var human := sim.players[7] as SimPlayer
	sim.ai_next_power_tick[1] = sim.tick_n + 1000
	runner.check(sim.try_power(human), "human power ignores AI team pacing")
	runner.check(human.power_energy == C.POWER_START - C.POWER_COST, "original human energy cost preserved")


func test_combat_ai_guard_is_time_bounded() -> void:
	var sim := _sim(1)
	var guard := sim.players[3] as SimPlayer
	runner.check(CombatPolicy.guard(sim, guard, true), "threat prompts guard")
	var until := guard.ai_guard_until_tick
	var next := guard.ai_guard_next_tick
	sim.tick_n = until - 1
	runner.check(CombatPolicy.guard(sim, guard, false), "short committed defensive stance")
	sim.tick_n = until
	runner.check(not CombatPolicy.guard(sim, guard, true), "defense must recover despite ongoing threat")
	sim.tick_n = next
	runner.check(CombatPolicy.guard(sim, guard, true), "guard available again")
	var legacy := _sim(1, C.FIELD_COURT, false)
	runner.check(CombatPolicy.guard(legacy, legacy.players[3], true), "legacy CPU-only guard unchanged")


func test_combat_ai_fire_checks_open_lane_and_speed_checks_contest() -> void:
	var sim := _sim(1)
	var shooter := sim.players[2] as SimPlayer
	shooter.pos = Vector2(7.0, 0.0)
	sim.ball.owner = shooter.index
	sim.ball.pos = C.v3(shooter.pos, C.BALL_R)
	# A nearby opponent covers all three shot rays before they diverge.
	var rival := sim.players[7] as SimPlayer
	rival.pos = Vector2(7.6, 0.0)
	runner.check(not TeamAI.street_carrier_power(sim, shooter, 7.0, 0.6), "blocked fire shot not forced")
	runner.check(shooter.power_energy == C.POWER_START, "blocked lane costs nothing")
	rival.pos = Vector2(-10.0, 4.0)
	runner.check(TeamAI.street_carrier_power(sim, shooter, 7.0, 10.0), "open fire shot allowed")
	runner.check(shooter.pending_kind == "fire_shot", "actual special shot uses normal windup")
	var runner_player := sim.players[1] as SimPlayer
	runner_player.pos = Vector2.ZERO
	sim.ball.owner = -1
	sim.ball.pos = Vector3(7.0, C.BALL_R, 0.0)
	for obj in sim.team_players(1, true):
		(obj as SimPlayer).pos = Vector2(-13.0, 4.0)
	runner.check(not CombatPolicy.useful_speed_chase(sim, runner_player, 7.0), "uncontested ball does not need a power")
	rival.pos = Vector2(14.0, 0.0)
	runner.check(CombatPolicy.useful_speed_chase(sim, runner_player, 7.0), "close race can justify speed")


func test_verified_pass_energy_and_power_status() -> void:
	var sim := _sim()
	var from := sim.players[1] as SimPlayer
	var to := sim.players[2] as SimPlayer
	from.pos = Vector2.ZERO
	to.pos = Vector2(4, 0)
	sim.ball.owner = from.index
	sim.ball.pos = C.v3(from.pos, C.BALL_R)
	sim.pass_to(from, to)
	runner.check(sim.verified_pass_from(to) == -1, "unreleased pass earns nothing")
	sim._release_kick(from, from.pending_v, from.pending_kind)
	runner.check(sim.verified_pass_from(to) == from.index, "released pass is eligible")
	sim.touch_id += 1
	sim._gain(to)
	runner.check(from.power_energy == C.POWER_START and to.power_energy == C.POWER_START, "deflected or interrupted pass cannot earn energy")
	from.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = from.index
	sim.ball.pos = C.v3(from.pos, C.BALL_R)
	sim.pass_to(from, to)
	sim._release_kick(from, from.pending_v, from.pending_kind)
	sim._gain(to)
	runner.check(from.power_energy == C.POWER_START + C.POWER_PASS_GAIN and to.power_energy == C.POWER_START + C.POWER_PASS_GAIN * 0.5, "clean reception rewarded")
	var energy := to.power_energy
	sim._gain(to)
	runner.check(to.power_energy == energy, "duplicate gain cannot pay again")
	to.blocking = true
	runner.check(sim.power_status(to) == "guard" and not sim.try_power(to), "HUD and actual guard restriction agree")
	to.blocking = false
	runner.check(sim.power_status(to) == "ready", "owned fire power ready")
	sim.ball.owner = -1
	runner.check(sim.power_status(to) == "ball", "fire requires possession")
	sim.phase = C.PH_TRAFFIC
	runner.check(sim.power_status(to) == "state", "traffic disallows activation")
