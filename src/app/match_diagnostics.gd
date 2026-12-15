class_name MatchDiagnostics
extends RefCounted
## Opt-in local diagnostics. Fixed-size aggregates; no frame trace or network.
const REPORT_PATH := "user://battle_kick_performance.json"
const HISTORY_LIMIT := 12
const SAMPLE_SECONDS := 1.0
const HITCH_SECONDS := 0.050
const MIB := 1048576.0

var metadata := {}
var before_load := {}
var ready_sample := {}
var peaks := {}
var totals := {}
var counts := {}
var started_usec := 0
var ready := false
var load_ms := -1.0
var previous_usec := -1
var active_seconds := 0.0
var frames := 0
var hitch_frames := 0
var worst_ms := 0.0
var sample_elapsed := 0.0
var samples := 0


func begin(now_usec: int, details: Dictionary, initial: Dictionary) -> void:
	metadata = details.duplicate(true)
	before_load = initial.duplicate(true)
	started_usec = now_usec
	ready = false
	load_ms = -1.0
	previous_usec = -1
	active_seconds = 0.0
	frames = 0
	hitch_frames = 0
	worst_ms = 0.0
	sample_elapsed = 0.0
	samples = 0
	ready_sample.clear()
	peaks.clear()
	totals.clear()
	counts.clear()


func mark_ready(now_usec: int, surface: int, snapshot: Dictionary) -> void:
	if ready:
		return
	ready = true
	load_ms = maxf(float(now_usec - started_usec) / 1000.0, 0.0)
	metadata["surface"] = surface
	ready_sample = snapshot.duplicate(true)
	previous_usec = -1


func observe(playing: bool, now_usec: int) -> bool:
	# Wall-clock deltas include a slow frame instead of hiding it behind a
	# capped engine delta. Resume starts a new interval, not a huge hitch.
	if not ready or not playing:
		previous_usec = -1
		return false
	var previous := previous_usec
	previous_usec = now_usec
	if previous < 0 or now_usec <= previous:
		return false
	var dt := float(now_usec - previous) / 1000000.0
	active_seconds += dt
	frames += 1
	if dt >= HITCH_SECONDS:
		hitch_frames += 1
	worst_ms = maxf(worst_ms, dt * 1000.0)
	sample_elapsed += dt
	if sample_elapsed < SAMPLE_SECONDS:
		return false
	sample_elapsed = fmod(sample_elapsed, SAMPLE_SECONDS)
	return true


func add_sample(snapshot: Dictionary) -> void:
	samples += 1
	for key in snapshot:
		var value: Variant = snapshot[key]
		if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 0.0:
			continue
		peaks[key] = maxf(float(peaks.get(key, 0.0)), float(value))
		totals[key] = float(totals.get(key, 0.0)) + float(value)
		counts[key] = int(counts.get(key, 0)) + 1


func finish(aborted: bool, final_sample: Dictionary) -> Dictionary:
	var averages := {}
	for key in totals:
		averages[key] = float(totals[key]) / maxi(int(counts[key]), 1)
	return {
		"schema": 1,
		"date_utc": Time.get_datetime_string_from_system(true),
		"configuration": metadata.duplicate(true),
		"aborted": aborted,
		"loading_ms": load_ms if ready else null,
		"active_seconds": active_seconds,
		"frames": frames,
		"average_fps": float(frames) / active_seconds if active_seconds > 0.0 else null,
		"worst_frame_ms": worst_ms if frames > 0 else null,
		"frames_at_least_50ms": hitch_frames,
		"monitor_samples": samples,
		"before_load": before_load.duplicate(true),
		"first_playable_frames": ready_sample.duplicate(true),
		"active_average": averages,
		"active_peak": peaks.duplicate(true),
		"after_match_cleanup": final_sample.duplicate(true),
	}


static func memory_mib(bytes: float) -> Variant:
	# Some release builds/backends cannot report these values. Do not
	# misrepresent an unavailable monitor as zero memory consumption.
	return bytes / MIB if bytes > 0.0 and is_finite(bytes) else null


static func monitors() -> Dictionary:
	return {
		"engine_static_memory_mib": memory_mib(Performance.get_monitor(Performance.MEMORY_STATIC)),
		"reported_video_memory_mib": memory_mib(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"process_ms": Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		"physics_ms": Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
	}


static func bounded_history(previous: Array, report: Dictionary) -> Array:
	var history := []
	for item in previous:
		if item is Dictionary:
			history.append(item)
	history.append(report)
	while history.size() > HISTORY_LIMIT:
		history.pop_front()
	return history


static func read_history() -> Array:
	if not FileAccess.file_exists(REPORT_PATH):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(REPORT_PATH))
	if not parsed is Array:
		return []
	var clean := []
	for item in parsed:
		if item is Dictionary:
			clean.append(item)
	return clean.slice(maxi(0, clean.size() - HISTORY_LIMIT))


static func save_report(report: Dictionary) -> bool:
	# Read before opening in WRITE mode (which truncates the existing file).
	var history := bounded_history(read_history(), report)
	var file := FileAccess.open(REPORT_PATH, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(history, "  "))
	file.flush()
	return file.get_error() == OK


static func describe_latest(history: Array) -> String:
	if history.is_empty() or not history.back() is Dictionary:
		return "Registro local opcional. Jogue uma partida para medir FPS, carregamento e memória."
	var last: Dictionary = history.back()
	var fps: Variant = last.get("average_fps")
	var loading: Variant = last.get("loading_ms")
	var memory: Variant = last.get("active_peak", {}).get("engine_static_memory_mib")
	var fps_text := "%.1f FPS" % float(fps) if fps != null else "FPS indisponível"
	var loading_text := "%.2f s" % (float(loading) / 1000.0) if loading != null else "indisponível"
	var memory_text := "%.1f MiB" % float(memory) if memory != null else "indisponível"
	return "Último registro: %s | carga: %s | memória do motor: %s. Histórico: %d/%d." % [fps_text, loading_text, memory_text, history.size(), HISTORY_LIMIT]
