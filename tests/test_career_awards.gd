extends RefCounted
var runner


func _record(c: Career, gf: int, ga: int) -> Dictionary:
	var fx := c.next_user_fixture()
	var home: bool = fx[0] == c.user_team
	return c.record_user_match({"score": [gf, ga] if home else [ga, gf]}, c.fixture_token())


func _play(c: Career, gf: int, ga: int) -> Dictionary:
	var summary := _record(c, gf, ga)
	c.confirm_upgrades([])
	return summary


func _goal(c: Career, id: String) -> Dictionary:
	for goal in CareerAwards.goals(c):
		if goal["id"] == id:
			return goal
	return {}


func _finish(c: Career, gf: int, ga: int) -> void:
	for i in 25:
		if c.phase == "offseason":
			break
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			_play(c, gf, ga)


func test_objectives_count_real_results_without_attribute_bonus() -> void:
	var c := Career.create(17)
	var initial := c.user().rating()
	var summary := _record(c, 2, 0)
	runner.check(summary["new_achievements"].has("first_win") and summary["new_achievements"].has("clean_sheet"), "real first win and clean sheet")
	runner.check(c.user().rating() == initial, "trophies do not modify stats")
	runner.check(int(_goal(c, "points")["value"]) == 3 and int(_goal(c, "clean")["value"]) == 1, "actual league points and clean sheets")
	runner.check(not bool(_goal(c, "qualified")["achieved"]), "early league position is not qualification")
	var rng_state := c.rng.state
	runner.check(CareerAwards.refresh(c).is_empty() and c.rng.state == rng_state, "repeated refresh cannot unlock again or consume RNG")
	c.confirm_upgrades([])
	_play(c, 1, 1)
	_play(c, 2, 1)
	_play(c, 2, 0)
	runner.check(not c.achievements.has("three_wins"), "draw breaks the streak")
	var third := _play(c, 2, 0)
	runner.check(third["new_achievements"].has("three_wins"), "three consecutive victories recognized")
	var fourth_clean := _play(c, 2, 0)
	runner.check(fourth_clean["new_objectives"].has("clean"), "four clean sheets earn one medal")
	var next := _play(c, 1, 0)
	runner.check(not next["new_objectives"].has("clean") and next["new_objectives"].has("points"), "point goal awarded once")
	runner.check(CareerAwards.medal_total(c) == 2, "two distinct current season medals")


func test_qualification_promotion_and_archived_medals() -> void:
	var c := Career.create(29)
	for i in range(Career.ROUNDS - 1):
		_play(c, 3, 0)
	runner.check(not c.achievements.has("qualification") and not c.achievements.has("unbeaten"), "league trophies wait for completion")
	var last := _play(c, 3, 0)
	runner.check(last["new_achievements"].has("qualification") and last["new_achievements"].has("unbeaten"), "complete league earns both trophies")
	runner.check(bool(_goal(c, "qualified")["achieved"]), "qualified objective credited")
	_finish(c, 3, 0)
	runner.check(c.phase == "offseason" and c.achievements.has("promotion") and c.achievements.has("division_title"), "real playoff win and promotion")
	runner.check(not c.achievements.has("cup"), "lower division title not Cup")
	runner.check(c.history[0]["medals"] == 4 and CareerAwards.medal_total(c) == 4, "season snapshot does not double count current medals")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(restored.achievements == c.achievements and CareerAwards.medal_total(restored) == 4, "save restores trophies and medals")
	restored.next_season()
	runner.check(CareerAwards.completed_goals(restored).is_empty() and CareerAwards.medal_total(restored) == 4 and restored.achievements.has("promotion"), "season resets goals but keeps earned records")


func test_failed_season_and_abandoned_match_do_not_award_medals() -> void:
	var c := Career.create(58)
	var summary := c.record_user_match({"aborted": true, "score": [99, 0]}, c.fixture_token())
	runner.check(summary["new_achievements"].is_empty() and summary["new_objectives"].is_empty(), "forfeit cannot fake a trophy")
	c.confirm_upgrades([])
	_finish(c, 0, 4)
	runner.check(c.phase == "offseason" and c.achievements.is_empty() and CareerAwards.medal_total(c) == 0, "CPU playoffs do not credit eliminated club")
	for goal in CareerAwards.goals(c):
		runner.check(bool(goal["settled"]) and not bool(goal["achieved"]), "unsuccessful goals closed")


