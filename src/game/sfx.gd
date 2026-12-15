class_name Sfx
extends Node
## Plays the generated sound effects in assets/sfx. Missing files are ignored.

var _streams := {}
var _players: Array = []
var crowd: AudioStreamPlayer
var ambience: AudioStreamPlayer
var field := C.FIELD_COURT
var surface := C.SURFACE_ASPHALT
var _engine_players: Array[AudioStreamPlayer3D] = []
var _priorities := PackedInt32Array()
var _cue_base_db := PackedFloat32Array()
var _cue_crowd := PackedByteArray()
var _crowd_gain := 1.0
var _effect_gain := 1.0
var _ambience_gain := 1.0
var _ambience_db := 0.0
var _reaction := 0.0
var _crowd_swell := 0.0
var _traffic_quiet := 0.0
var _foot_distance := {}
var _foot_positions := {}
var _foot_gap := 0.0
const FOOT_GAP := 0.11
const PROXIMITY_FAR_DB := -8.0
var _suspended := false
var volume_db := 0.0
var _crowd_volume_db := 0.0
var _crowd_base_db := -12.0
var _duck_amount := 0.0
const DUCK_ATTACK := 0.12
const DUCK_RELEASE := 0.55
const CROWD_DUCK_DB := 7.0
const EFFECT_DUCK_DB := 2.5
const CROWD_ATTACK := 0.24
const CROWD_RELEASE := 1.35
static var _shared_streams := {}
static var _shared_crowd: AudioStreamWAV

const NAMES := ["kick", "kick_hard", "bounce", "wall", "post", "net", "whistle", "whistle_end", "tackle", "cheer", "groan", "catch", "goal_jingle"]


func configure(which_field: int, which_surface: int) -> void:
	field = which_field
	surface = which_surface
	_crowd_base_db = -22.0 if field == C.FIELD_STREET else -12.0


func _ready() -> void:
	_streams = shared_streams().duplicate()
	for key in MatchSoundBank.names_for(field, surface):
		_streams[key] = MatchSoundBank.stream(key)
	_priorities.resize(10)
	_cue_base_db.resize(10)
	_cue_crowd.resize(10)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	crowd = AudioStreamPlayer.new()
	add_child(crowd)
	var loop: AudioStreamWAV = _streams.get("street_crowd") as AudioStreamWAV if field == C.FIELD_STREET else shared_crowd()
	if loop != null:
		crowd.stream = loop
		crowd.volume_db = _crowd_base_db
		crowd.play()
	if field == C.FIELD_STREET:
		ambience = AudioStreamPlayer.new()
		add_child(ambience)
		ambience.stream = _streams["street_bed"]
		ambience.volume_db = -24.0
		ambience.play()
		for i in 2:
			var motor := AudioStreamPlayer3D.new()
			motor.stream = _streams["car_engine"]
			motor.unit_size = 10.0
			motor.max_distance = 85.0
			add_child(motor)
			_engine_players.append(motor)


static func shared_streams() -> Dictionary:
	if _shared_streams.is_empty():
		for n in NAMES:
			var path := "res://assets/sfx/%s.wav" % n
			if ResourceLoader.exists(path):
				_shared_streams[n] = load(path)
		_shared_streams["car_horn"] = _car_horn()
	return _shared_streams


static func shared_crowd() -> AudioStreamWAV:
	if _shared_crowd == null and ResourceLoader.exists("res://assets/sfx/crowd_loop.wav"):
		_shared_crowd = load("res://assets/sfx/crowd_loop.wav") as AudioStreamWAV
		if _shared_crowd != null:
			_shared_crowd.loop_mode = AudioStreamWAV.LOOP_FORWARD
			_shared_crowd.loop_begin = 0
			_shared_crowd.loop_end = int(_shared_crowd.get_length() * _shared_crowd.mix_rate)
	return _shared_crowd


