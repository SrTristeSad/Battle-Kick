extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT) -> MatchSim:
	var pair := TeamFactory.quick_pair(733)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	return sim


func _seed_frames(sim: MatchSim) -> void:
	for i in 90:
		sim.ball.pos.x = float(i) * 0.01
		sim._record()


func _event(sim: MatchSim, archive: MatchHighlights, event: Dictionary, gap: int = 90) -> void:
	sim.tick_n += gap
	sim.time_played += float(gap) * C.TICK
	sim.events = [event]
	sim._record()
	archive.observe(sim)


func test_highlights_preserve_real_snapshots_after_ring_overwrite_and_playback_clear() -> void:
	var sim := _sim()
	var archive := MatchHighlights.new()
	_seed_frames(sim)
	var rng := sim.rng.state
	_event(sim, archive, {"type": "goal", "team": 0, "scorer": 1})
	var id := sim.tick_n
	var frames := archive.frames_for(id)
	runner.check(frames.size() >= MatchHighlights.MIN_FRAMES, "goal retained")
	var last: PackedFloat32Array = frames.back()
	for i in MatchSim.REPLAY_TICKS + 10:
		sim.ball.pos.x = 10.0
		sim._record()
	runner.check(archive.frames_for(id).back() == last, "archive survives replay ring wrap")
	frames.clear()
	runner.check(not archive.frames_for(id).is_empty(), "returning from playback cannot clear archive")
	var summary := archive.summary()
	runner.check(summary.size() == 1 and not summary[0].has("frames") and summary[0]["name"] == (sim.players[1] as SimPlayer).data.name, "metadata excludes large frame arrays")
	runner.check(sim.rng.state == rng, "no simulation RNG consumed")


func test_highlight_priority_replaces_launch_and_keeps_bounded_chronology() -> void:
	var sim := _sim()
	var archive := MatchHighlights.new()
	_seed_frames(sim)
	_event(sim, archive, {"type": "aerial", "shot": true, "kind": MatchSim.AER_HEADER, "by": 1})
	_event(sim, archive, {"type": "goal", "team": 0, "scorer": 1}, 30)
	runner.check(archive.summary().size() == 1 and archive.summary()[0]["kind"] == "goal", "real goal replaces overlapping shot")
	for i in 8:
		_event(sim, archive, {"type": "save", "by": 6, "attacking_team": 0, "catch": true})
	runner.check(archive.clips.size() == MatchHighlights.MAX_CLIPS, "bounded archive")
	_event(sim, archive, {"type": "goal", "team": 1, "scorer": 7, "overtime": true})
	var rows := archive.summary()
	runner.check(rows.size() == MatchHighlights.MAX_CLIPS and rows.back()["title"] == "Gol de ouro", "decisive goal replaces weaker clip")
	var previous := -1
	for row in rows:
		runner.check(int(row["id"]) > previous and archive.frames_for(int(row["id"])).size() <= int(MatchHighlights.CLIP_SECONDS * 60.0), "chronological bounded frames")
		previous = int(row["id"])
	archive.clear()
	runner.check(archive.summary().is_empty(), "session cleanup")


func test_highlights_ignore_unverified_events_and_respect_replay_setting() -> void:
	var sim := _sim(C.FIELD_STREET)
	var archive := MatchHighlights.new()
	runner.check(MatchHighlights.enabled(sim, {}) and not MatchHighlights.enabled(sim, {"replays": false}), "existing replay preference")
	sim.practice = true
	runner.check(not MatchHighlights.enabled(sim, {}), "practice has no archive")
	sim.practice = false
	_event(sim, archive, {"type": "goal", "team": 0, "scorer": 1})
	runner.check(archive.clips.is_empty(), "insufficient snapshots never create fake clip")
	_seed_frames(sim)
	_event(sim, archive, {"type": "save", "by": 6, "attacking_team": -1})
	_event(sim, archive, {"type": "aerial", "shot": false, "by": 1})
	_event(sim, archive, {"type": "post", "speed": 0.2})
	_event(sim, archive, {"type": "windup", "kind": "shot", "by": 1})
	runner.check(archive.clips.is_empty(), "routine/uncertain events do not become highlights")
	_event(sim, archive, {"type": "shot_block", "by": 7})
	runner.check(archive.summary().size() == 1 and archive.summary()[0]["team"] == 1, "confirmed block attributed to defender")
