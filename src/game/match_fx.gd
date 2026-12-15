class_name MatchFx
extends Node3D
## Bounded, presentation-only effects. No simulation RNG, collisions, or
## screen flashes. One shared spark batch, a few rings and at most one light.

enum { MINIMAL, REDUCED, FULL }
const FULL_SPARKS := 48
const REDUCED_SPARKS := 20
const FULL_RINGS := 6
const REDUCED_RINGS := 3
const MAX_FRAME_STEP := 0.10
const TINT_KICK := Color("ffe8b4")
const TINT_GUARD := Color("75dced")
const TINT_IMPACT := Color("e6ae65")
const TINT_FIRE := Color("ff8b36")
const TINT_CROSS := Color("bde7ed")
const TINT_DIRT := Color("c7a67b")
const TINT_ASPHALT := Color("a5abb0")
const TINT_COURT := Color("d1d4c9")


static func surface_tint(field: int, surface: int) -> Color:
	if field != C.FIELD_STREET:
		return TINT_COURT
	return TINT_DIRT if surface == C.SURFACE_DIRT else TINT_ASPHALT


static func event_player(sim: MatchSim, index: int) -> SimPlayer:
	return sim.players[index] as SimPlayer if index >= 0 and index < sim.players.size() else null


static func crowd_cue(events: Array, sim: MatchSim) -> Dictionary:
	# One crowd reaction per simulation tick. A goal cannot be overwritten
	# by a weaker block/save/post event from the same contact sequence.
	var result := {"amount": 0.0, "team": -1}
	for event in events:
		var kind := str(event.get("type", ""))
		var amount := 0.0
		var team := int(event.get("team", -1))
		match kind:
			"goal": amount = 1.0
			"post": amount = 0.50
			"save": amount = 0.40 if bool(event.get("catch", false)) else 0.48
			"shot_block": amount = 0.25
			"fire_shot": amount = 0.42
			"combination": amount = 0.30
			"cross": amount = 0.20
			"aerial":
				if bool(event.get("shot", false)):
					amount = 0.34
			"skill":
				if bool(event.get("dribble", false)):
					amount = 0.14
			"foul":
				if bool(event.get("penalty", false)):
					amount = 0.60
		if amount <= float(result["amount"]):
			continue
		if kind in ["post", "foul"]:
			team = -1
		elif team not in [0, 1]:
			var actor := event_player(sim, int(event.get("by", -1)))
			team = actor.team if actor != null else -1
		result = {"amount": amount, "team": team}
	return result
var quality := FULL
var capacity := 0
var particles: Array[Dictionary] = []
var rings: Array[MeshInstance3D] = []
var ring_state: Array[Dictionary] = []
var spark_view: MultiMeshInstance3D
var glow: OmniLight3D
var light_remaining := 0.0
var light_strength := 0.0
var serial := 0


static func profile(settings: Dictionary, low: bool) -> int:
	var chosen := str(settings.get("visual_fx", "auto"))
	if chosen == "minimal":
		return MINIMAL
	if low or chosen == "reduced":
		return REDUCED
	return FULL


static func spark_budget(which: int) -> int:
	return FULL_SPARKS if which == FULL else (REDUCED_SPARKS if which == REDUCED else 0)


static func ring_budget(which: int) -> int:
	return FULL_RINGS if which == FULL else (REDUCED_RINGS if which == REDUCED else 0)


static func trail_budget(which: int) -> int:
	return 8 if which == FULL else (4 if which == REDUCED else 2)


func build(which: int, half_length: float = C.HX, half_width: float = C.HZ) -> void:
	quality = clampi(which, MINIMAL, FULL)
	capacity = spark_budget(quality)
	if capacity == 0:
		return
	spark_view = MultiMeshInstance3D.new()
	spark_view.name = "ImpactSparks"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Looks.sphere(0.5, 1.0, 5 if quality == REDUCED else 7, 2)
	mm.instance_count = capacity
	mm.visible_instance_count = 0
	# Allow the small visual spray outside the pitch, without readback
	# or recomputing an AABB for each particle every frame.
	mm.custom_aabb = AABB(Vector3(-half_length - 8.0, -0.5, -half_width - 8.0), Vector3(half_length * 2.0 + 16.0, 14.0, half_width * 2.0 + 16.0))
	spark_view.multimesh = mm
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_view.material_override = material
	spark_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	spark_view.hide()
	add_child(spark_view)
	for i in ring_budget(quality):
		var ring := MeshInstance3D.new()
		ring.name = "ImpactRing_%d" % i
		ring.mesh = Looks.torus(0.44, 0.50, 16 if quality == REDUCED else 24, 5)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ring.material_override = paint
		ring.hide()
		add_child(ring)
		rings.append(ring)
		ring_state.append({})
	if quality == FULL:
		glow = OmniLight3D.new()
		glow.name = "ImpactLight"
		glow.shadow_enabled = false
		glow.omni_range = 3.0
		glow.omni_attenuation = 1.8
		glow.light_energy = 0.0
		glow.hide()
		add_child(glow)


