class_name Sfx
extends Node
## Plays the generated sound effects in assets/sfx. Missing files are ignored.

var _streams := {}
var _players: Array = []
var crowd: AudioStreamPlayer
var volume_db := 0.0

const NAMES := ["kick", "kick_hard", "bounce", "wall", "post", "net", "whistle", "whistle_end", "tackle", "cheer", "groan", "catch", "goal_jingle"]


func _ready() -> void:
	for n in NAMES:
		var path := "res://assets/sfx/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	_streams["car_horn"] = _car_horn()
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	crowd = AudioStreamPlayer.new()
	add_child(crowd)
	if ResourceLoader.exists("res://assets/sfx/crowd_loop.wav"):
		var s: AudioStreamWAV = load("res://assets/sfx/crowd_loop.wav")
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		s.loop_end = int(s.get_length() * s.mix_rate)
		crowd.stream = s
		crowd.volume_db = -12.0
		crowd.play()


func _car_horn() -> AudioStreamWAV:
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


func set_volume(linear: float) -> void:
	volume_db = linear_to_db(maxf(linear, 0.001))
	if crowd:
		crowd.volume_db = -12.0 + volume_db


func play(name: String, gain_db: float = 0.0, pitch: float = 1.0) -> void:
	if not _streams.has(name):
		return
	for p in _players:
		var ap := p as AudioStreamPlayer
		if not ap.playing:
			ap.stream = _streams[name]
			ap.volume_db = gain_db + volume_db
			ap.pitch_scale = pitch
			ap.play()
			return


func crowd_level(db: float) -> void:
	if crowd:
		crowd.volume_db = db + volume_db
