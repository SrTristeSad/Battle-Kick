extends RefCounted
var runner


func _record(c: Career, gf: int, ga: int, token: String = "") -> Dictionary:
	var fx := c.next_user_fixture()
	var home: bool = fx[0] == c.user_team
	return c.record_user_match({"score": [gf, ga] if home else [ga, gf]}, token)


func _finish(c: Career, gf: int = 3, ga: int = 0) -> void:
	for i in 25:
		if c.phase == "offseason":
			break
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			_record(c, gf, ga)
			c.confirm_upgrades([])


func test_calendar_home_and_away_are_balanced() -> void:
	for seed in [5, 77, 419]:
		var c := Career.create(seed)
		for d in Career.DIVS:
			var home := {}
			var away := {}
			for round_matches in c.fixtures[d]:
				for pair in round_matches:
					home[pair[0]] = int(home.get(pair[0], 0)) + 1
					away[pair[1]] = int(away.get(pair[1], 0)) + 1
			for id in c.divisions[d]:
				runner.check(int(home[id]) + int(away[id]) == Career.ROUNDS and absi(int(home[id]) - int(away[id])) == 1, "seven or eight home games")


func test_pending_reward_survives_save_and_is_consumed_once() -> void:
	var c := Career.create(37)
	var token := c.fixture_token()
	var summary := _record(c, 9, 0, token)
	runner.check(c.pending_summary and int(summary["level"]) > 0, "earned pending reward")
	var loaded := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(loaded.pending_summary and loaded.last_summary["fixture"] == token, "pending result restored")
	var before := (loaded.user().players[5] as PlayerData).stat("sht")
	runner.check(loaded.confirm_upgrades(["", "", "", "", "", "sht"]), "reward consumed")
	var upgraded := (loaded.user().players[5] as PlayerData).stat("sht")
	runner.check(upgraded == mini(C.STAT_MAX, before + int(summary["level"])), "original level applied")
	runner.check(not loaded.confirm_upgrades(["", "", "", "", "", "sht"]) and (loaded.user().players[5] as PlayerData).stat("sht") == upgraded, "reward never applied twice")
	var again := Career.from_dict(JSON.parse_string(JSON.stringify(loaded.to_dict())))
	runner.check(not again.pending_summary, "consumption persisted")
	var old := c.to_dict()
	old.erase("last_summary")
	old.erase("pending_summary")
	old["version"] = 1
	runner.check(not Career.from_dict(old).pending_summary, "legacy save invents no rewards")


func test_stale_callbacks_and_invalid_scores_cannot_advance_career() -> void:
	var c := Career.create(57)
	var token := c.fixture_token()
	var before := c.rng.state
	runner.check(c.record_user_match({"score": [-1, 0]}, token).is_empty(), "negative score rejected")
	runner.check(c.record_user_match({"score": [2.5, 0]}, token).is_empty(), "fractional score rejected")
	c.skip_without_user()
	runner.check(c.matchday == 0 and c.rng.state == before, "cannot skip real user match")
	_record(c, 3, 1, token)
	var after := c.rng.state
	var count := int((c.user().players[1] as PlayerData).season["apps"])
	runner.check(_record(c, 3, 1).is_empty(), "pending upgrade blocks subsequent match")
	c.confirm_upgrades([])
	runner.check(_record(c, 3, 1, token).is_empty(), "duplicate callback with old token rejected")
	runner.check(c.matchday == 1 and c.rng.state == after and (c.user().players[1] as PlayerData).season["apps"] == count, "no duplicate stats or RNG consumption")


func test_completed_season_uses_historical_membership() -> void:
	var c := Career.create(22)
	var old := c.divisions.duplicate(true)
	_finish(c)
	runner.check(c.phase == "offseason" and c.user_div() == 2 and c.season_user_div() == 3, "promotion and old standings separate")
	for d in Career.DIVS:
		var standings := c.standings(d)
		runner.check(standings.size() == 16, "finished table contains sixteen clubs")
		for id in standings:
			runner.check(old[d].has(id) and c.table[d][id]["p"] == Career.ROUNDS, "only completed season clubs")
		for row in c.leaders("goals", d, 64):
			runner.check(old[d].has(row[1].id), "leaderboards use actual season membership")
	var rows := c.user_calendar()
	runner.check(rows.size() == 18 and rows[17]["label"] == "Final" and not rows[17]["score"].is_empty(), "completed calendar includes final")
	runner.check(c.history[0]["next_div"] == 2, "promotion recorded")
	var loaded := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(loaded.season_user_div() == 3 and loaded.user_calendar() == rows, "offseason calendar survives save")
	loaded.next_season()
	runner.check(loaded.season_user_div() == 2 and loaded.user_calendar().size() == 15 and loaded.user_calendar()[0]["score"].is_empty(), "new season starts fresh")


func test_calendar_marks_next_and_completed_games() -> void:
	var c := Career.create(16)
	var rows := c.user_calendar()
	runner.check(rows.size() == Career.ROUNDS and rows[0]["current"] and rows[0]["score"].is_empty(), "first fixture marked")
	_record(c, 2, 1)
	rows = c.user_calendar()
	runner.check(not rows[0]["current"] and rows[0]["score"].size() == 2 and rows[1]["current"], "result and upcoming fixture shown")
	c.confirm_upgrades([])
	var current := 0
	for row in rows:
		if row["current"]:
			current += 1
	runner.check(current == 1, "exactly one current fixture")


func test_knockout_tie_is_rejected_and_abandonment_has_no_upgrade() -> void:
	var c := Career.create(58)
	for i in Career.ROUNDS:
		_record(c, 3, 0)
		c.confirm_upgrades([])
	runner.check(c.phase == "playoffs" and not c.next_user_fixture().is_empty(), "qualified for playoffs")
	var token := c.fixture_token()
	var before := c.rng.state
	runner.check(c.record_user_match({"score": [2, 2]}, token).is_empty() and c.stage == 0 and c.rng.state == before, "golden goal required")
	var summary := c.record_user_match({"aborted": true, "score": [100, 0]}, token)
	runner.check(int(summary["level"]) == 0 and bool(summary["aborted"]) and c.stage == 1, "abandonment gives no progression")
	c.confirm_upgrades([])
	runner.check(not c.user_alive_in_playoffs(), "abandonment loses knockout")
