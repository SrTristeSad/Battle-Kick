extends RefCounted
var runner


func test_fx_profiles_bound_sparks_rings_trail_and_lights() -> void:
	runner.check(MatchFx.profile({}, false) == MatchFx.FULL and MatchFx.profile({}, true) == MatchFx.REDUCED, "auto follows graphics profile")
	runner.check(MatchFx.profile({"visual_fx": "reduced"}, false) == MatchFx.REDUCED and MatchFx.profile({"visual_fx": "minimal"}, true) == MatchFx.MINIMAL, "explicit profiles")
	for quality in [MatchFx.MINIMAL, MatchFx.REDUCED, MatchFx.FULL]:
		var fx := MatchFx.new()
		fx.build(quality)
		runner.check(fx.capacity == MatchFx.spark_budget(quality) and fx.rings.size() == MatchFx.ring_budget(quality), "fixed allocation")
		runner.check((fx.glow != null) == (quality == MatchFx.FULL), "only full uses light")
		if fx.glow != null:
			runner.check(not fx.glow.shadow_enabled and fx.glow.omni_range <= 3.0, "bounded light")
		fx.free()


func test_fx_pool_prioritizes_important_impacts_and_releases_all() -> void:
	for quality in [MatchFx.REDUCED, MatchFx.FULL]:
		var fx := MatchFx.new()
		fx.build(quality)
		for i in 10:
			fx.burst(Vector3(0, 1, 0), Color.ORANGE, 48, 2.0, 3)
		runner.check(fx.particles.size() == fx.capacity, "spark pool never grows")
		fx.burst(Vector3(0, 1, 0), Color.WHITE, 24, 2.0, 1)
		for row in fx.particles:
			runner.check(int(row["priority"]) == 3, "low priority cannot displace strong impact")
		fx.pulse(Vector3.ZERO, Color.ORANGE, 1.0, 3)
		fx.illuminate(Vector3.ZERO, Color.ORANGE, 10.0)
		fx.advance(0.05)
		runner.check(fx.spark_view.visible and fx.spark_view.multimesh.visible_instance_count == fx.capacity, "active batch")
		if fx.glow != null:
			runner.check(fx.glow.light_energy <= 0.65, "no excessive flash")
		for i in 6:
			fx.advance(0.1)
		runner.check(fx.particles.is_empty() and not fx.spark_view.visible, "particles expire")
		for ring in fx.rings:
			runner.check(not ring.visible, "rings expire")
		if fx.glow != null:
			runner.check(not fx.glow.visible, "light expires")
		fx.burst(Vector3(0, 1, 0), Color.CYAN, 12, 2.0, 2)
		fx.pulse(Vector3.ZERO, Color.CYAN, 1.0, 2)
		fx.advance(0.05)
		fx.clear()
		runner.check(fx.particles.is_empty() and not fx.spark_view.visible, "transition clears all")
		for ring in fx.rings:
			runner.check(not ring.visible, "no stale ring")
		fx.free()


func test_fx_consumes_real_events_without_modifying_simulation() -> void:
	var pair := TeamFactory.quick_pair(285)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET, "street_combat": true})
	var fx := MatchFx.new()
	fx.build(MatchFx.FULL)
	var rng := sim.rng.state
	var touch := sim.touch_id
	var score := sim.score.duplicate()
	var pos := sim.ball.pos
	fx.present_events([{"type": "kick", "kind": "pass", "power": 22.0, "by": 1}], sim)
	runner.check(fx.particles.is_empty(), "normal pass stays clean")
	fx.present_events([{"type": "kick", "kind": "fire_shot", "power": 32.0, "by": 2}, {"type": "fire_shot", "by": 2}], sim)
	runner.check(fx.particles.size() == 18, "special release uses one burst")
	runner.check(sim.rng.state == rng and sim.touch_id == touch and sim.score == score and sim.ball.pos == pos, "presentation cannot affect gameplay")
	fx.present_events([{"type": "traffic_begin"}], sim)
	runner.check(fx.particles.is_empty(), "traffic removes impacts")
	fx.free()


