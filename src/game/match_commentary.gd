class_name MatchCommentary
extends Node
## One audio player prevents simultaneous voices. Missing recordings never
## interrupt the match: subtitles are generated from the same recording bank.

var director := CommentaryDirector.new()
var voice: AudioStreamPlayer
var subtitles := true
var voice_volume := 0.8
var _cache := {}
var _missing := {}
var _playing_id := ""
var _closed := false


func configure(field: int, seed_value: int, settings: Dictionary) -> void:
	director.configure(field, seed_value, str(settings.get("commentary_density", "normal")), bool(settings.get("commentator_enabled", true)))
	director.enabled = bool(settings.get("commentary_enabled", true))
	subtitles = bool(settings.get("commentary_subtitles", true))
	voice_volume = clampf(float(settings.get("volume", 0.8)), 0.0, 1.0) * clampf(float(settings.get("commentary_volume", 0.8)), 0.0, 1.0)


func _ready() -> void:
	voice = AudioStreamPlayer.new()
	voice.volume_db = linear_to_db(maxf(voice_volume, 0.0001))
	add_child(voice)


func offer(category: String) -> void:
	if not _closed:
		director.offer(category)


func offer_events(events: Array, score: Array) -> void:
	if not _closed:
		director.offer_events(events, score)


func _stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path] as AudioStream
	if _missing.has(path):
		return null
	if not ResourceLoader.exists(path):
		_missing[path] = true
		return null
	var audio := load(path) as AudioStream
	if audio == null:
		_missing[path] = true
	else:
		_cache[path] = audio
	return audio


func update(dt: float) -> void:
	if _closed:
		return
	var line := director.advance(dt)
	if not line.is_empty():
		_playing_id = str(line["id"])
		if voice != null:
			voice.stop()
			voice.stream = null
			if voice_volume > 0.0:
				var stream := _stream(str(line["audio"]))
				if stream != null:
					voice.stream = stream
					director.set_active_duration(stream.get_length())
					voice.play()
	elif director.active.is_empty() and _playing_id != "":
		_playing_id = ""
		if voice != null:
			voice.stop()
			voice.stream = null


func caption() -> String:
	if not subtitles or director.active.is_empty():
		return ""
	var role := "Comentarista" if director.active["role"] == "comentarista" else "Narrador"
	return role + ": " + str(director.active["text"])


func speaking() -> bool:
	return voice != null and voice.playing and voice_volume > 0.0


func stop_lines() -> void:
	director.clear()
	_playing_id = ""
	if voice != null:
		voice.stop()
		voice.stream = null


func begin_replay(automatic: bool) -> void:
	# A goal call may finish naturally into the automatic replay. Never
	# replay old events or play a queued description from the live timeline.
	director.discard_pending()
	if not automatic or director.active.get("category", "") not in ["goal", "equalizer", "own_goal"]:
		stop_lines()


func close() -> void:
	stop_lines()
	_closed = true
	_cache.clear()
	_missing.clear()
