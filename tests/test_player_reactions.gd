extends RefCounted
var runner


func _sim(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(837)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-8, -3)
		p.vel = Vector2.ZERO
		p.facing = Vector2.RIGHT
		p.touch_cd = 0.0
		p.set_state(C.ST_RUN, 0.0)
	(sim.players[1] as SimPlayer).pos = Vector2.ZERO
	sim.events.clear()
	return sim


func _event(sim: MatchSim, kind: String) -> Dictionary:
	for e in sim.events:
		if e["type"] == kind:
			return e
	return {}


func test_receive_event_distinguishes_ground_and_high_ball() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for height: float in [C.BALL_R, 1.1]:
			var sim := _sim(field)
			sim.ball.owner = -1
			sim.ball.pos = Vector3(0.2, height, 0.3)
			sim.ball.vel = Vector3(-7.0, -0.5, 0.0)
			sim.pass_target = 1
			sim._acquire()
			var ev := _event(sim, "receive")
			runner.check(sim.ball.owner == 1 and not ev.is_empty(), "real reception emits visual event")
			if not ev.is_empty():
				runner.check(is_equal_approx(float(ev["height"]), height) and is_equal_approx(float(ev["speed"]), 7.0), "incoming height and speed preserved")
				runner.check(absf(float(ev["side"])) > 0.1, "receive side recorded before possession changes")
				var profile := PlayerView.reception_profile(float(ev["height"]), float(ev["speed"]), float(ev["side"]))
				runner.check(profile["chest"] == (height > 0.85), "separate chest and foot reactions")
			runner.check(sim.ball.vel == Vector3.ZERO, "original ball capture unchanged")


func test_no_receive_animation_on_deflection_or_first_time_shot() -> void:
	var sim := _sim(C.FIELD_COURT)
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.2, C.BALL_R, 0)
	sim.ball.vel = Vector3(-30, 0, 0)
	sim._acquire()
	runner.check(_event(sim, "receive").is_empty() and not _event(sim, "deflect").is_empty(), "hard deflection is not a reception")
	sim = _sim(C.FIELD_COURT)
	var p := sim.players[1] as SimPlayer
	p.buffer(C.ACT_SHOOT, Vector2.RIGHT)
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.2, C.BALL_R, 0)
	sim.ball.vel = Vector3(-4, 0, 0)
	sim._acquire()
	runner.check(_event(sim, "receive").is_empty() and not _event(sim, "kick").is_empty(), "first-time kick keeps its own pose")


func test_feint_side_and_combat_contact_metadata() -> void:
	for direction in [Vector2.UP, Vector2.DOWN]:
		var sim := _sim(C.FIELD_STREET)
		var p := sim.players[1] as SimPlayer
		sim.ball.owner = p.index
		runner.check(sim.try_skill(p, direction), "valid directional feint")
		var ev := _event(sim, "skill")
		runner.check(not ev.is_empty() and bool(ev.get("dribble", false)), "ball cut recorded")
		runner.check(is_equal_approx(float(ev.get("side", 0.0)), Vector2.RIGHT.orthogonal().dot(direction)), "side measured before facing turns")
	var sim := _sim(C.FIELD_STREET)
	var a := sim.players[1] as SimPlayer
	var rival := sim.players[7] as SimPlayer
	rival.pos = Vector2(1.0, 0)
	runner.check(sim.try_combat_attack(a), "attack starts")
	runner.check(bool(_event(sim, "combat_attack").get("contact", false)) and not _event(sim, "combat_hit").is_empty(), "contact aligned with physical hit")
	sim = _sim(C.FIELD_STREET)
	runner.check(sim.try_combat_attack(sim.players[1]), "miss still consumes attack")
	runner.check(not bool(_event(sim, "combat_attack").get("contact", true)) and _event(sim, "combat_hit").is_empty(), "miss does not pretend to hit")


func test_reaction_profiles_and_transient_reset() -> void:
	var foot := PlayerView.reception_profile(C.BALL_R, 100.0, -0.3)
	var chest := PlayerView.reception_profile(1.2, 5.0, 0.3)
	runner.check(not foot["chest"] and chest["chest"], "distinct visual profiles")
	runner.check(foot["strength"] == 1.0 and chest["duration"] > foot["duration"], "bounded reaction strength and longer chest trap")
	runner.check(PlayerView.reaction_side(0.0, -1.0) == -1.0, "stable fallback foot")
	runner.check(is_equal_approx(PlayerView.strike_amount(PlayerView.COMBAT_SWING_TIME, true), 1.0), "hit starts at contact")
	runner.check(is_zero_approx(PlayerView.strike_amount(PlayerView.COMBAT_SWING_TIME, false)), "miss starts with windup")
	runner.check(is_zero_approx(PlayerView.strike_amount(0.0, true)), "contact recovers")
	var view := PlayerView.new()
	view.begin_receive(1.1, 10.0, 0.2)
	runner.check(view.receive_t > 0.0 and view.receive_chest, "receive starts independently of locomotion")
	view.begin_feint(-0.5, true)
	runner.check(view.receive_t == 0.0 and view.feint_side < 0.0 and view.feint_dribble, "feint supersedes reception")
	view.begin_combat_swing(true)
	view.begin_guard_recoil()
	view.skill_visual = 0.1
	view.clear_transient_pose()
	runner.check(view.receive_t == 0.0 and view.skill_visual == 0.0 and view.combat_swing_t == 0.0 and not view.combat_contact and view.combat_guard_recoil == 0.0, "interruption resets transient presentation")
	view.free()