func test_fire_trail_profiles_and_discontinuity() -> void:
	for quality in [MatchFx.MINIMAL, MatchFx.REDUCED, MatchFx.FULL]:
		var ball := BallView.new()
		ball.build(C.FIELD_STREET, quality)
		runner.check(ball.trail.size() == MatchFx.trail_budget(quality), "trail node budget")
		ball.show_at(Vector3(0, 0.5, 0), Vector3.RIGHT, 0.0)
		ball.set_fire(true)
		for i in range(1, 15):
			ball.show_at(Vector3(float(i) * 0.4, 0.5, 0), Vector3.RIGHT * 14.0, 0.035)
			ball.set_fire(true, 0.035)
		runner.check(not ball.fire_history.is_empty() and ball.fire_history.size() <= ball.trail.size(), "bounded sampled trajectory")
		ball.show_at(Vector3(-20, 0.5, 0), Vector3.ZERO, 0.0)
		ball.set_fire(true, 0.035)
		runner.check(ball.fire_history.is_empty(), "teleport never connects trail")
		ball.set_fire(false)
		runner.check(not ball.fire_enabled and not ball.ball_material.emission_enabled and ball.fire_history.is_empty(), "fire off clears presentation")
		ball.free()


func test_ability_fx_keeps_core_halo_in_every_profile() -> void:
	for kind in [C.POWER_STRENGTH, C.POWER_SPEED, C.POWER_FIRE]:
		for quality in [MatchFx.MINIMAL, MatchFx.REDUCED, MatchFx.FULL]:
			var fx := AbilityFx.new()
			fx.build(kind, true, quality)
			fx.present(true, 4.0, 0.04)
			runner.check(fx.visible and fx.halo.visible, "core power marker retained")
			runner.check(fx.accents.size() == (0 if quality == MatchFx.MINIMAL else (2 if quality == MatchFx.REDUCED else 4)), "quality-specific accents")
			fx.present(false, 0.0, 0.0)
			runner.check(not fx.visible and fx.elapsed == 0.0, "disabled power clears presentation")
			fx.free()


func test_special_impacts_use_recorded_positions_and_existing_surface_budget() -> void:
	for surface: int in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
		var pair := TeamFactory.quick_pair(722)
		var sim := MatchSim.new()
		sim.setup(pair[0], pair[1], {"field_type": C.FIELD_STREET, "surface_type": surface, "street_combat": true})
		var fx := MatchFx.new()
		fx.build(MatchFx.FULL)
		var at := Vector3(2.0, 0.06, 1.0)
		var rng := sim.rng.state
		sim.ball.pos = Vector3(-5, 1, -4)
		fx.present_events([{"type": "skill", "by": 1, "dribble": true, "position": at, "velocity": Vector3.RIGHT}], sim)
		runner.check(fx.particles.size() == 6, "successful dribble uses modest dust")
		for row in fx.particles:
			runner.check(row["pos"] == at and row["dust"] and row["priority"] == 0, "dust stays at recorded contact")
		fx.clear()
		fx.present_events([{"type": "save", "by": 6, "catch": false, "position": at + Vector3.UP, "velocity": Vector3.RIGHT * 20, "speed": 20.0}], sim)
		runner.check(fx.particles.size() == 12 and fx.particles[0]["pos"] == at + Vector3.UP, "parry uses recorded pre-deflection contact")
		fx.present_events([{"type": "combat_hit", "by": 1, "victim": 7, "empowered": true, "blocked": false, "position": at}], sim)
		runner.check(fx.particles.size() == 28, "powered contact gets distinct burst")
		runner.check(sim.rng.state == rng and sim.ball.pos == Vector3(-5, 1, -4), "no physics or RNG changes")
		fx.free()
	runner.check(MatchFx.surface_tint(C.FIELD_STREET, C.SURFACE_DIRT) != MatchFx.surface_tint(C.FIELD_STREET, C.SURFACE_ASPHALT), "surface dust differentiated")


func test_crowd_chooses_one_dominant_event_and_correct_team() -> void:
	var pair := TeamFactory.quick_pair(733)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {})
	var cues := [{"type": "goal", "team": 0}, {"type": "save", "by": 6, "catch": false}, {"type": "post"}, {"type": "cross", "by": 7}]
	var first := MatchFx.crowd_cue(cues, sim)
	cues.reverse()
	var last := MatchFx.crowd_cue(cues, sim)
	runner.check(first == last and first["team"] == 0 and first["amount"] == 1.0, "goal takes precedence in either ordering")
	var save := MatchFx.crowd_cue([{"type": "save", "by": 6, "catch": false}], sim)
	runner.check(save["team"] == 1 and save["amount"] > 0.0, "correct keeper team")
	runner.check(MatchFx.crowd_cue([{"type": "post"}], sim)["team"] == -1, "neutral post reaction")
	runner.check(MatchFx.crowd_cue([{"type": "kick", "kind": "pass"}], sim)["amount"] == 0.0, "routine pass does not trigger crowd")
