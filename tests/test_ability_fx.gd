extends RefCounted
var runner


func test_power_fx_indicators_and_reuse() -> void:
	for kind in C.POWER_NAMES.size():
		var fx := AbilityFx.new()
		fx.build(kind, true)
		runner.check(not fx.visible and fx.accents.size() == 4, "small pooled street effect in full profile")
		var count := fx.get_child_count()
		fx.present(true, 6.0, 0.016)
		runner.check(fx.visible and fx.elapsed > 0.0 and fx.halo.visible, "active power indicator")
		for part in fx.accents:
			runner.check(part.visible, "active accents visible")
		fx.present(true, 0.0, 0.016)
		if kind == C.POWER_SPEED:
			runner.check(not fx.accents[0].visible, "no speed streak when stationary")
		fx.present(false, 0.0, 0.016)
		runner.check(not fx.visible and fx.elapsed == 0.0 and fx.get_child_count() == count, "clean and reuse on interruption")
		fx.free()


func test_fire_trail_follows_actual_ball_and_resets() -> void:
	var ball := BallView.new()
	ball.build()
	runner.check(ball.trail.size() == BallView.TRAIL_COUNT, "fixed trail pool")
	ball.show_at(Vector3(0, 0.4, 0), Vector3.ZERO, 0)
	ball.set_fire(true)
	for i in range(1, 31):
		ball.show_at(Vector3(float(i) * 0.42, 0.4, 0), Vector3(25, 0, 0), 1.0 / 60.0)
		ball.set_fire(true, 1.0 / 60.0)
	runner.check(ball.ball_material.emission_enabled and ball.fire_history.size() == BallView.TRAIL_COUNT, "bounded flame trail")
	var visible_count := 0
	for part in ball.trail:
		if part.visible:
			visible_count += 1
			runner.check(part.position.x <= ball.mesh.position.x and absf(part.position.y - 0.4) < 0.01, "trail follows real path behind ball")
	runner.check(visible_count > 3, "multiple trail segments")
	ball.set_fire(false)
	runner.check(ball.fire_history.is_empty() and not ball.ball_material.emission_enabled, "fire clears on stop")
	for part in ball.trail:
		runner.check(not part.visible, "all segments hidden")
	ball.set_fire(true)
	ball.show_at(Vector3(-12, 0.4, 0), Vector3.ZERO, 0)
	ball.set_fire(true, 1.0 / 60.0)
	runner.check(ball.fire_history.is_empty(), "no streak across teleport")
	ball.free()


func test_fire_event_carries_its_own_touch_id() -> void:
	var teams := TeamFactory.quick_pair(61)
	var sim := MatchSim.new()
	sim.setup(teams[0], teams[1], {"street_combat": true})
	sim.phase = C.PH_PLAY
	var p := sim.players[2] as SimPlayer
	p.power_kind = C.POWER_FIRE
	sim.ball.owner = p.index
	sim.ball.pos = C.v3(p.pos, C.BALL_R)
	sim._release_kick(p, Vector3(24, 0, 0), "fire_shot")
	var found := false
	for e in sim.events:
		if e["type"] == "fire_shot":
			found = true
			runner.check(int(e["touch_id"]) == sim.touch_id, "fire is tied to originating touch")
	runner.check(found, "fire release event exists")
