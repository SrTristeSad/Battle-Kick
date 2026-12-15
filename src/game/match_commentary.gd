class_name MatchCommentary
extends Node
## One audio player prevents simultaneous voices. Missing recordings never
## interrupt the match: subtitles are generated from the same recording bank.

var director := CommentaryDirector.new()
var voice: AudioStreamPlayer
var subtitles := true
var voice_volume := 0.8
const MAX_CACHED_CLIPS := 16
const MAX_EXTERNAL_BYTES := 2 * 1024 * 1024
var _cache := {}
var _recent: Array[String] = []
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


static func user_audio_path(path: String) -> String:
	var prefix := CommentaryCatalog.ROOT + "/"
	if not path.begins_with(prefix) or ".." in path or not path.ends_with(".ogg"):
		return ""
	return "user://commentary/pt_br/" + path.trim_prefix(prefix)


func _remember(path: String, audio: AudioStream) -> void:
	_recent.erase(path)
	_recent.append(path)
	_cache[path] = audio
	while _recent.size() > MAX_CACHED_CLIPS:
		_cache.erase(_recent.pop_front())


func _stream(path: String) -> AudioStream:
	if _cache.has(path):
		var cached := _cache[path] as AudioStream
		_remember(path, cached)
		return cached
	if _missing.has(path):
		return null
	# Deliberately installed local packs override bundled recordings. No
	# network request, account, or credentials exist in the game runtime.
	var external := user_audio_path(path)
	var audio: AudioStream = null
	if not external.is_empty() and FileAccess.file_exists(external):
		var file := FileAccess.open(external, FileAccess.READ)
		if file != null:
			var size := file.get_length()
			file.close()
			if size > 0 and size <= MAX_EXTERNAL_BYTES:
				audio = AudioStreamOggVorbis.load_from_file(external)
				if audio != null and (audio.get_length() <= 0.0 or audio.get_length() > 30.0):
					audio = null
	if audio == null and ResourceLoader.exists(path):
		audio = ResourceLoader.load(path, "AudioStream", ResourceLoader.CACHE_MODE_IGNORE) as AudioStream
	if audio == null:
		_missing[path] = true
	else:
		_remember(path, audio)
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
	if not automatic or director.active.get("category", "") not in ["goal", "equalizer", "own_goal", "late_lead", "golden_goal"]:
		stop_lines()


func close() -> void:
	stop_lines()
	_closed = true
	_cache.clear()
	_recent.clear()
	_missing.clear()
