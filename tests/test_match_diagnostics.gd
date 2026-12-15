extends RefCounted
var runner


func test_diagnostics_excludes_loading_pause_and_replay_intervals() -> void:
	var d := MatchDiagnostics.new()
	d.begin(1000000, {"field": C.FIELD_STREET}, {"nodes": 20})
	runner.check(not d.observe(true, 1500000), "loading excluded")
	d.mark_ready(2500000, C.SURFACE_ASPHALT, {"nodes": 100})
	d.observe(true, 3000000)
	d.observe(true, 3010000)
	d.observe(false, 3020000)
	d.observe(true, 9000000)
	d.observe(true, 9080000)
	var report := d.finish(false, {"nodes": 90})
	runner.check(report["loading_ms"] == 1500.0, "load measured to first playable frames")
	runner.check(report["frames"] == 2 and is_equal_approx(report["active_seconds"], 0.09), "pause and initial frame excluded")
	runner.check(report["frames_at_least_50ms"] == 1 and is_equal_approx(report["worst_frame_ms"], 80.0), "actual slow frame retained")
	runner.check(is_equal_approx(report["average_fps"], 2.0 / 0.09), "weighted FPS from elapsed time")
	runner.check(report["before_load"]["nodes"] == 20 and report["after_match_cleanup"]["nodes"] == 90, "separate memory checkpoints")


func test_diagnostics_samples_and_unavailable_memory() -> void:
	var d := MatchDiagnostics.new()
	d.begin(0, {}, {})
	d.mark_ready(0, C.SURFACE_DIRT, {})
	d.observe(true, 0)
	runner.check(not d.observe(true, 500000) and d.observe(true, 1000000), "monitor cadence once per active second")
	d.add_sample({"draw_calls": 30, "engine_static_memory_mib": null, "nodes": 40})
	d.add_sample({"draw_calls": 50, "engine_static_memory_mib": 16.0, "nodes": 45})
	var report := d.finish(true, {})
	runner.check(report["active_average"]["draw_calls"] == 40.0 and report["active_peak"]["draw_calls"] == 50.0, "monitor aggregate and peak")
	runner.check(report["active_average"]["engine_static_memory_mib"] == 16.0 and report["aborted"], "unavailable sample excluded, interrupted match marked")
	runner.check(MatchDiagnostics.memory_mib(0.0) == null and MatchDiagnostics.memory_mib(1048576.0) == 1.0, "memory units and unavailable data")
	d.begin(0, {}, {})
	report = d.finish(false, {})
	runner.check(report["average_fps"] == null and report["loading_ms"] == null and report["monitor_samples"] == 0, "empty session is not a zero-FPS benchmark")


func test_diagnostics_history_is_bounded_and_readable() -> void:
	var history := []
	for i in 20:
		history = MatchDiagnostics.bounded_history(history, {"id": i})
	runner.check(history.size() == MatchDiagnostics.HISTORY_LIMIT and history.front()["id"] == 8 and history.back()["id"] == 19, "only twelve newest sessions")
	runner.check(MatchDiagnostics.bounded_history(["invalid"], {"id": 1}).size() == 1, "malformed old rows ignored")
	var label := MatchDiagnostics.describe_latest([{"average_fps": 59.5, "loading_ms": 1234.0, "active_peak": {}}])
	runner.check(label.contains("59.5 FPS") and label.contains("indisponível"), "readable summary with missing memory")