func _insert(row: Dictionary) -> void:
	if capacity <= 0:
		return
	if particles.size() < capacity:
		particles.append(row)
		return
	# Important new impacts may replace less important/older sparks.
	# Weak kick dust can never overwrite a more important fire/goal burst.
	var weakest := 0
	for i in range(1, particles.size()):
		var left: Dictionary = particles[i]
		var right: Dictionary = particles[weakest]
		if int(left["priority"]) < int(right["priority"]) or (int(left["priority"]) == int(right["priority"]) and float(left["age"]) > float(right["age"])):
			weakest = i
	if int(row["priority"]) >= int(particles[weakest]["priority"]):
		particles[weakest] = row


func burst(at: Vector3, tint: Color, count: int, force: float, priority: int, direction: Vector3 = Vector3.ZERO, dust: bool = false) -> void:
	if capacity == 0 or count <= 0 or not at.is_finite():
		return
	var amount := mini(count, capacity) if quality == FULL else mini(maxi(1, ceili(float(count) * 0.45)), capacity)
	var bias := Vector3(direction.x, 0, direction.z).normalized()
	for i in amount:
		serial += 1
		var angle := float(serial) * 2.39996323
		var wave := 0.5 + 0.5 * sin(float(serial) * 1.618)
		var radial := Vector3(cos(angle), 0, sin(angle))
		var velocity := (radial * (0.65 + wave * 0.55) + bias * 0.72) * clampf(force, 0.4, 4.5)
		velocity.y = (0.24 + wave * 0.62) if dust else (0.7 + wave * 1.7)
		_insert({"pos": at, "vel": velocity, "age": 0.0, "life": (0.28 + 0.24 * wave) if dust else (0.20 + 0.22 * wave),
			"width": (0.065 + 0.045 * wave) if dust else (0.035 + 0.025 * wave), "tint": tint.lerp(Color.WHITE, 0.18 * wave), "priority": priority, "dust": dust})


func pulse(at: Vector3, tint: Color, strength: float, priority: int) -> void:
	if rings.is_empty():
		return
	var slot := -1
	for i in ring_state.size():
		if ring_state[i].is_empty():
			slot = i
			break
		if slot < 0 or int(ring_state[i]["priority"]) < int(ring_state[slot]["priority"]) or (int(ring_state[i]["priority"]) == int(ring_state[slot]["priority"]) and float(ring_state[i]["age"]) > float(ring_state[slot]["age"])):
			slot = i
	if slot < 0:
		return
	if not ring_state[slot].is_empty() and priority < int(ring_state[slot]["priority"]):
		return
	var ring := rings[slot]
	ring.position = Vector3(at.x, 0.055, at.z)
	ring_state[slot] = {"age": 0.0, "life": 0.36, "strength": clampf(strength, 0.3, 1.5), "tint": tint, "priority": priority}
	_update_ring(slot)


func _update_ring(i: int) -> void:
	var row: Dictionary = ring_state[i]
	var f := clampf(float(row["age"]) / float(row["life"]), 0.0, 1.0)
	var size := lerpf(0.55, 2.1, smoothstep(0.0, 1.0, f)) * float(row["strength"])
	var ring := rings[i]
	ring.scale = Vector3(size, 0.13, size)
	var tint: Color = row["tint"]
	tint.a = (1.0 - f) * 0.62
	(ring.material_override as StandardMaterial3D).albedo_color = tint
	ring.show()


