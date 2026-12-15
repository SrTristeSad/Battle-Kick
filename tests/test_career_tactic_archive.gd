extends RefCounted
var runner


func _row(style: int, ticks: int, gf: int, ga: int) -> Dictionary:
	return {"style": style, "ticks": ticks, "goals_for": gf, "goals_against": ga, "released_shots": 3, "passes": 4, "completed_passes": 2, "poss": ticks / 2}


func _result(c: Career, gf: int = 3, ga: int = 1) -> Dictionary:
	var side := 0 if int(c.next_user_fixture()[0]) == c.user_team else 1
	var own := {"team": side, "ticks": 180, "final_style": ClubTactics.POSSESSION,
		"styles": [_row(ClubTactics.BALANCED, 60, 0, ga), _row(ClubTactics.POSSESSION, 120, gf, 0)]}
	var opponent := {"team": 1 - side, "ticks": 180, "final_style": ClubTactics.COUNTER,
		"styles": [_row(ClubTactics.COUNTER, 180, ga, gf)]}
	return {"score": [gf, ga] if side == 0 else [ga, gf],
		"report": {"tactics": {"opponent": 1 - side, "user_changes": 1, "opponent_changes": 0,
			"teams": [own, opponent] if side == 0 else [opponent, own]}}}


func test_tactic_archive_official_matches_and_roundtrip() -> void:
	var c := Career.create(448)
	var token := c.fixture_token()
	var result := _result(c)
	c.record_user_match(result, token)
	runner.check(c.tactical_season["matches"] == 1 and c.tactical_season["changes"] == 1, "one official report archived")
	runner.check(c.tactical_season["styles"][0]["goals_against"] == 1 and c.tactical_season["styles"][2]["goals_for"] == 3, "only user side collected")
	c.confirm_upgrades([])
	runner.check(c.record_user_match(result, token).is_empty() and c.tactical_season["matches"] == 1, "stale callback never doubles data")
	c.record_user_match(_result(c), c.fixture_token())
	runner.check(c.tactical_season["matches"] == 2 and c.tactical_season["styles"][2]["ticks"] == 240, "next fixture adds totals")
	var raw: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	runner.check(CareerStore.valid(raw), "save accepted")
	var restored := Career.from_dict(raw)
	runner.check(restored.tactical_season == c.tactical_season and restored.pending_summary, "canonical integers and pending result restored")
	raw["tactical_season"]["styles"][0]["matches"] = 19
	runner.check(not CareerStore.valid(raw), "invalid profile match count rejected")


func test_tactic_archive_ignores_invalid_missing_and_aborted_reports() -> void:
	var c := Career.create(449)
	var result := _result(c)
	var side := 0 if int(c.next_user_fixture()[0]) == c.user_team else 1
	var original := c.tactical_season.duplicate(true)
	for invalid in ["score", "ticks", "duplicate", "fractional", "aborted", "missing"]:
		var bad := result.duplicate(true)
		var report: Dictionary = bad["report"]["tactics"]
		match invalid:
			"score": report["teams"][side]["styles"][0]["goals_for"] = 99
			"ticks": report["teams"][side]["ticks"] += 1
			"duplicate": report["teams"][side]["styles"][1]["style"] = 0
			"fractional": report["teams"][side]["styles"][0]["passes"] = 1.5
			"aborted": bad["aborted"] = true
			"missing": bad.erase("report")
		runner.check(not CareerTacticArchive.append_match(c.tactical_season, bad, side, result["score"]) and c.tactical_season == original, "invalid archive input ignored: " + invalid)
	c.record_user_match({"score": result["score"]}, c.fixture_token())
	runner.check(c.matchday == 1 and c.tactical_season["matches"] == 0, "legacy result advances without fabricated analytics")
	var legacy := c.to_dict().duplicate(true)
	legacy.erase("tactical_season")
	runner.check(CareerStore.valid(legacy) and Career.from_dict(legacy).tactical_season["matches"] == 0, "legacy save compatible")


func test_tactic_archive_captures_final_match_before_season_rollover() -> void:
	var c := Career.create(450)
	for i in 25:
		if c.phase == "offseason":
			break
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			c.record_user_match(_result(c, 3, 0), c.fixture_token())
			c.confirm_upgrades([])
	runner.check(c.phase == "offseason" and c.tactical_season["matches"] == 18, "all league and knockout fixtures recorded")
	runner.check(c.history.back()["tactics"] == c.tactical_season, "final report included before archive")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	runner.check(CareerStore.valid(saved), "completed archive save valid")
	var restored := Career.from_dict(saved)
	restored.next_season()
	runner.check(restored.tactical_season["matches"] == 0 and restored.history.back()["tactics"]["matches"] == 18, "new season resets only live totals")
	runner.check(CareerTacticArchive.lines(restored.history.back()["tactics"]).size() == 3, "two used profiles and coverage line")