func test_legacy_migration_only_recovers_proven_trophies() -> void:
	var c := Career.create(41)
	_finish(c, 3, 0)
	c.next_season()
	var old := c.to_dict().duplicate(true)
	old["version"] = 2
	old.erase("achievements")
	for entry in old["history"]:
		entry.erase("objectives")
		entry.erase("medals")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(old)))
	runner.check(restored.achievements.has("qualification") and restored.achievements.has("promotion") and restored.achievements.has("division_title"), "historically proven awards recovered")
	runner.check(not restored.achievements.has("three_wins") and not restored.achievements.has("unbeaten") and not restored.achievements.has("clean_sheet"), "old matches not invented")
	runner.check(CareerAwards.medal_total(restored) == 0, "no invented medals for absent historical records")


func test_pending_result_preserves_unlock_notification() -> void:
	var c := Career.create(62)
	_record(c, 3, 0)
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(restored.pending_summary and restored.last_summary["new_achievements"].has("first_win"), "postmatch unlock notice survives restart")
	runner.check(restored.confirm_upgrades([]) and not restored.confirm_upgrades([]), "reward still consumed exactly once")
	runner.check(restored.achievements.has("first_win") and CareerAwards.refresh(restored).is_empty(), "permanent trophy does not unlock twice")


func _prize(prizes: Array, id: String) -> Dictionary:
	for prize in prizes:
		if prize["id"] == id:
			return prize
	return {}


func test_individual_season_prizes_ties_and_rating_eligibility() -> void:
	var c := Career.create(80)
	var d := c.season_user_div()
	var team := c.user()
	var first: PlayerData = team.players[1]
	var second: PlayerData = team.players[2]
	first.count("goals", 4)
	second.count("goals", 4)
	var other: PlayerData = c.team(c.divisions[0][0]).players[1]
	other.count("goals", 99)
	var gk: PlayerData = team.players[0]
	gk.count("saves", 3)
	first.count("saves", 20)
	for i in 5:
		first.record_rating(8.0)
		second.record_rating(8.0)
	gk.record_rating(10.0)
	var before := c.rng.state
	var prizes := CareerAwards.season_prizes(c, d)
	var scoring := _prize(prizes, "goals")
	runner.check(scoring.get("value", 0) == 4 and scoring.get("winners", []).size() == 2, "shared scoring prize within original division")
	runner.check(_prize(prizes, "saves").get("value", 0) == 3, "goalkeeper prize limited to goalkeepers")
	runner.check(_prize(prizes, "mvp").get("winners", []).size() == 2, "minimum rated matches and shared MVP")
	runner.check(_prize(prizes, "assists").is_empty() and before == c.rng.state, "no zero prize or RNG change")


func test_individual_prizes_archived_and_saved() -> void:
	var c := Career.create(81)
	var pd: PlayerData = c.user().players[1]
	pd.count("goals", 1000)
	for i in 5:
		pd.record_rating(9.0)
	_finish(c, 3, 0)
	var prizes: Array = c.history[0]["individual_prizes"]
	runner.check(_prize(prizes, "goals").get("value", 0) == 1000 and c.history[0]["user_div"] == 3, "snapshot uses completed division before promotion")
	runner.check(CareerStore.valid(c.to_dict()), "prize snapshot valid")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	restored.next_season()
	runner.check(_prize(restored.history[0]["individual_prizes"], "mvp").get("value", 0) == 90, "prizes survive save and next season")
	var old := restored.to_dict().duplicate(true)
	old["history"][0].erase("individual_prizes")
	runner.check(CareerStore.valid(old), "legacy saves without prizes remain valid")
	var broken := restored.to_dict().duplicate(true)
	broken["history"][0]["individual_prizes"].append({"id": "unknown", "value": 10, "winners": []})
	runner.check(not CareerStore.valid(broken), "invalid prizes rejected")
