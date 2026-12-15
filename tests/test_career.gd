extends RefCounted
## Career: schedule, tables, playoffs, promotion/relegation, upgrades, save/load.

var runner


func _new() -> Career:
	return Career.create(77)


func test_structure() -> void:
	var c := _new()
	runner.check(c.teams.size() == 64, "64 teams")
	for d in Career.DIVS:
		runner.check(c.divisions[d].size() == 16, "16 per division")
	runner.check(c.user_div() == 3, "user starts in Division 4")
	runner.check(c.user().rating() < c.team(c.divisions[0][0]).rating(), "user weaker than a Division 1 club")


func test_round_robin_complete() -> void:
	var c := _new()
	for d in Career.DIVS:
		var seen := {}
		for r in Career.ROUNDS:
			var in_round := {}
			for g in c.fixtures[d][r]:
				runner.check(not in_round.has(g[0]) and not in_round.has(g[1]), "team twice in a round")
				in_round[g[0]] = true
				in_round[g[1]] = true
				var key := "%d-%d" % [mini(g[0], g[1]), maxi(g[0], g[1])]
				runner.check(not seen.has(key), "pair repeated " + key)
				seen[key] = true
		runner.check(seen.size() == 120, "every pair once, got %d" % seen.size())


func _play_user(c: Career, gf: int, ga: int) -> void:
	var fx := c.next_user_fixture()
	var home: bool = fx[0] == c.user_team
	c.record_user_match({"score": [gf, ga] if home else [ga, gf]})
	c.confirm_upgrades([])


func test_full_season_flow() -> void:
	var c := _new()
	var guard := 0
	while c.phase != "offseason" and guard < 40:
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			_play_user(c, 3, 0)
		guard += 1
	runner.check(c.phase == "offseason", "season ended, phase " + c.phase)
	var tb: Dictionary = c.table[0]
	for tid in tb:
		runner.check(tb[tid]["p"] == 15, "15 games each")
	runner.check(c.history.size() == 1, "history entry")
	# winning every game: champions of Division 4 playoffs -> promoted
	runner.check(c.user_div() == 2, "user promoted to Division 3, now in %d" % (c.user_div() + 1))
	for d in Career.DIVS:
		runner.check(c.divisions[d].size() == 16, "division sizes stay 16")
	c.next_season()
	runner.check(c.phase == "league" and c.matchday == 0 and c.season == 2, "new season")
	var pd: PlayerData = c.user().players[0]
	runner.check(pd.season_records.size() == 1 and int(pd.season_records[0]["year"]) == 1, "finished player season archived")
	runner.check(int(pd.season["apps"]) == 0 and int(pd.season_records[0]["apps"]) > 0, "new season resets current stats only")


func test_losing_everything_keeps_user_in_div4() -> void:
	var c := _new()
	var guard := 0
	while c.phase != "offseason" and guard < 40:
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			_play_user(c, 0, 4)
		guard += 1
	runner.check(c.user_div() == 3, "still Division 4")
	runner.check(c.standings(3)[15] == c.user_team or c.user_div() == 3, "bottom")


func test_upgrades() -> void:
	var c := _new()
	var before: int = (c.user().players[5] as PlayerData).stat("sht")
	c.apply_upgrades(["", "", "", "", "", "sht"], 3)
	runner.check((c.user().players[5] as PlayerData).stat("sht") == mini(before + 3, 20), "stat +3")
	var s := c._award(4, 0, c.divisions[0][0])
	runner.check(s["level"] >= 3, "big win vs strong team gives a high level: %s" % s)
	var s2 := c._award(0, 3, c.divisions[3][0])
	runner.check(s2["level"] == 0, "defeat gives nothing")


func test_save_load_roundtrip() -> void:
	var c := _new()
	_play_user(c, 2, 1)
	var d := c.to_dict()
	var txt := JSON.stringify(d)
	var c2 := Career.from_dict(JSON.parse_string(txt))
	runner.check(c2.matchday == c.matchday and c2.user_team == c.user_team, "basic fields")
	runner.check(c2.standings(3) == c.standings(3), "same table")
	runner.check(c2.user().name == c.user().name, "team")
	runner.check(c2.next_user_fixture() == c.next_user_fixture(), "same next fixture")
	_play_user(c2, 1, 1)
	runner.check(c2.matchday == c.matchday + 1, "continues")


func test_many_seasons_stay_consistent() -> void:
	var c := _new()
	for season in 4:
		var guard := 0
		while c.phase != "offseason" and guard < 40:
			if c.next_user_fixture().is_empty():
				c.skip_without_user()
			else:
				_play_user(c, 2, 1)
			guard += 1
		c.next_season()
	var all := {}
	for d in Career.DIVS:
		for tid in c.divisions[d]:
			runner.check(not all.has(tid), "team in two divisions")
			all[tid] = true
	runner.check(all.size() == 64, "all teams placed")
	print("    after 4 seasons user in %s, rating %.1f" % [Career.div_name(c.user_div()), c.user().rating()])
	runner.check(c.user_div() <= 1, "steady winner should climb")


