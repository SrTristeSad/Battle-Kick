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
	runner.check(count == 270, "catalog matches recording sheet")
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


func test_commentary_completed_pass_chain_and_resets() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 81)
	for i in 2:
		d.offer_events([{"type": "receive", "completed_pass_team": 0}], [0, 0])
		runner.check(d.pending.is_empty(), "fewer than three completed passes")
	d.offer_events([{"type": "receive", "completed_pass_team": 0}], [0, 0])
	runner.check(d.advance(0.0).get("category", "") == "pass_chain", "three verified passes trigger contextual call")
	d.clear()
	d.offer_events([{"type": "tackle"}], [0, 0])
	d.clear()
	for i in 2:
		d.offer_events([{"type": "receive", "completed_pass_team": 0}], [0, 0])
	runner.check(d._passing_count == 2, "turnover resets streak")
	d.offer_events([{"type": "receive", "completed_pass_team": 1}], [0, 0])
	runner.check(d._passing_count == 1 and d._passing_team == 1, "different team starts new streak")
	d.offer_events([{"type": "receive", "completed_pass_team": -1}], [0, 0])
	runner.check(d._passing_count == 0, "unverified reception never counts as pass")


func test_commentary_contextual_goal_and_card_priority() -> void:
	var goal := {"type": "goal", "late_lead": true, "overtime": false}
	runner.check(CommentaryCatalog.category_for(goal, C.FIELD_COURT, [2, 1]) == "late_lead", "late lead described accurately")
	goal["overtime"] = true
	runner.check(CommentaryCatalog.category_for(goal, C.FIELD_STREET, [2, 1]) == "golden_goal", "golden goal takes priority")
	goal["own"] = true
	runner.check(CommentaryCatalog.category_for(goal, C.FIELD_STREET, [2, 1]) == "own_goal", "own goal still identified")
	runner.check(CommentaryCatalog.category_for({"type": "foul", "card": "second_yellow"}, C.FIELD_COURT, [0, 0]) == "red_card", "second yellow is expulsion")
	runner.check(CommentaryCatalog.category_for({"type": "foul", "card": "red", "penalty": true}, C.FIELD_COURT, [0, 0]) == "penalty", "penalty retains existing call")


func test_commentary_local_pack_and_bounded_cache() -> void:
	var line := CommentaryCatalog.lines(C.FIELD_STREET, "goal")[0]
	runner.check(MatchCommentary.user_audio_path(line["audio"]).begins_with("user://commentary/pt_br/gozinho/"), "local pack preserves mode and role")
	runner.check(MatchCommentary.user_audio_path("res://other/file.ogg").is_empty(), "no unrelated external lookup")
	runner.check(MatchCommentary.user_audio_path(CommentaryCatalog.ROOT + "/../escape.ogg").is_empty(), "no traversal")
	var player := MatchCommentary.new()
	var audio := AudioStreamWAV.new()
	for i in range(MatchCommentary.MAX_CACHED_CLIPS + 5):
		player._remember(str(i), audio)
	runner.check(player._cache.size() == MatchCommentary.MAX_CACHED_CLIPS and not player._cache.has("0"), "old audio evicted")
	player.close()
	runner.check(player._cache.is_empty() and player._recent.is_empty(), "cache cleared on match exit")
	player.free()


func test_commentary_mix_has_smooth_attack_and_release() -> void:
	var half := Sfx.duck_step(0.0, true, Sfx.DUCK_ATTACK * 0.5)
	runner.check(is_equal_approx(half, 0.5), "gradual voice attack")
	runner.check(is_equal_approx(Sfx.duck_step(half, true, Sfx.DUCK_ATTACK), 1.0), "bounded attenuation")
	runner.check(Sfx.duck_step(1.0, false, 0.1) > 0.5, "crowd fades back slowly")
	runner.check(Sfx.duck_step(1.0, false, Sfx.DUCK_RELEASE) == 0.0, "original crowd gain restored")


func test_commentary_distinguishes_football_events_from_combat() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		runner.check(CommentaryCatalog.category_for({"type": "shot_block"}, field, [0, 0]) == "shot_block", "football block distinct")
		runner.check(CommentaryCatalog.category_for({"type": "combat_hit", "blocked": true}, field, [0, 0]) == "block", "combat block unchanged")
		runner.check(CommentaryCatalog.category_for({"type": "combination"}, field, [0, 0]) == "combination", "completed give-and-go")
		runner.check(CommentaryCatalog.category_for({"type": "aerial", "shot": false}, field, [0, 0]) == "", "clearance not an aerial shot")
		runner.check(CommentaryCatalog.category_for({"type": "aerial", "shot": true}, field, [0, 0]) == "aerial_shot", "aerial finish")
		runner.check(CommentaryCatalog.category_for({"type": "cross"}, field, [0, 0]) == "cross", "real cross")
		runner.check(CommentaryCatalog.category_for({"type": "tackle", "won_ball": false}, field, [0, 0]) == "", "no false recovery")
	runner.check(CommentaryCatalog.category_for({"type": "save", "catch": false}, C.FIELD_COURT, [0, 0]) == "parry", "specific keeper parry")
	runner.check(CommentaryCatalog.lines(C.FIELD_STREET, "parry").is_empty(), "no street keeper")


