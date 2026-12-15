extends RefCounted
var runner


func test_fps_profiles_preserve_physics() -> void:
	var ticks := Engine.physics_ticks_per_second
	runner.check(Game.fps_cap("auto", true) == 60 and Game.fps_cap("auto", false) == 0, "mobile cap and desktop default")
	for fps: int in [30, 45, 60, 120]:
		runner.check(Game.fps_cap(str(fps), true) == fps and Game.fps_cap(fps, false) == fps, "explicit render target")
	runner.check(Game.fps_cap("unlimited", true) == 0, "unlimited render")
	runner.check(Game.fps_cap("invalid", true) == 60, "invalid settings use safe default")
	runner.check(Engine.physics_ticks_per_second == ticks, "physics rate unchanged")


func _reference_prediction(ball: SimBall, n: int, dt: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var p := ball.pos
	var v := ball.vel
	for i in n:
		v.y -= C.GRAVITY * dt
		v *= 1.0 - C.BALL_AIR_DRAG * dt
		p += v * dt
		if p.y < C.BALL_R:
			p.y = C.BALL_R
			if v.y < -1.5:
				v.y = -v.y * ball.floor_restitution()
			else:
				v.y = 0.0
		if p.y <= C.BALL_R + 0.001 and v.y == 0.0:
			var h := Vector2(v.x, v.z)
			var speed := h.length()
			if speed > 0.0:
				h = h / speed * maxf(0.0, speed - ball.roll_decel() * dt)
				v.x = h.x
				v.z = h.y
		p.x = clampf(p.x, -C.field_half_length(ball.field_type) + 0.3, C.field_half_length(ball.field_type) - 0.3)
		p.z = clampf(p.z, -C.field_half_width(ball.field_type) + 0.3, C.field_half_width(ball.field_type) - 0.3)
		out.append(p)
	return out


func test_prediction_keeps_original_trajectory() -> void:
	var ball := SimBall.new()
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		ball.field_type = field
		for surface in [C.SURFACE_ASPHALT, C.SURFACE_DIRT]:
			ball.surface_type = surface
			for velocity: Vector3 in [Vector3.ZERO, Vector3(11, 0, 2), Vector3(15, 8, -4), Vector3(-30, -8, 22)]:
				ball.pos = Vector3(2, C.BALL_R + 0.1, -1)
				ball.vel = velocity
				var expected := _reference_prediction(ball, 40, 0.05)
				var actual := ball.predict(40, 0.05)
				runner.check(actual.size() == expected.size(), "same prediction samples")
				for i in actual.size():
					runner.check(actual[i].is_equal_approx(expected[i]), "unchanged prediction sample")
				runner.check(ball.vel == velocity, "prediction has no side effects")
	runner.check(ball.predict(0, 0.05).is_empty(), "empty prediction")


func test_scoreboard_clock_states() -> void:
	var pair := TeamFactory.quick_pair(211)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {})
	sim.clock = 65.7
	runner.check(MatchHud.clock_text(MatchHud.clock_key(sim)) == "1:06", "countdown rounds up")
	sim.clock = 65.1
	runner.check(MatchHud.clock_key(sim) == 66, "same second does not invalidate label")
	sim.clock = -0.1
	runner.check(MatchHud.clock_text(MatchHud.clock_key(sim)) == "0:00", "no negative clock")
	sim.overtime = true
	runner.check(MatchHud.clock_text(MatchHud.clock_key(sim)) == "OURO", "golden goal label")
	sim.overtime = false
	sim.length = 0.0
	runner.check(MatchHud.clock_text(MatchHud.clock_key(sim)) == "TREINO", "practice label")


