class_name Sfx
extends Node
## Plays the generated sound effects in assets/sfx. Missing files are ignored.

var _streams := {}
var _players: Array = []
var crowd: AudioStreamPlayer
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


func _ready() -> void:
	_streams = shared_streams()
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	crowd = AudioStreamPlayer.new()
	add_child(crowd)
	var loop := shared_crowd()
	if loop != null:
		crowd.stream = loop
		crowd.volume_db = -12.0
		crowd.play()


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


func set_volume(linear: float, effects: float = 1.0, crowd_gain: float = 1.0) -> void:
	var master := clampf(linear, 0.0, 1.0)
	volume_db = linear_to_db(maxf(master * clampf(effects, 0.0, 1.0), 0.0001))
	_crowd_volume_db = linear_to_db(maxf(master * clampf(crowd_gain, 0.0, 1.0), 0.0001))
	_apply_crowd_volume()


func _apply_crowd_volume() -> void:
	if crowd:
		crowd.volume_db = _crowd_base_db + _crowd_volume_db - CROWD_DUCK_DB * _duck_amount


static func duck_step(current: float, active: bool, dt: float) -> float:
	return move_toward(clampf(current, 0.0, 1.0), 1.0 if active else 0.0, maxf(dt, 0.0) / (DUCK_ATTACK if active else DUCK_RELEASE))


func set_commentary_duck(active: bool, dt: float = C.TICK) -> void:
	var amount := duck_step(_duck_amount, active, dt)
	if is_equal_approx(amount, _duck_amount):
		return
	_duck_amount = amount
	_apply_crowd_volume()


func play(name: String, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(name):
		return
	for p in _players:
		var ap := p as AudioStreamPlayer
		if not ap.playing:
			ap.stream = _streams[name]
			var important := name in ["whistle", "whistle_end", "car_horn", "goal_jingle"]
			ap.volume_db = gain_db + volume_db - (0.0 if important else EFFECT_DUCK_DB * _duck_amount)
			ap.pitch_scale = pitch
			ap.play()
			return


func crowd_level(db: float) -> void:
	_crowd_base_db = db
	_apply_crowd_volume()