func illuminate(at: Vector3, tint: Color, strength: float) -> void:
	if glow == null:
		return
	var energy := clampf(strength, 0.0, 0.65)
	if light_remaining > 0.0 and energy < light_strength * light_remaining / 0.38:
		return
	light_strength = energy
	light_remaining = 0.38
	glow.position = at + Vector3.UP * 0.35
	glow.light_color = tint
	glow.light_energy = energy
	glow.visible = energy > 0.0


func advance(dt: float) -> void:
	if capacity <= 0:
		return
	var step := clampf(dt, 0.0, MAX_FRAME_STEP)
	for i in range(particles.size() - 1, -1, -1):
		var row: Dictionary = particles[i]
		row["age"] = float(row["age"]) + step
		var pos: Vector3 = row["pos"]
		var velocity: Vector3 = row["vel"]
		velocity.y -= step * (1.5 if bool(row.get("dust", false)) else 5.5)
		pos += velocity * step
		if float(row["age"]) >= float(row["life"]) or pos.y < 0.02:
			particles.remove_at(i)
			continue
		row["pos"] = pos
		row["vel"] = velocity
	var mm := spark_view.multimesh
	for i in particles.size():
		var row: Dictionary = particles[i]
		var age := clampf(float(row["age"]) / float(row["life"]), 0.0, 1.0)
		var velocity: Vector3 = row["vel"]
		var dust := bool(row.get("dust", false))
		var width := float(row["width"]) * (lerpf(1.0, 1.45, age) if dust else lerpf(1.0, 0.45, age))
		var stretch := width * 0.72 if dust else clampf(velocity.length() * 0.07, 0.07, 0.38)
		var rotation := Quaternion(Vector3.UP, velocity.normalized()) if velocity.length_squared() > 0.0001 else Quaternion.IDENTITY
		var basis := Basis(rotation) * Basis.from_scale(Vector3(width, stretch, width))
		mm.set_instance_transform(i, Transform3D(basis, row["pos"]))
		var tint: Color = row["tint"]
		tint.a = (1.0 - age) * (0.46 if dust else 0.92)
		mm.set_instance_color(i, tint)
	mm.visible_instance_count = particles.size()
	spark_view.visible = not particles.is_empty()
	for i in rings.size():
		var row: Dictionary = ring_state[i]
		if row.is_empty():
			continue
		row["age"] = float(row["age"]) + step
		if float(row["age"]) >= float(row["life"]):
			ring_state[i] = {}
			rings[i].hide()
		else:
			_update_ring(i)
	if glow != null and light_remaining > 0.0:
		light_remaining = maxf(0.0, light_remaining - step)
		glow.light_energy = light_strength * smoothstep(0.0, 0.38, light_remaining)
		glow.visible = light_remaining > 0.0


func clear() -> void:
	particles.clear()
	if spark_view != null and spark_view.visible:
		spark_view.multimesh.visible_instance_count = 0
		spark_view.hide()
	for i in rings.size():
		if not ring_state[i].is_empty():
			ring_state[i] = {}
			rings[i].hide()
	light_remaining = 0.0
	light_strength = 0.0
	if glow != null and glow.visible:
		glow.light_energy = 0.0
		glow.hide()


