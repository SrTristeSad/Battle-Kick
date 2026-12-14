extends RefCounted

var runner

func _sim(enabled: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(42)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"street_combat": enabled})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-15, -10)
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	a.pos = Vector2.ZERO
	a.facing = Vector2.RIGHT
	b.pos = Vector2.RIGHT
	b.facing = Vector2.LEFT
	return sim

func test_hit_and_cooldown() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	runner.check(sim.try_combat_attack(a), "attack should start")
	runner.check(is_equal_approx(b.resistance, C.COMBAT_MAX - C.COMBAT_HIT), "hit must reduce resistance")
	runner.check(not sim.try_combat_attack(a), "cooldown must prevent spam")
	runner.check(not sim.fouls_on, "street rules disable fouls")

func test_block_reduces_damage() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.blocking = true
	sim.try_combat_attack(a)
	runner.check(is_equal_approx(b.resistance, C.COMBAT_MAX - C.COMBAT_HIT * C.COMBAT_BLOCK_MUL), "frontal block reduces damage")

func test_knockdown_releases_ball_and_protects() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.resistance = 1.0
	sim.ball.owner = b.index
	sim.try_combat_attack(a)
	runner.check(b.state == C.ST_DOWN and sim.ball.owner == -1, "downed carrier drops ball")
	runner.check(b.combat_protected(), "downed player protected")
	b.combat_tick(2.0)
	b.set_state(C.ST_RUN, 0.0)
	runner.check(b.combat_protected(), "recovery grace remains")
	b.combat_tick(C.COMBAT_GRACE + 0.1)
	runner.check(not b.combat_protected(), "grace expires")

func test_classic_mode_and_keeper_protection() -> void:
	var classic := _sim(false)
	runner.check(not classic.try_combat_attack(classic.players[1]), "classic mode unchanged")
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.pos = Vector2(10, 10)
	var keeper := sim.players[6] as SimPlayer
	keeper.pos = Vector2.RIGHT
	keeper.set_state(C.ST_HOLD, 0.0)
	sim.try_combat_attack(a)
	runner.check(is_equal_approx(keeper.resistance, C.COMBAT_MAX), "keeper holding ball is protected")

func test_regeneration_and_miss() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.pos = Vector2(-5, 0)
	sim.try_combat_attack(a)
	runner.check(is_equal_approx(b.resistance, C.COMBAT_MAX), "out of range is a miss")
	a.combat_tick(C.COMBAT_REGEN_DELAY + 1.0)
	runner.check(is_equal_approx(a.resistance, C.COMBAT_MAX), "resistance recovers")


func test_hit_reaction_interrupts_fire_shot_without_dropping_ball() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.power_kind = C.POWER_FIRE
	sim.ball.owner = b.index
	sim.ball.pos = C.v3(b.pos, C.BALL_R)
	runner.check(sim.try_power(b) and b.pending_kind == "fire_shot", "carrier prepares a fire shot")
	var energy := b.power_energy
	var cooldown := b.power_cd
	runner.check(sim.try_combat_attack(a), "opponent hits during windup")
	runner.check(b.state == C.ST_STAGGER and not b.can_act(), "unblocked hit briefly interrupts actions")
	runner.check(b.kick_t == 0.0 and b.pending_kind.is_empty() and not sim.shot_live, "pending shot cancelled")
	runner.check(sim.ball.owner == b.index and b.power_energy == energy and b.power_cd == cooldown, "ball stays owned and ability cost is not refunded")
	var interrupted := false
	for e in sim.events:
		if e["type"] == "combat_stagger":
			interrupted = bool(e["special"]) and bool(e["interrupted"])
	runner.check(interrupted, "interruption has explicit event")
	sim._update_state(b, C.COMBAT_STAGGER_TIME + 0.01)
	runner.check(b.state == C.ST_RUN and sim.ball.owner == b.index, "player recovers without delayed shot")


func test_stagger_grace_and_guarded_hit() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[7] as SimPlayer
	b.blocking = true
	sim.try_combat_attack(a)
	runner.check(b.state == C.ST_RUN and b.blocking and b.combat_guard_t == 0.0, "guard avoids stagger")
	b.blocking = false
	a.combat_cd = 0.0
	sim.try_combat_attack(a)
	runner.check(b.state == C.ST_STAGGER and b.combat_protected(), "hit reaction prevents chain stun")
	var resistance := b.resistance
	a.combat_cd = 0.0
	sim.try_combat_attack(a)
	runner.check(b.resistance == resistance, "immediate repeated hit is ignored")
	sim._update_state(b, C.COMBAT_STAGGER_TIME + 0.01)
	b.combat_tick(C.COMBAT_HIT_GRACE + 0.01)
	runner.check(b.can_act() and not b.combat_protected(), "normal combat resumes")


func test_powered_hit_and_explicit_carrier_target() -> void:
	var sim := _sim()
	var a := sim.players[3] as SimPlayer
	var b := sim.players[7] as SimPlayer
	var closer := sim.players[8] as SimPlayer
	(sim.players[1] as SimPlayer).pos = Vector2(-15, -10)
	a.pos = Vector2.ZERO
	a.facing = Vector2.RIGHT
	b.pos = Vector2(1.4, 0)
	closer.pos = Vector2(0.9, 0)
	a.power_kind = C.POWER_STRENGTH
	runner.check(sim.try_power(a), "strength activated")
	sim.try_combat_attack(a, b.index)
	runner.check(b.state == C.ST_STAGGER and is_equal_approx(b.state_t, C.COMBAT_STRONG_STAGGER_TIME), "empowered hit has stronger reaction")
	runner.check(closer.resistance == C.COMBAT_MAX, "specific target avoids hitting another nearby player")
