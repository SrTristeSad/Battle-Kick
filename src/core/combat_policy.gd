class_name CombatPolicy
extends RefCounted
## Tactical pacing only. These values do not change damage, speed, hit reach,
## resistance, power gain, or the human's ability cooldowns.
## Indices: easy / normal / hard / pro.

const PROFILES := [
	{"reaction": 0.50, "attack_gap": 1.85, "power_gap": 5.0, "reserve": 44.0, "guard_threshold": 45.0, "guard_time": 0.30, "guard_rest": 1.15, "fire_lane": 1.15},
	{"reaction": 0.33, "attack_gap": 1.35, "power_gap": 3.8, "reserve": 36.0, "guard_threshold": 65.0, "guard_time": 0.40, "guard_rest": 0.90, "fire_lane": 0.95},
	{"reaction": 0.22, "attack_gap": 0.95, "power_gap": 2.9, "reserve": 31.0, "guard_threshold": 74.0, "guard_time": 0.48, "guard_rest": 0.75, "fire_lane": 0.78},
	{"reaction": 0.14, "attack_gap": 0.75, "power_gap": 2.2, "reserve": 28.0, "guard_threshold": 82.0, "guard_time": 0.55, "guard_rest": 0.60, "fire_lane": 0.68},
]


static func interactive(sim: MatchSim) -> bool:
	return sim.street_combat and not sim.practice and not sim.humans.is_empty()


static func profile(sim: MatchSim, p: SimPlayer) -> Dictionary:
	return PROFILES[clampi(int(sim.difficulty[p.team]), 0, 3)]


static func ticks(seconds: float) -> int:
	return maxi(1, ceili(seconds / C.TICK))


static func read_attack(sim: MatchSim, p: SimPlayer, target: int) -> bool:
	if not interactive(sim):
		return true
	# The same opponent must remain a plausible target across consecutive
	# simulation ticks. Changing target, losing contact, or switching control
	# cannot transfer a completed read to a fresh encounter.
	if p.ai_attack_target != target or p.ai_attack_last_tick < sim.tick_n - 1:
		p.ai_attack_target = target
		p.ai_attack_seen_tick = sim.tick_n
	p.ai_attack_last_tick = sim.tick_n
	return sim.tick_n - p.ai_attack_seen_tick >= ticks(float(profile(sim, p)["reaction"]))


static func attack_ready(sim: MatchSim, p: SimPlayer) -> bool:
	return not interactive(sim) or sim.tick_n >= int(sim.ai_next_attack_tick[p.team])


static func try_attack(sim: MatchSim, p: SimPlayer, target: int) -> bool:
	if not attack_ready(sim, p) or not sim.try_combat_attack(p, target):
		return false
	if interactive(sim):
		sim.ai_next_attack_tick[p.team] = sim.tick_n + ticks(float(profile(sim, p)["attack_gap"]))
		p.ai_attack_target = -1
		p.ai_attack_seen_tick = -1
	return true


static func power_ready(sim: MatchSim, p: SimPlayer) -> bool:
	return p.human < 0 and sim.power_status(p) == "ready" and (not interactive(sim) or sim.tick_n >= int(sim.ai_next_power_tick[p.team]))


static func try_power(sim: MatchSim, p: SimPlayer, aim_z: float = 999.0) -> bool:
	if not power_ready(sim, p) or not sim.try_power(p, Vector2.ZERO, aim_z):
		return false
	if interactive(sim):
		sim.ai_next_power_tick[p.team] = sim.tick_n + ticks(float(profile(sim, p)["power_gap"]))
	return true


static func guard(sim: MatchSim, p: SimPlayer, threatened: bool) -> bool:
	if not interactive(sim):
		return threatened
	# A short committed guard and a recovery interval, rather than holding
	# guard indefinitely while an opponent refuses to attack into it.
	if sim.tick_n < p.ai_guard_until_tick:
		return true
	if not threatened or sim.tick_n < p.ai_guard_next_tick:
		return false
	var cfg := profile(sim, p)
	p.ai_guard_until_tick = sim.tick_n + ticks(float(cfg["guard_time"]))
	p.ai_guard_next_tick = p.ai_guard_until_tick + ticks(float(cfg["guard_rest"]))
	return true


static func useful_speed_chase(sim: MatchSim, p: SimPlayer, distance: float) -> bool:
	if not interactive(sim):
		return true
	if sim.ball.owner >= 0:
		var carrier := sim.players[sim.ball.owner] as SimPlayer
		# Pursue a moving opponent or a dangerous break. Do not spend a speed
		# boost merely to approach an opponent waiting in the middle.
		var away := (carrier.pos - p.pos).normalized()
		return carrier.team != p.team and (carrier.vel.dot(away) > 0.5 or carrier.pos.distance_to(sim.own_goal(p.team)) < (6.0 if sim.field_type == C.FIELD_STREET else 10.0))
	if sim.pass_target >= 0 and (sim.players[sim.pass_target] as SimPlayer).team == p.team:
		return false
	var normal_time := distance / maxf(p.max_speed(), 0.1)
	var boost := C.STREET_POWER_SPEED_MUL if sim.field_type == C.FIELD_STREET else C.POWER_SPEED_MUL
	var boosted_time := normal_time / boost
	var rival_time := INF
	for obj in sim.team_players(1 - p.team, true):
		var rival := obj as SimPlayer
		if rival.can_act():
			rival_time = minf(rival_time, rival.pos.distance_to(sim.ball_flat()) / maxf(rival.max_speed(), 0.1))
	# Spend only on a plausibly contested race that the extra pace can help.
	return rival_time >= boosted_time - 0.45 and rival_time <= normal_time + 0.50


static func useful_speed_dribble(sim: MatchSim, p: SimPlayer) -> bool:
	if not interactive(sim):
		return true
	var direction := p.ai_run_dir.normalized()
	if direction.length_squared() < 0.01:
		direction = (sim.goal_pos(p.team) - p.pos).normalized()
	var ahead := p.pos + direction * 2.5
	if absf(ahead.x) > sim.half_length() - C.PLAYER_R or absf(ahead.y) > sim.half_width() - C.PLAYER_R:
		return false
	return direction.x * sim.attack_dir(p.team) > 0.25 and TeamAI.live_lane(sim, p.pos, ahead, p.team) >= 1.0