static func _car_horn() -> AudioStreamWAV:
	# A short synthesized two-tone horn; no external assets or audio dependency.
	var rate := 22050
	var duration := 0.34
	var samples := int(rate * duration)
	var data := PackedByteArray()
	data.resize(samples * 2)
	for i in samples:
		var t := float(i) / rate
		var env := minf(1.0, t / 0.015) * minf(1.0, (duration - t) / 0.065)
		var tone := (sin(TAU * 370.0 * t) + sin(TAU * 440.0 * t)) * 0.23 + sin(TAU * 740.0 * t) * 0.10
		data.encode_s16(i * 2, roundi(clampf(tone * env, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream


func set_volume(linear: float, effects: float = 1.0, crowd_gain: float = 1.0, ambience_gain: float = 1.0) -> void:
	var master := clampf(linear, 0.0, 1.0)
	_effect_gain = master * clampf(effects, 0.0, 1.0)
	_ambience_gain = master * clampf(ambience_gain, 0.0, 1.0)
	volume_db = linear_to_db(maxf(_effect_gain, 0.0001))
	_ambience_db = linear_to_db(maxf(_ambience_gain, 0.0001))
	_crowd_gain = master * clampf(crowd_gain, 0.0, 1.0)
	_crowd_volume_db = linear_to_db(maxf(_crowd_gain, 0.0001))
	_apply_crowd_volume()
	_apply_effect_volume()


func _apply_crowd_volume() -> void:
	if crowd:
		var lift := 3.0 if field == C.FIELD_STREET else 5.0
		crowd.volume_db = _crowd_base_db + _crowd_volume_db + _crowd_swell * lift - CROWD_DUCK_DB * _duck_amount - _traffic_quiet * 5.0
	if ambience != null:
		ambience.volume_db = -24.0 + _ambience_db - _duck_amount * 3.0


static func duck_step(current: float, active: bool, dt: float) -> float:
	return move_toward(clampf(current, 0.0, 1.0), 1.0 if active else 0.0, maxf(dt, 0.0) / (DUCK_ATTACK if active else DUCK_RELEASE))


static func is_crowd_cue(name: String) -> bool:
	return name in ["cheer", "street_cheer", "groan"]


static func voice_gain_db(base_db: float, priority: int, crowd_cue: bool, effects_db: float, crowd_db: float, duck: float) -> float:
	var amount := clampf(duck, 0.0, 1.0)
	# Crowd reactions always respect the crowd slider and voice ducking.
	# Whistles and other critical gameplay cues remain intelligible.
	if crowd_cue:
		return base_db + crowd_db - CROWD_DUCK_DB * amount
	return base_db + effects_db - (0.0 if priority >= 85 else EFFECT_DUCK_DB * amount)


func _apply_effect_volume() -> void:
	for i in _players.size():
		var ap := _players[i] as AudioStreamPlayer
		if ap.playing:
			ap.volume_db = voice_gain_db(_cue_base_db[i], _priorities[i], _cue_crowd[i] != 0, volume_db, _crowd_volume_db, _duck_amount)


func set_commentary_duck(active: bool, dt: float = C.TICK) -> void:
	var amount := duck_step(_duck_amount, active, dt)
	if is_equal_approx(amount, _duck_amount):
		return
	_duck_amount = amount
	_apply_crowd_volume()
	_apply_effect_volume()


static func select_voice(occupied: Array, priorities: PackedInt32Array, requested: int) -> int:
	var candidate := -1
	var weakest := requested
	for i in occupied.size():
		if not bool(occupied[i]):
			return i
		if priorities[i] < weakest:
			weakest = priorities[i]
			candidate = i
	return candidate


func play(name: String, gain_db: float = 0.0, pitch: float = 1.0, priority: int = 20) -> void:
	var crowd_cue := is_crowd_cue(name)
	if (_crowd_gain <= 0.0 if crowd_cue else _effect_gain <= 0.0) or _suspended or not _streams.has(name):
		return
	var occupied := []
	for obj in _players:
		occupied.append((obj as AudioStreamPlayer).playing)
	var slot := select_voice(occupied, _priorities, priority)
	if slot < 0:
		return
	var ap := _players[slot] as AudioStreamPlayer
	ap.stop()
	_priorities[slot] = priority
	ap.stream = _streams[name]
	_cue_base_db[slot] = gain_db
	_cue_crowd[slot] = 1 if crowd_cue else 0
	ap.volume_db = voice_gain_db(gain_db, priority, crowd_cue, volume_db, _crowd_volume_db, _duck_amount)
	ap.pitch_scale = pitch
	ap.play()


static func floor_sound(which_field: int, which_surface: int, step: bool) -> String:
	if which_field == C.FIELD_COURT:
		return "step_court" if step else "bounce"
	if which_surface == C.SURFACE_DIRT:
		return "step_dirt" if step else "bounce_dirt"
	return "step_asphalt" if step else "bounce_asphalt"


static func _cue(result: Array[Dictionary], name: String, gain: float, priority: int, pitch: float = 1.0) -> void:
	for i in result.size():
		if result[i]["name"] == name:
			if priority > int(result[i]["priority"]) or (priority == int(result[i]["priority"]) and gain > float(result[i]["gain"])):
				result[i] = {"name": name, "gain": gain, "priority": priority, "pitch": pitch}
			return
	result.append({"name": name, "gain": gain, "priority": priority, "pitch": pitch})


static func slide_sound(which_field: int, which_surface: int) -> String:
	if which_field == C.FIELD_COURT:
		return "slide_court"
	return "slide_dirt" if which_surface == C.SURFACE_DIRT else "slide_asphalt"


static func focus_points(sim: MatchSim) -> PackedVector2Array:
	var points := PackedVector2Array()
	if sim == null:
		return points
	points.append(sim.ball_flat())
	for h in sim.humans:
		var index := int(h.get("player", -1))
		if index >= 0 and index < sim.players.size():
			var p := sim.players[index] as SimPlayer
			if p.active:
				points.append(p.pos)
	return points


static func focus_distance(at: Vector2, points: PackedVector2Array) -> float:
	var distance := INF
	for point in points:
		distance = minf(distance, at.distance_to(point))
	return distance


static func proximity_db(at: Vector3, points: PackedVector2Array) -> float:
	if not at.is_finite() or points.is_empty():
		return 0.0
	return PROXIMITY_FAR_DB * smoothstep(3.4, 14.0, focus_distance(Vector2(at.x, at.z), points))


static func cue_pitch(event: Dictionary, base: float = 1.0) -> float:
	if not event.has("touch_id") and not event.has("by"):
		return base
	var key := int(event.get("touch_id", 0)) * 3 + int(event.get("by", 0)) * 5
	return base * (1.0 + float(posmod(key, 5) - 2) * 0.025)


static func plan_events(events: Array, which_field: int, which_surface: int, points: PackedVector2Array = PackedVector2Array()) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var street := which_field == C.FIELD_STREET
	var is_goal := false
	var aerial_by_touch := {}
	for e in events:
		if e.get("type", "") == "goal":
			is_goal = true
		elif e.get("type", "") == "aerial" and e.has("touch_id"):
			aerial_by_touch[int(e["touch_id"])] = int(e.get("kind", MatchSim.AER_VOLLEY))
	for e in events:
		var speed := float(e.get("speed", 0.0))
		var at: Vector3 = e.get("position", Vector3.INF)
		var near_db := proximity_db(at, points)
		match str(e.get("type", "")):
			"kick":
				var power := float(e.get("power", 0.0))
				var kind := str(e.get("kind", ""))
				var style := int(e.get("style", -1))
				var name := "kick_hard" if power > 20.0 else "kick"
				var gain := -4.0 + clampf(power / 30.0, 0.0, 1.0) * 6.0
				if kind == "aerial" and int(aerial_by_touch.get(int(e.get("touch_id", -1)), -1)) == MatchSim.AER_HEADER:
					name = "header_hit"
					gain -= 2.0
				elif kind == "flick" or kind == "lob":
					name = "ball_lift"
					gain -= 3.0
				elif kind == "shot" and style == KickPresentation.STYLE_PLACED:
					name = "kick"
					gain -= 2.0
				_cue(result, name, gain + near_db, 65, cue_pitch(e, 0.97 if street else 1.02))
			"bounce":
				if speed > 3.0:
					_cue(result, floor_sound(which_field, which_surface, false), -14.0 + clampf(speed / 20.0, 0.0, 1.0) * 8.0 + near_db, 15, cue_pitch(e))
			"wall":
				if speed > 4.0:
					_cue(result, "wall", -10.0 + clampf(speed / 25.0, 0.0, 1.0) * 8.0 + near_db, 24, cue_pitch(e))
			"post":
				_cue(result, "post", -3.0, 80)
			"net":
				if speed > 2.0 and not street:
					_cue(result, "net", -6.0, 50)
			"traffic_begin":
				if street:
					_cue(result, "car_horn", -12.0, 88)
			"traffic_end", "street_restart":
				_cue(result, "whistle", -7.0, 85)
			"power_activate":
				var powers := ["power_strength", "power_speed", "power_fire"]
				var kind := clampi(int(e.get("power_kind", 0)), 0, 2)
				_cue(result, str(powers[kind]), -8.0 + near_db, 62)
			"fire_shot":
				_cue(result, "fire", -4.0, 86)
			"receive":
				if speed > 3.0:
					var chest := bool(e.get("chest", false))
					_cue(result, "chest_trap" if chest else "trap", (-13.0 if chest else -15.0) + near_db, 22, cue_pitch(e))
			"slide":
				_cue(result, slide_sound(which_field, which_surface), -16.0 + near_db, 17, cue_pitch(e))
			"skill":
				if bool(e.get("dribble", false)):
					_cue(result, "whiff", -18.0 + near_db, 25, cue_pitch(e))
			"combat_attack":
				if not bool(e.get("contact", false)):
					_cue(result, "whiff", -11.0 + near_db, 35, cue_pitch(e))
			"combat_hit":
				var blocked := bool(e.get("blocked", false))
				var heavy := not blocked and bool(e.get("empowered", false))
				var name := "guard_hit" if blocked else ("heavy_hit" if heavy else "body_hit")
				_cue(result, name, (-9.0 if blocked else (-4.0 if heavy else -5.0)) + near_db, 68 if heavy else 60, cue_pitch(e))
			"combat_down":
				_cue(result, "fall", -8.0 + near_db, 64, cue_pitch(e))
			"shot_block":
				_cue(result, "shot_block_hit", -5.0 + near_db, 65, cue_pitch(e))
			"tackle", "trip":
				_cue(result, "tackle", -6.0 + near_db, 55, cue_pitch(e))
			"save":
				if bool(e.get("catch", false)):
					_cue(result, "catch", -3.0, 78)
				else:
					# Keep a physical ball impact even with crowd volume muted.
					_cue(result, "parry_hit", -7.0 + near_db, 72, cue_pitch(e))
					if not street:
						_cue(result, "groan", -6.0, 78)
			"catch":
				_cue(result, "catch", -6.0, 55)
			"whistle", "foul", "overtime":
				_cue(result, "whistle", -3.0, 90)
			"goal":
				var decisive := bool(e.get("late_lead", false)) or bool(e.get("overtime", false))
				_cue(result, "street_cheer" if street else "cheer", (-4.0 if street else -2.0) + (1.5 if decisive else 0.0), 96)
				_cue(result, "goal_jingle", -8.0 if street else -3.0, 94)
				if not street:
					_cue(result, "net", -8.0, 70)
			"fulltime":
				_cue(result, "whistle_end", -3.0, 100)
	if is_goal:
		# A goal reaction takes precedence over a simultaneous crowd groan.
		for i in range(result.size() - 1, -1, -1):
			if result[i]["name"] == "groan":
				result.remove_at(i)
	result.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return int(x["priority"]) > int(y["priority"]))
	return result


static func reaction_for(events: Array) -> float:
	# Use the strongest actual event, not a sum of duplicate event reports.
	var strength := 0.0
	for e in events:
		match str(e.get("type", "")):
			"goal": strength = 1.0
			"post": strength = maxf(strength, 0.78)
			"save": strength = maxf(strength, 0.55 if bool(e.get("catch", false)) else 0.68)
			"shot_block": strength = maxf(strength, 0.48)
			"fire_shot": strength = maxf(strength, 0.72)
			"cross", "combination": strength = maxf(strength, 0.30)
			"skill":
				if bool(e.get("dribble", false)):
					strength = maxf(strength, 0.14)
			"aerial":
				if bool(e.get("shot", false)):
					strength = maxf(strength, 0.56)
			"kick":
				if e.get("kind", "") == "shot":
					strength = maxf(strength, 0.38)
				elif bool(e.get("counter", false)):
					strength = maxf(strength, 0.28)
			"foul":
				if bool(e.get("penalty", false)):
					strength = maxf(strength, 0.65)
	return strength


static func danger_level(sim: MatchSim) -> float:
	if sim.phase != C.PH_PLAY:
		return 0.0
	var street := sim.field_type == C.FIELD_STREET
	var start := sim.ball_flat()
	if sim.ball.owner >= 0:
		var carrier := sim.players[sim.ball.owner] as SimPlayer
		if not carrier.active or carrier.is_gk():
			return 0.0
		var distance := start.distance_to(sim.goal_pos(carrier.team))
		return 0.42 * (1.0 - smoothstep(2.0, 8.0 if street else 14.0, distance))
	if not sim.shot_live or sim.shot_by < 0 or sim.shot_by >= sim.players.size():
		return 0.0
	var shooter := sim.players[sim.shot_by] as SimPlayer
	var goal := sim.goal_pos(shooter.team)
	var horizontal := Vector2(sim.ball.vel.x, sim.ball.vel.z)
	var toward := goal - start
	if horizontal.dot(toward) <= 0.0 or horizontal.length_squared() < 9.0:
		return 0.0
	var distance := toward.length()
	var alignment := horizontal.normalized().dot(toward.normalized())
	return 0.58 * smoothstep(0.65, 0.98, alignment) * (1.0 - smoothstep(3.0, 13.0 if street else 21.0, distance))


static func crowd_step(current: float, target: float, dt: float) -> float:
	var value := clampf(current, 0.0, 1.0)
	var next := clampf(target, 0.0, 1.0)
	return move_toward(value, next, maxf(dt, 0.0) / (CROWD_ATTACK if next > value else CROWD_RELEASE))


func present_events(events: Array, sim: MatchSim = null) -> void:
	_reaction = maxf(_reaction, reaction_for(events))
	for cue in plan_events(events, field, surface, focus_points(sim)):
		play(str(cue["name"]), float(cue["gain"]), float(cue["pitch"]), int(cue["priority"]))


static func step_stride(speed: float) -> float:
	return lerpf(0.95, 1.65, clampf(speed / 6.0, 0.0, 1.0))


static func travelled_step(previous: Vector2, current: Vector2, nominal_speed: float, dt: float) -> float:
	if dt <= 0.0 or not previous.is_finite() or not current.is_finite() or nominal_speed < 0.65:
		return 0.0
	var distance := previous.distance_to(current)
	if distance > maxf(0.40, nominal_speed * dt * 2.5 + 0.12) or distance / dt < 0.65:
		return 0.0
	return distance


static func foot_rank(distance: float, stride: float, near: float, manual: bool) -> float:
	return distance / maxf(stride, 0.01) + (0.50 if manual else 0.0) - minf(near, 6.0) * 0.08


func reset_footsteps() -> void:
	_foot_distance.clear()
	_foot_positions.clear()
	_foot_gap = 0.0


func update_footsteps(sim: MatchSim, dt: float) -> void:
	if sim.phase != C.PH_PLAY or _suspended:
		reset_footsteps()
		return
	if dt <= 0.0:
		return
	_foot_gap = maxf(0.0, _foot_gap - dt)
	var points := focus_points(sim)
	var chosen: SimPlayer = null
	var best_rank := -INF
	var chosen_stride := 0.0
	for obj in sim.players:
		var p := obj as SimPlayer
		var previous: Vector2 = _foot_positions.get(p.index, p.pos)
		_foot_positions[p.index] = p.pos
		var near := focus_distance(p.pos, points)
		if not p.active or p.state != C.ST_RUN or (p.human < 0 and near > 5.5):
			_foot_distance.erase(p.index)
			continue
		var distance := travelled_step(previous, p.pos, p.vel.length(), dt)
		if distance <= 0.0:
			_foot_distance.erase(p.index)
			continue
		var stride := step_stride(distance / dt)
		var accumulated := minf(stride * 1.35, float(_foot_distance.get(p.index, 0.0)) + distance)
		_foot_distance[p.index] = accumulated
		if accumulated < stride or _foot_gap > 0.0:
			continue
		var rank := foot_rank(accumulated, stride, near, p.human >= 0)
		if rank > best_rank:
			chosen = p
			best_rank = rank
			chosen_stride = stride
	if chosen != null:
		var gain := (-17.0 if chosen.human >= 0 else -23.0) + proximity_db(C.v3(chosen.pos, 0.0), points)
		play(floor_sound(field, surface, true), gain, 0.93 + float(posmod(chosen.index + sim.tick_n, 5)) * 0.035, 5)
		_foot_gap = FOOT_GAP
		_foot_distance[chosen.index] = maxf(0.0, float(_foot_distance[chosen.index]) - chosen_stride)


static func motor_profile(progress: float, index: int = 0) -> Vector2:
	var u := clampf(progress, 0.0, 1.0)
	var gain := minf(smoothstep(0.0, 0.14, u), 1.0 - smoothstep(0.86, 1.0, u))
	return Vector2(gain, lerpf(1.10, 0.90, smoothstep(0.30, 0.70, u)) + float(index) * 0.04)


func update_environment(sim: MatchSim, dt: float, paused: bool, replay: bool, done: bool) -> void:
	pause_audio(paused and not replay)
	if not _suspended:
		var step := maxf(dt, 0.0)
		_reaction = maxf(0.0, _reaction - step * 0.30)
		var quiet := field == C.FIELD_STREET and sim.phase == C.PH_TRAFFIC and not replay and not done
		var danger := 0.0 if replay or done or quiet else danger_level(sim)
		var target := 0.0 if quiet else maxf(_reaction, danger)
		var next := crowd_step(_crowd_swell, target, step)
		var traffic_mix := move_toward(_traffic_quiet, 1.0 if quiet else 0.0, step * 2.0)
		if not is_equal_approx(next, _crowd_swell) or not is_equal_approx(traffic_mix, _traffic_quiet):
			_crowd_swell = next
			_traffic_quiet = traffic_mix
			_apply_crowd_volume()
	var progress := (sim.traffic_elapsed() - C.TRAFFIC_CLEAR_TIME) / C.TRAFFIC_DRIVE_TIME
	var traffic := field == C.FIELD_STREET and sim.phase == C.PH_TRAFFIC and not paused and not replay and not done
	for i in _engine_players.size():
		var motor := _engine_players[i]
		var active := traffic and i < sim.traffic_count and progress > 0.0 and progress < 1.0 and _ambience_gain > 0.0
		if not active:
			if motor.playing:
				motor.stop()
			continue
		var profile := motor_profile(progress, i)
		motor.global_position = Vector3(sim.traffic_car_x(i), 0.65, sim.traffic_car_z(i))
		motor.volume_db = -12.0 + _ambience_db + linear_to_db(maxf(profile.x, 0.0001)) - _duck_amount * 2.5
		motor.pitch_scale = profile.y
		if not motor.playing:
			motor.play()


func pause_audio(value: bool) -> void:
	if value == _suspended:
		return
	_suspended = value
	if crowd != null:
		crowd.stream_paused = value
	if ambience != null:
		ambience.stream_paused = value
	if value:
		for obj in _players:
			(obj as AudioStreamPlayer).stop()
		for motor in _engine_players:
			motor.stop()
		reset_footsteps()


func intro_reaction(amount: float) -> void:
	# Use the existing crowd mix and decay, honoring all volume settings.
	_reaction = maxf(_reaction, clampf(amount, 0.0, 1.0))
	_crowd_swell = maxf(_crowd_swell, _reaction * 0.5)
	_apply_crowd_volume()


func crowd_level(db: float) -> void:
	_crowd_base_db = db
	_apply_crowd_volume()
