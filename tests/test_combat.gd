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