func test_commentary_rebound_needs_same_team_and_recent_contact() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 9)
	d.offer_events([{"type": "shot_block", "attacking_team": 0}], [0, 0])
	runner.check(d.advance(0.0).get("category") == "shot_block", "block announced")
	d.offer_events([{"type": "control", "team": 0}, {"type": "kick", "kind": "shot", "team": 0}], [0, 0])
	runner.check(d.advance(0.0).get("category") == "rebound", "same team shoots the loose rebound")
	d.clear()
	d.offer_events([{"type": "save", "catch": false, "attacking_team": 1}], [0, 0])
	d.offer_events([{"type": "control", "team": 0}, {"type": "kick", "kind": "shot", "team": 0}], [0, 0])
	runner.check(d._rebound_team == -1 and d.pending.get("category", "") != "rebound", "opposing possession cancels rebound")
	d.clear()
	d.offer_events([{"type": "shot_block", "attacking_team": 0}], [0, 0])
	d.advance(3.1)
	d.offer_events([{"type": "kick", "kind": "shot", "team": 0}], [0, 0])
	runner.check(d.pending.get("category", "") != "rebound", "expired rebound not announced")
	d.clear()
	d.offer_events([{"type": "kick", "kind": "shot", "team": 1}, {"type": "post"}], [0, 0])
	runner.check(d._rebound_team == 1, "post follows verified shot team")
	d.clear()
	runner.check(d._rebound_team == -1, "pause clears tactical context")


func test_commentary_counterattack_and_goal_priority() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_STREET, 12)
	d.offer_events([{"type": "kick", "kind": "pass", "team": 0, "counter": true}], [0, 0])
	runner.check(d.advance(0.0).get("category") == "counterattack", "forward release in transition")
	d.offer_events([{"type": "shot_block", "attacking_team": 0}, {"type": "goal", "own": false}], [1, 0])
	runner.check(d.advance(0.0).get("category") == "goal", "goal interrupts tactical chatter")


func test_commentary_uses_confirmed_special_action_metadata() -> void:
	for field: int in [C.FIELD_COURT, C.FIELD_STREET]:
		var cases := [
			[{"type": "kick", "kind": "shot", "style": KickPresentation.STYLE_PLACED}, "placed_shot"],
			[{"type": "kick", "kind": "shot", "style": KickPresentation.STYLE_FIRST_SHOT}, "first_shot"],
			[{"type": "kick", "kind": "flick"}, "flick"],
			[{"type": "aerial", "kind": MatchSim.AER_HEADER, "shot": true}, "header"],
			[{"type": "aerial", "kind": MatchSim.AER_VOLLEY, "shot": true}, "volley"],
			[{"type": "aerial", "kind": MatchSim.AER_BICYCLE, "shot": true}, "bicycle"],
			[{"type": "skill", "dribble": true, "technique": SkillTechnique.STEP_OVER}, "step_over"],
			[{"type": "skill", "dribble": true, "technique": SkillTechnique.CUT}, "lateral_cut"],
			[{"type": "skill", "dribble": true, "technique": SkillTechnique.TURN}, "turn_back"],
			[{"type": "skill", "dribble": true, "technique": SkillTechnique.BURST}, "dribble_burst"],
			[{"type": "skill", "dribble": true}, "dribble_attempt"],
			[{"type": "combat_hit", "empowered": true, "blocked": false}, "powered_hit"]]
		for row in cases:
			var category := CommentaryCatalog.category_for(row[0], field, [0, 0])
			runner.check(category == row[1] and CommentaryCatalog.lines(field, category).size() == 3, "real event selects recorded subtype: " + str(row[1]))
		runner.check(CommentaryCatalog.category_for({"type": "receive", "height": 1.3, "chest": false}, field, [0, 0]) == "", "height alone cannot claim chest reception")
		runner.check(CommentaryCatalog.category_for({"type": "receive", "chest": true}, field, [0, 0]) == "chest_control", "verified chest reception")
		runner.check(CommentaryCatalog.category_for({"type": "combat_hit", "empowered": true, "blocked": true}, field, [0, 0]) == "block", "guard overrides powered attack")
		runner.check(CommentaryCatalog.category_for({"type": "aerial", "kind": MatchSim.AER_HEADER, "shot": false}, field, [0, 0]) == "", "clearance never becomes headed finish")


