class_name MatchCelebration
extends RefCounted
## Goal reactions share the recorded animation subtype, so replays use
## the same reactions. End-of-match ceremony is purely presentation.

static func leader(sim: MatchSim, team: int, scorer: int, own: bool) -> int:
	if not own and scorer >= 0 and scorer < sim.players.size():
		var p := sim.players[scorer] as SimPlayer
		if p.active and p.team == team and p.state != C.ST_DOWN:
			return scorer
	var selected := -1
	var distance := INF
	for obj in sim.players:
		var p := obj as SimPlayer
		if not p.active or p.team != team or p.state == C.ST_DOWN or p.is_gk():
			continue
		var candidate := p.pos.distance_squared_to(sim.ball_flat())
		if candidate < distance:
			distance = candidate
			selected = p.index
	return selected


static func leader_style(kind: int) -> bool:
	return kind in [0, 1, 2, C.CELEBRATE_FIST, C.CELEBRATE_ARMS]


static func procedural_leader(kind: int) -> bool:
	return kind in [C.CELEBRATE_FIST, C.CELEBRATE_ARMS]


static func selected_style(kind: int) -> int:
	return kind if leader_style(kind) else clampi(kind, 0, 2)


static func contextual_style(choice: int, late_lead: bool, overtime: bool) -> int:
	# No additional random draw, score change or stoppage.
	if overtime:
		return C.CELEBRATE_ARMS
	if late_lead:
		return C.CELEBRATE_FIST
	return selected_style(choice)


static func support_arms(number: int, remaining: float) -> Vector2:
	var elapsed := C.GOAL_PAUSE - clampf(remaining, 0.0, C.GOAL_PAUSE)
	var wave := 0.12 * sin(elapsed * 8.0 + float(number % 5) * 0.55)
	match posmod(number, 3):
		0: return Vector2(1.38 + wave, 1.38 - wave)
		1: return Vector2(0.95 + wave, 1.55 - wave)
	return Vector2(1.55 + wave, 0.95 - wave)


static func leader_arms(kind: int, number: int, remaining: float) -> Vector2:
	var elapsed := C.GOAL_PAUSE - clampf(remaining, 0.0, C.GOAL_PAUSE)
	if kind == C.CELEBRATE_ARMS:
		var sway := sin(elapsed * 4.0) * 0.08
		return Vector2(0.92 + sway, 0.92 - sway)
	if kind == C.CELEBRATE_FIST:
		var pump := 1.20 + 0.30 * sin(elapsed * 9.0)
		return Vector2(pump, 0.35) if number % 2 == 0 else Vector2(0.35, pump)
	return Vector2.ZERO


static func goal_reaction(p: SimPlayer, team: int, scorer: int, own: bool, selected: int, choice: int) -> int:
	if p.team == team:
		return selected_style(choice) if p.index == selected else C.CELEBRATE_SUPPORT
	if own and p.index == scorer:
		return C.CELEBRATE_OWN_GOAL
	return C.CELEBRATE_DISAPPOINT


static func support_target(sim: MatchSim, p: SimPlayer, spot: Vector2) -> Vector2:
	# Distinct slots around the leader rather than all players converging
	# on the same point. Keep the celebration away from pitch boundaries.
	var angle := TAU * float(p.slot) / 6.0
	var target := spot + Vector2.from_angle(angle) * 1.8
	return Vector2(clampf(target.x, -sim.half_length() + C.PLAYER_R, sim.half_length() - C.PLAYER_R),
		clampf(target.y, -sim.half_width() + C.PLAYER_R, sim.half_width() - C.PLAYER_R))


static func reaction_strength(remaining: float) -> float:
	var elapsed := C.GOAL_PAUSE - clampf(remaining, 0.0, C.GOAL_PAUSE)
	return smoothstep(0.0, 0.35, elapsed)


static func finale_enabled(sim: MatchSim, settings: Dictionary, cfg: Dictionary = {}) -> bool:
	return not sim.practice and not sim.humans.is_empty() and bool(cfg.get("finale", settings.get("match_finale", true)))


static func champion(sim: MatchSim, cfg: Dictionary) -> bool:
	return sim.phase == C.PH_FULLTIME and sim.winner() >= 0 and bool(cfg.get("career_final", false)) and not sim.practice


static func finale_title(sim: MatchSim, cfg: Dictionary) -> String:
	if champion(sim, cfg):
		return "CAMPEÃO DA COPA PITCHBOX" if bool(cfg.get("career_cup_final", false)) else "CAMPEÃO DA DIVISÃO"
	return "EMPATE" if sim.winner() < 0 else "VITÓRIA"


static func finale_duration(sim: MatchSim, cfg: Dictionary) -> float:
	return 4.2 if champion(sim, cfg) else 2.6


static func finale_reaction(p: SimPlayer, winner: int) -> int:
	if winner < 0:
		return -1
	return C.CELEBRATE_SUPPORT if p.team == winner else C.CELEBRATE_DISAPPOINT