func test_individual_rewards() -> void:
	var ps: Array = []
	for i in 12:
		ps.append({"play_ticks": 100})
	ps[6]["goals"] = 3
	ps[7]["red"] = 1
	runner.check(Career.individual_levels(2, ps, 1, false) == [3, 1, 2, 2, 2, 2], "individual away rewards")
	runner.check(Career.individual_levels(2, ps, 0, false) == [2, 2, 2, 2, 2, 2], "home side isolated")
	runner.check(Career.individual_levels(4, ps, 1, true) == [0, 0, 0, 0, 0, 0], "aborted rewards zero")
	runner.check(Career.individual_levels(2, [], 0, false) == [2, 2, 2, 2, 2, 2], "legacy rewards")
	var c := _new()
	var fx := c.next_user_fixture()
	var home: bool = fx[0] == c.user_team
	var summary := c.record_user_match({"score": [3, 0] if home else [0, 3], "pstats": ps})
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(restored != null and restored.pending_summary, "pending individual rewards survive save")
	if restored != null:
		runner.check(restored.pending_player_level(0) == int(summary["player_levels"][0]), "individual reward restored")
		var before := (restored.user().players[0] as PlayerData).stat("sht")
		var earned := restored.pending_player_level(0)
		runner.check(restored.confirm_upgrades(["sht"]), "claim individual rewards")
		runner.check((restored.user().players[0] as PlayerData).stat("sht") == mini(before + earned, C.STAT_MAX), "individual amount applied")
		runner.check(not restored.confirm_upgrades(["sht"]), "no duplicate reward")


func test_player_history_and_rating() -> void:
	var c := _new()
	var ps: Array = []
	for i in 12:
		ps.append({"play_ticks": 100, "goals": 2})
	var fx := c.next_user_fixture()
	var home: bool = fx[0] == c.user_team
	c.record_user_match({"score": [3, 0] if home else [0, 3], "pstats": ps})
	var pd: PlayerData = c.user().players[0]
	runner.check(int(pd.season["rated_matches"]) == 1 and int(pd.career["best_rating"]) == 77, "actual rating recorded")
	var prior := pd.stat("sht")
	c.confirm_upgrades(["sht"])
	runner.check(int(pd.career["upgrade_points"]) == pd.stat("sht") - prior, "only applied gains counted")
	pd.archive_season(1, "GK")
	pd.archive_season(1, "GK")
	runner.check(pd.season_records.size() == 1, "season archive idempotent")
	for year in range(2, 13):
		pd.archive_season(year, "GK")
	runner.check(pd.season_records.size() == 10 and int(pd.season_records[0]["year"]) == 3, "bounded season history")
	var restored := PlayerData.from_dict(JSON.parse_string(JSON.stringify(pd.to_dict())))
	runner.check(restored.season_records.size() == 10 and PlayerData.average_rating(restored.career) == "7.7", "history survives round trip")
	var old := pd.to_dict()
	old.erase("season_records")
	old["career"].erase("rated_matches")
	old["career"].erase("rating_tenths")
	var legacy := PlayerData.from_dict(old)
	runner.check(legacy.season_records.is_empty() and PlayerData.average_rating(legacy.career) == "—", "no invented legacy ratings")


func test_individual_training_earned_sessions_and_limits() -> void:
	var c := _new()
	var pd: PlayerData = c.user().players[0]
	var before := pd.stat("kep")
	runner.check(not c.train_player(0, "kep"), "no unearned sessions")
	for i in 3:
		pd.record_rating(7.0)
	runner.check(c.training_available(0) == 1 and not c.can_train(1, "kep"), "credits are individual")
	runner.check(not c.train_player(0, "sht") and not c.train_player(-1, "kep"), "role and slot validated")
	runner.check(c.train_player(0, "kep") and pd.stat("kep") == before + 1, "training raises chosen attribute")
	runner.check(c.training_available(0) == 0 and not c.train_player(0, "kep"), "cannot repeat spent session")
	runner.check(int(pd.career["training_sessions"]) == 1 and int(pd.career["upgrade_points"]) == 1 and pd.training_focus == "kep", "training tracked")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	var rp: PlayerData = restored.user().players[0]
	runner.check(restored.training_available(0) == 0 and rp.training_focus == "kep" and CareerStore.valid(restored.to_dict()), "training persists")
	for i in 3:
		rp.record_rating(7.0)
	rp.stats["kep"] = C.STAT_MAX
	runner.check(not restored.train_player(0, "kep") and restored.training_available(0) == 1, "maxed attribute cannot waste credit")
	var fx := restored.next_user_fixture()
	restored.record_user_match({"score": [1, 1]})
	runner.check(not fx.is_empty() and not restored.train_player(0, "pas"), "pending match reward blocks training")
	restored.confirm_upgrades([])
	runner.check(restored.train_player(0, "pas"), "training available after confirmation")
	var bad := restored.to_dict().duplicate(true)
	bad["teams"][restored.user_team]["players"][0]["career"]["training_sessions"] = 999
	runner.check(not CareerStore.valid(bad), "overspent training saves rejected")
