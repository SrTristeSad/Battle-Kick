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
var _effect_gain := 1.0
var _ambience_gain := 1.0
var _ambience_db := 0.0
var _reaction := 0.0
var _foot_distance := {}
var _foot_gap := 0.0
var _suspended := false
var volume_db := 0.0
var _crowd_volume_db := 0.0
var _crowd_base_db := -12.0
var _duck_amount := 0.0
const DUCK_ATTACK := 0.12
const DUCK_RELEASE := 0.55
const CROWD_DUCK_DB := 7.0
const EFFECT_DUCK_DB := 2.5
static var _shared_streams := {}
static var _shared_crowd: AudioStreamWAV

const NAMES := ["kick", "kick_hard", "bounce", "wall", "post", "net", "whistle", "whistle_end", "tackle", "cheer", "groan", "catch", "goal_jingle"]


func configure(which_field: int, which_surface: int) -> void:
	field = which_field
	surface = which_surface
	_crowd_base_db = -22.0 if field == C.FIELD_STREET else -12.0


func _ready() -> void:
	_streams = shared_streams().duplicate()
	for key in MatchSoundBank.names():
		if field != C.FIELD_STREET and key in ["step_asphalt", "step_dirt", "bounce_asphalt", "bounce_dirt", "street_bed", "street_cheer", "car_engine"]:
			continue
		_streams[key] = MatchSoundBank.stream(key)
	_priorities.resize(10)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	crowd = AudioStreamPlayer.new()
	add_child(crowd)
	var loop := shared_crowd()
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
	_crowd_volume_db = linear_to_db(maxf(master * clampf(crowd_gain, 0.0, 1.0), 0.0001))
	_apply_crowd_volume()


func _apply_crowd_volume() -> void:
	if crowd:
		crowd.volume_db = _crowd_base_db + _crowd_volume_db + _reaction * 4.0 - CROWD_DUCK_DB * _duck_amount
	if ambience != null:
		ambience.volume_db = -24.0 + _ambience_db - _duck_amount * 3.0


static func duck_step(current: float, active: bool, dt: float) -> float:
	return move_toward(clampf(current, 0.0, 1.0), 1.0 if active else 0.0, maxf(dt, 0.0) / (DUCK_ATTACK if active else DUCK_RELEASE))


func set_commentary_duck(active: bool, dt: float = C.TICK) -> void:
	var amount := duck_step(_duck_amount, active, dt)
	if is_equal_approx(amount, _duck_amount):
		return
	_duck_amount = amount
	_apply_crowd_volume()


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
	if _effect_gain <= 0.0 or _suspended or not _streams.has(name):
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
	var important := priority >= 85
	ap.volume_db = gain_db + volume_db - (0.0 if important else EFFECT_DUCK_DB * _duck_amount)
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


static func plan_events(events: Array, which_field: int, which_surface: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var street := which_field == C.FIELD_STREET
	var is_goal := false
	for e in events:
		if e.get("type", "") == "goal":
			is_goal = true
	for e in events:
		var speed := float(e.get("speed", 0.0))
		match str(e.get("type", "")):
			"kick":
				var power := float(e.get("power", 0.0))
				_cue(result, "kick_hard" if power > 20.0 else "kick", -4.0 + clampf(power / 30.0, 0.0, 1.0) * 6.0, 65, 0.97 if street else 1.02)
			"bounce":
				if speed > 3.0:
					_cue(result, floor_sound(which_field, which_surface, false), -14.0 + clampf(speed / 20.0, 0.0, 1.0) * 8.0, 15)
			"wall":
				if speed > 4.0:
					_cue(result, "wall", -10.0 + clampf(speed / 25.0, 0.0, 1.0) * 8.0, 24)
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
				_cue(result, str(powers[kind]), -8.0, 62)
			"fire_shot":
				_cue(result, "fire", -4.0, 86)
			"receive":
				if speed > 3.0:
					_cue(result, "trap", -15.0, 22)
			"skill":
				if bool(e.get("dribble", false)):
					_cue(result, "whiff", -18.0, 25)
			"combat_attack":
				if not bool(e.get("contact", false)):
					_cue(result, "whiff", -11.0, 35)
			"combat_hit":
				var blocked := bool(e.get("blocked", false))
				_cue(result, "guard_hit" if blocked else "body_hit", -9.0 if blocked else -5.0, 60)
			"combat_down":
				_cue(result, "fall", -8.0, 64)
			"shot_block":
				_cue(result, "tackle", -5.0, 65)
			"tackle", "trip":
				_cue(result, "tackle", -6.0, 55)
			"save":
				_cue(result, "catch" if bool(e.get("catch", false)) else "groan", -3.0, 78)
			"catch":
				_cue(result, "catch", -6.0, 55)
			"whistle", "foul", "overtime":
				_cue(result, "whistle", -3.0, 90)
			"goal":
				_cue(result, "street_cheer" if street else "cheer", -4.0 if street else -2.0, 96)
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


func present_events(events: Array) -> void:
	for e in events:
		match str(e.get("type", "")):
			"goal": _reaction = 1.0
			"post", "save": _reaction = maxf(_reaction, 0.45)
	for cue in plan_events(events, field, surface):
		play(str(cue["name"]), float(cue["gain"]), float(cue["pitch"]), int(cue["priority"]))


static func step_stride(speed: float) -> float:
	return lerpf(0.95, 1.65, clampf(speed / 6.0, 0.0, 1.0))


func update_footsteps(sim: MatchSim, dt: float) -> void:
	if sim.phase != C.PH_PLAY or _suspended:
		_foot_distance.clear()
		_foot_gap = 0.0
		return
	_foot_gap = maxf(0.0, _foot_gap - dt)
	var ball_pos := sim.ball_flat()
	for obj in sim.players:
		var p := obj as SimPlayer
		var speed := p.vel.length()
		if not p.active or p.state != C.ST_RUN or speed < 1.0 or (p.human < 0 and p.pos.distance_to(ball_pos) > 3.4):
			_foot_distance.erase(p.index)
			continue
		var stride := step_stride(speed)
		var distance := minf(stride, float(_foot_distance.get(p.index, 0.0)) + speed * dt)
		if distance >= stride and _foot_gap <= 0.0:
			play(floor_sound(field, surface, true), -17.0 if p.human >= 0 else -23.0, 0.93 + float(p.index % 3) * 0.06, 5)
			_foot_gap = 0.11
			distance = 0.0
		_foot_distance[p.index] = distance


static func motor_profile(progress: float, index: int = 0) -> Vector2:
	var u := clampf(progress, 0.0, 1.0)
	var gain := minf(smoothstep(0.0, 0.14, u), 1.0 - smoothstep(0.86, 1.0, u))
	return Vector2(gain, lerpf(1.10, 0.90, smoothstep(0.30, 0.70, u)) + float(index) * 0.04)


func update_environment(sim: MatchSim, dt: float, paused: bool, replay: bool, done: bool) -> void:
	pause_audio(paused and not replay)
	var previous := _reaction
	_reaction = maxf(0.0, _reaction - maxf(dt, 0.0) * 0.30)
	if not is_equal_approx(previous, _reaction):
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
		_foot_distance.clear()
		_foot_gap = 0.0


func intro_reaction(amount: float) -> void:
	# Use the existing crowd mix and decay, honoring all volume settings.
	_reaction = maxf(_reaction, clampf(amount, 0.0, 1.0))
	_apply_crowd_volume()


func crowd_level(db: float) -> void:
	_crowd_base_db = db
	_apply_crowd_volume()