func test_commentary_outcome_overrides_launch_and_traffic_resume() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 900)
	d.offer_events([{"type": "kick", "kind": "fire_shot", "team": 0, "touch_id": 4}, {"type": "save", "catch": false, "attacking_team": 0, "touch_id": 5}], [0, 0])
	runner.check(d.advance(0.0).get("category") == "parry", "same tick result replaces launch, despite lower priority")
	d.clear()
	d.offer("fire")
	# Move past the previous call's cooldown if needed.
	d.advance(0.0)
	d.offer_events([{"type": "post", "touch_id": 6}], [0, 0])
	runner.check(d.advance(0.0).get("category") == "post", "confirmed post can interrupt fire announcement")
	d.clear()
	d.offer("shot")
	d.offer_events([{"type": "control", "team": 1}], [0, 0])
	runner.check(d.pending.is_empty(), "unspoken shot removed after another possession")
	var street := CommentaryDirector.new()
	street.configure(C.FIELD_STREET, 901)
	street.offer_events([{"type": "traffic_begin"}], [0, 0])
	runner.check(street.advance(0.0).get("category") == "traffic_begin", "traffic stops play")
	street.offer_events([{"type": "traffic_end"}], [0, 0])
	runner.check(street.advance(0.0).get("category") == "traffic_end", "resume immediately replaces contradictory older line")
	street.clear()
	street.offer("shot")
	street.advance(1.1)
	runner.check(street.pending.is_empty() and street.active.is_empty(), "short-lived launch expires before late playback")


func test_commentary_rebound_requires_matching_ball_contact_when_available() -> void:
	var d := CommentaryDirector.new()
	d.configure(C.FIELD_COURT, 902)
	d.offer_events([{"type": "kick", "kind": "shot", "team": 0, "touch_id": 20}, {"type": "post", "touch_id": 21}], [0, 0])
	runner.check(d._rebound_team == -1, "post from a new contact cannot inherit old shot")
	d.clear()
	d.offer_events([{"type": "shot_block", "attacking_team": 0, "touch_id": 22}], [0, 0])
	d.offer_events([{"type": "kick", "kind": "shot", "team": 0, "prior_touch": 23, "touch_id": 24}], [0, 0])
	runner.check(d.pending.get("category", "") != "rebound", "unrelated same-team shot is not rebound")
	d.clear()
	d.offer_events([{"type": "save", "catch": false, "attacking_team": 0, "touch_id": 25}], [0, 0])
	d.offer_events([{"type": "kick", "kind": "shot", "team": 0, "prior_touch": 25, "touch_id": 26}], [0, 0])
	runner.check(d.pending.get("category", "") == "rebound", "verified follow-up retains rebound priority")
	d.clear()
	for i in 2:
		d.offer_events([{"type": "receive", "completed_pass_team": 0}], [0, 0])
	d.advance(8.1)
	d.offer_events([{"type": "receive", "completed_pass_team": 0}], [0, 0])
	runner.check(d._passing_count == 1 and d.pending.is_empty(), "long interruption resets pass sequence")


func test_commentary_recording_csv_matches_catalog_exactly() -> void:
	var file := FileAccess.open("res://docs/commentary_pt_br.csv", FileAccess.READ)
	runner.check(file != null, "recording manifest exists")
	if file == null:
		return
	file.get_csv_line(";")
	var expected := {}
	for field: int in [C.FIELD_COURT, C.FIELD_STREET]:
		for category in CommentaryCatalog.BANK:
			for line in CommentaryCatalog.lines(field, category):
				expected[line["id"]] = line
	var seen := {}
	while not file.eof_reached():
		var row := file.get_csv_line(";")
		if row.size() == 1 and row[0].is_empty():
			continue
		runner.check(row.size() == 7, "seven recording columns")
		if row.size() != 7:
			continue
		var id := row[0] + "/" + row[3]
		runner.check(expected.has(id) and not seen.has(id), "unique catalog recording: " + id)
		if not expected.has(id):
			continue
		var line: Dictionary = expected[id]
		runner.check(row[1] == line["role"] and row[2] == line["category"] and row[5] == line["text"] and "res://" + row[6] == line["audio"], "manifest matches exact spoken text and path: " + id)
		seen[id] = true
	file.close()
	runner.check(seen.size() == expected.size() and seen.size() == 270, "all catalog lines present in manifest")
