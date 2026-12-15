extends RefCounted
var runner


func test_commentary_modes_and_recording_ids() -> void:
	var count := 0
	var ids := {}
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		for category in CommentaryCatalog.BANK:
			for line in CommentaryCatalog.lines(field, category):
				count += 1
				runner.check(not ids.has(line["id"]), "unique recording id")
				ids[line["id"]] = true
				runner.check(str(line["audio"]).begins_with(CommentaryCatalog.ROOT + "/" + CommentaryCatalog.mode_for(field)), "mode-specific local audio path")
				runner.check(str(line["audio"]).ends_with(".ogg") and not str(line["text"]).is_empty(), "recordable original line")
	runner.check(count == 117, "catalog matches recording sheet")
	runner.check(CommentaryCatalog.lines(C.FIELD_STREET, "save").is_empty(), "street has no keeper calls")
	runner.check(CommentaryCatalog.lines(C.FIELD_COURT, "traffic_begin").is_empty(), "court has no traffic calls")


func test_commentary_prioritizes_goal_and_deduplicates_fire() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 1)
	d.offer_events([{"type": "kick", "kind": "fire_shot"}, {"type": "fire_shot"}, {"type": "skill", "dribble": true}], [0, 0])
	var first := d.advance(0.0)
	runner.check(first.get("category", "") == "fire" and d.pending.is_empty(), "one fire call per tick")
	d.offer_events([{"type": "goal", "own": false}], [1, 0])
	var goal := d.advance(0.0)
	runner.check(goal.get("category", "") == "goal", "goal interrupts fire")
	d.offer("pass")
	runner.check(d.pending.is_empty(), "routine pass cannot queue during goal")
	d.offer("fulltime")
	runner.check(d.advance(0.0).get("category", "") == "fulltime", "fulltime interrupts goal")
	runner.check(CommentaryCatalog.category_for({"type": "goal", "own": false}, C.FIELD_COURT, [1, 1]) == "equalizer", "score-aware equalizer")
	runner.check(CommentaryCatalog.category_for({"type": "goal", "own": true}, C.FIELD_COURT, [1, 1]) == "own_goal", "own goal takes precedence")


func test_commentary_cooldown_and_variation() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_STREET, 42)
	d.offer("pass")
	var first := d.advance(0.0)
	runner.check(not first.is_empty(), "first pass spoken")
	d.offer("pass")
	runner.check(d.pending.is_empty(), "category cooldown")
	d.advance(20.0)
	d.offer("pass")
	d.advance(2.0)
	# Routine events expire if they sit in a stalled render for too long.
	runner.check(d.active.is_empty(), "stale pending play discarded")
	d.offer("pass")
	var next := d.advance(0.0)
	runner.check(not next.is_empty() and next.get("id", "") != first.get("id", ""), "no consecutive duplicate recording")


func test_commentary_filters_and_density() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_STREET, 4, "low", false)
	d.offer("pass")
	d.offer("down")
	d.offer("save")
	runner.check(d.pending.is_empty(), "low density, role and mode filters")
	d.offer("goal")
	runner.check(d.advance(0.0).get("category", "") == "goal", "essential call retained")
	d.enabled = false
	d.advance(0.0)
	runner.check(d.active.is_empty(), "disabled narration clears active line")
	runner.check(CommentaryCatalog.category_for({"type": "skill", "dribble": false}, C.FIELD_STREET, [0, 0]) == "", "off-ball burst not a dribble")


func test_commentary_subtitles_work_without_audio_and_clear_on_pause() -> void:
	var voice := MatchCommentary.new()
	voice.configure(C.FIELD_STREET, 11, {"commentary_enabled": true, "commentary_subtitles": true, "volume": 0.0})
	voice.offer("traffic_begin")
	voice.update(0.0)
	runner.check(voice.caption().begins_with("Comentarista:") and not voice.speaking(), "silent subtitle fallback")
	voice.stop_lines()
	runner.check(voice.caption().is_empty(), "pause clears subtitle and queue")
	voice.offer("goal")
	voice.update(0.0)
	voice.begin_replay(true)
	runner.check(not voice.caption().is_empty(), "automatic replay preserves goal call")
	voice.begin_replay(false)
	runner.check(voice.caption().is_empty(), "manual replay clears call")
	voice.close()
	voice.offer("start")
	voice.update(0.0)
	runner.check(voice.caption().is_empty(), "closed director cannot restart")
	voice.free()


func test_commentary_rng_never_consumes_match_rng() -> void:
	var pair := TeamFactory.quick_pair(52)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"seed": 82})
	var before := sim.rng.state
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 82)
	for i in 10:
		d.offer("goal")
		d.advance(5.0)
	runner.check(sim.rng.state == before, "presentation RNG independent of physics")