func present_events(events: Array, sim: MatchSim) -> void:
	if capacity == 0:
		return
	var goal := false
	for event in events:
		if event.get("type") == "goal":
			goal = true
	for event in events:
		var kind := str(event.get("type", ""))
		var actor := int(event.get("by", -1))
		var player: SimPlayer = sim.players[actor] as SimPlayer if actor >= 0 and actor < sim.players.size() else null
		match kind:
			"traffic_begin", "street_restart", "fulltime":
				clear()
			"kick":
				if str(event.get("kind", "")) == "shot":
					var strength := KickPresentation.feedback_strength(sim.field_type, float(event.get("power", 0.0)))
					if strength >= 0.35:
						var at := KickPresentation.impact_position(event, sim.ball.pos)
						var velocity := KickPresentation.impact_velocity(event, sim.ball.vel)
						burst(at, TINT_KICK, roundi(lerpf(5.0, 12.0, strength)), lerpf(1.6, 3.0, strength), 1, -velocity)
			"power_activate":
				if player != null:
					var at := KickPresentation.impact_position(event, C.v3(player.pos, 0.12))
					var tint := Looks.power_color(int(event.get("power_kind", player.power_kind)))
					burst(at, tint, 12, 2.2, 2)
					pulse(at, tint, 0.82, 2)
					if player.power_kind != C.POWER_FIRE:
						illuminate(at, tint, 0.32)
			"cross":
				if not goal:
					var at := KickPresentation.impact_position(event, sim.ball.pos)
					burst(at, TINT_CROSS, 5, 1.7, 1, -KickPresentation.impact_velocity(event, Vector3.ZERO))
			"skill":
				if player != null and bool(event.get("dribble", false)) and not goal:
					var at := KickPresentation.impact_position(event, C.v3(player.pos, 0.06))
					burst(at, surface_tint(sim.field_type, sim.surface_type), 6, 1.2, 0, -KickPresentation.impact_velocity(event, Vector3.ZERO), true)
			"fire_shot":
				var at := KickPresentation.impact_position(event, sim.ball.pos)
				var velocity := KickPresentation.impact_velocity(event, sim.ball.vel)
				burst(at, TINT_FIRE, 18, 3.4, 3, -velocity)
				pulse(at, TINT_FIRE, 1.0, 3)
				illuminate(at, TINT_FIRE, 0.65)
			"combat_hit":
				var victim := int(event.get("victim", -1))
				if victim >= 0 and victim < sim.players.size():
					var target := sim.players[victim] as SimPlayer
					var blocked := bool(event.get("blocked", false))
					var at := KickPresentation.impact_position(event, C.v3(target.pos, 0.94))
					var fallback := C.v3(target.pos - player.pos) if player != null else Vector3.ZERO
					var direction := KickPresentation.impact_velocity(event, fallback)
					var heavy := bool(event.get("empowered", false)) and not blocked
					burst(at, TINT_GUARD if blocked else TINT_IMPACT, 9 if blocked else (16 if heavy else 12), 3.5 if heavy else 2.8, 3 if heavy else 2, direction)
					if blocked or heavy:
						pulse(at, TINT_GUARD if blocked else TINT_IMPACT, 0.60 if blocked else 0.88, 2)
			"aerial":
				if bool(event.get("shot", false)):
					var at := KickPresentation.impact_position(event, sim.ball.pos)
					var velocity := KickPresentation.impact_velocity(event, sim.ball.vel)
					burst(at, TINT_KICK, 8, 2.2, 1, -velocity)
			"tackle":
				if not goal and bool(event.get("won_ball", true)):
					var at := KickPresentation.impact_position(event, sim.ball.pos)
					var slide := bool(event.get("slide", false))
					burst(at, TINT_GUARD, 6 if not slide else 9, 1.65, 1)
					if slide:
						burst(Vector3(at.x, 0.06, at.z), surface_tint(sim.field_type, sim.surface_type), 8, 1.8, 0, Vector3.ZERO, true)
			"shot_block":
				if not goal:
					var at := KickPresentation.impact_position(event, sim.ball.pos)
					var strength := clampf(float(event.get("speed", 12.0)) / 25.0, 0.0, 1.0)
					burst(at, TINT_GUARD, 8 + roundi(strength * 4.0), 2.0, 2)
					if strength > 0.65:
						pulse(at, TINT_GUARD, 0.55, 2)
			"post", "save":
				if not goal:
					var at := KickPresentation.impact_position(event, sim.ball.pos)
					var parry := kind == "save" and not bool(event.get("catch", false))
					var direction := -KickPresentation.impact_velocity(event, Vector3.ZERO)
					burst(at, TINT_KICK if kind == "post" else TINT_GUARD, 12 if parry else 8, 2.7 if parry else 2.0, 2, direction)
					if parry and float(event.get("speed", 0.0)) >= 16.0:
						pulse(at, TINT_GUARD, 0.64, 2)
			"goal":
				var team := clampi(int(event.get("team", 0)), 0, 1)
				var tint := (sim.teams[team] as TeamData).color1.lerp(Color.WHITE, 0.30)
				var at := KickPresentation.impact_position(event, sim.ball.pos)
				var decisive := bool(event.get("overtime", false)) or bool(event.get("late_lead", false))
				burst(at, tint, 24 if decisive else 20, 3.4 if decisive else 3.0, 3)
				pulse(at, tint, 1.45 if decisive else 1.3, 3)