func test_net_stops_shader_updates_after_settling() -> void:
	var arena := ArenaView.new()
	var net := MeshInstance3D.new()
	var material := arena._net_shader_material()
	net.material_override = material
	arena.add_child(net)
	arena.nets.append(net)
	var id := net.get_instance_id()
	arena._net_t[id] = 0.0
	material.set_shader_parameter("hit_amp", 1.0)
	arena._process(0.5)
	runner.check(arena._net_t.has(id), "active net still updates")
	arena._process(ArenaView.NET_SETTLE_TIME)
	runner.check(arena._net_t.is_empty(), "settled net leaves update list")
	runner.check(is_zero_approx(float(material.get_shader_parameter("hit_amp"))), "settled net has no residual deformation")
	arena._process(1.0)
	runner.check(arena._net_t.is_empty(), "idle net remains idle")
	arena.free()


func test_empty_guide_and_idle_effects() -> void:
	var guide := PlayGuide.new()
	guide.show_ball = true
	guide._refresh_drawing()
	runner.check(guide._had_drawables, "draw state tracked")
	guide.show_ball = false
	guide._refresh_drawing()
	runner.check(not guide._had_drawables, "stale draw state cleared")
	guide._refresh_drawing()
	runner.check(not guide._had_drawables, "empty guide remains inactive")
	guide.free()
	var ball := BallView.new()
	ball.build()
	for i in 5:
		ball.set_fire(false)
	runner.check(not ball.fire_enabled and ball.fire_history.is_empty(), "repeated disabled fire is safe")
	ball.set_fire(true)
	ball.set_fire(false)
	runner.check(not ball.ball_material.emission_enabled, "active effect still clears")
	ball.free()


func test_live_interpolation_respects_restarts_and_teleports() -> void:
	var start := Vector3(0, C.BALL_R, 0)
	var next := Vector3(0.4, C.BALL_R, 0)
	runner.check(KickPresentation.live_ball_position(start, next, 0.5, true).is_equal_approx(start.lerp(next, 0.5)), "continuous ball motion")
	runner.check(KickPresentation.live_ball_position(start, next, 0.5, false) == next, "phase change cuts even small movement")
	runner.check(KickPresentation.live_ball_position(start, Vector3(8, C.BALL_R, 0), 0.5, true).x == 8.0, "ball teleport cuts")
	runner.check(KickPresentation.player_blend(Vector2.ZERO, Vector2(0.1, 0), 0.4, true) == 0.4, "normal player interpolation")
	runner.check(KickPresentation.player_blend(Vector2.ZERO, Vector2(8, 0), 0.4, true) == 1.0, "athlete teleport cuts")
	runner.check(KickPresentation.player_blend(Vector2.ZERO, Vector2(0.1, 0), 0.4, false) == 1.0, "restart cuts angle and state timer too")


func test_compact_lighting_keeps_identity_with_one_directional_light() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var full := ArenaView.new()
		var low := ArenaView.new()
		for arena in [full, low]:
			arena.field_type = field
			arena.street = field == C.FIELD_STREET
			arena._low = arena == low
			arena._lights()
		var full_lights := []
		var low_lights := []
		var full_env: Environment
		var low_env: Environment
		for child in full.get_children():
			if child is DirectionalLight3D:
				full_lights.append(child)
			elif child is WorldEnvironment:
				full_env = child.environment
		for child in low.get_children():
			if child is DirectionalLight3D:
				low_lights.append(child)
			elif child is WorldEnvironment:
				low_env = child.environment
		runner.check(full_lights.size() == 2 and low_lights.size() == 1, "compact arena eliminates secondary light")
		if full_lights.size() == 2 and low_lights.size() == 1:
			runner.check(full_lights[0].shadow_enabled and not low_lights[0].shadow_enabled, "only full profile casts directional shadows")
			runner.check(full_lights[0].light_color == low_lights[0].light_color, "mode lighting color retained")
		runner.check(full_env != null and low_env != null and low_env.ambient_light_energy > full_env.ambient_light_energy and low_env.ambient_light_energy < 1.0, "bounded ambient compensation")
		runner.check(not low_env.ssao_enabled and not low_env.glow_enabled, "compact post effects disabled")
		full.free()
		low.free()
