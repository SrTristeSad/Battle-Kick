extends RefCounted
var runner


func _play(c: Career, gf: int, ga: int) -> void:
	var fx := c.next_user_fixture()
	var home := int(fx[0]) == c.user_team
	c.record_user_match({"score": [gf, ga] if home else [ga, gf]}, c.fixture_token())
	c.confirm_upgrades([])


func _finish(c: Career) -> void:
	for i in 25:
		if c.phase == "offseason":
			break
		if c.next_user_fixture().is_empty():
			c.skip_without_user()
		else:
			_play(c, 3, 0)


func _total(data: Dictionary) -> int:
	var count := 0
	for row in data.values():
		count += int(row["played"])
	return count


func test_retro_record_only_counts_completed_fixtures() -> void:
	var c := Career.create(822)
	var fx := c.next_user_fixture()
	var home := int(fx[0]) == c.user_team
	var opponent := int(fx[1] if home else fx[0])
	runner.check(CareerRivalries.records(c).is_empty(), "future opponents not counted")
	_play(c, 2, 1)
	var row := CareerRivalries.for_opponent(c, opponent)
	runner.check(int(row["played"]) == 1 and int(row["wins"]) == 1 and int(row["gf"]) == 2 and int(row["ga"]) == 1, "score from user's perspective")
	runner.check(bool(row["recent"][0]["home"]) == home and int(row["recent"][0]["season"]) == 1, "venue and season retained")
	row["played"] = 999
	runner.check(_total(CareerRivalries.records(c)) == 1, "read-only aggregate")


func test_rivalry_strength_uses_repeated_close_matches() -> void:
	var row := CareerRivalries.empty_record()
	runner.check(CareerRivalries.description(row) == "Primeiro confronto registrado", "no invented rival")
	for i in 3:
		CareerRivalries._add(row, i + 1, "Rodada 01", true, 2 if i != 1 else 1, 1 if i != 1 else 2, false)
	runner.check(CareerRivalries.description(row) == "Rivalidade em formação", "repeated competitive games")
	for i in 4:
		CareerRivalries._add(row, 4 + i, "Final", false, 3, 2, true)
	runner.check(CareerRivalries.description(row) == "Rivalidade consolidada", "repeated decisive encounters")
	runner.check(row["recent"].size() == 5 and int(row["recent"][0]["season"]) == 3, "last five bounded")
	var one := CareerRivalries.empty_record()
	CareerRivalries._add(one, 1, "Final", true, 20, 0, true)
	runner.check(CareerRivalries.intensity(one) == 0, "one match alone is not rivalry")


func test_retro_season_transition_preserves_records_without_double_count() -> void:
	var c := Career.create(823)
	_finish(c)
	var finished := CareerRivalries.records(c)
	var total := _total(finished)
	runner.check(c.phase == "offseason" and total == 18 and c.rivalry_archive.is_empty(), "finished calendar remains authoritative")
	var rng_state := c.rng.state
	runner.check(CareerRivalries.records(c) == finished and c.rng.state == rng_state, "viewing record does not alter RNG")
	c.next_season()
	runner.check(c.season == 2 and c.rivalry_archive == finished and CareerRivalries.records(c) == finished, "archive before calendar reset")
	c.next_season()
	runner.check(c.season == 2 and _total(CareerRivalries.records(c)) == total, "cannot archive twice")
	_play(c, 1, 1)
	runner.check(_total(CareerRivalries.records(c)) == total + 1, "new season adds only new result")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(CareerRivalries.records(restored) == CareerRivalries.records(c) and restored.rivalry_since == 1, "archive and current games round trip")
	for row in restored.rivalry_archive.values():
		runner.check(row["played"] is int and row["gf"] is int and row["recent"][0]["season"] is int and row["recent"][0]["gf"] is int, "archive JSON counters normalized")
	runner.check(not CareerStore.encode(c.to_dict()).is_empty(), "version four archive passes save validation")


func test_retro_legacy_coverage_does_not_invent_old_results() -> void:
	var c := Career.create(824)
	_finish(c)
	c.next_season()
	_play(c, 2, 0)
	var old := c.to_dict().duplicate(true)
	old["version"] = 3
	old.erase("rivalry_archive")
	old.erase("rivalry_since")
	var loaded := Career.from_dict(JSON.parse_string(JSON.stringify(old)))
	runner.check(loaded.rivalry_since == 2 and loaded.rivalry_archive.is_empty(), "coverage begins with surviving season")
	runner.check(_total(CareerRivalries.records(loaded)) == 1, "only known score recovered")


func test_retro_validation_rejects_impossible_archives() -> void:
	var c := Career.create(825)
	_finish(c)
	c.next_season()
	var data := c.to_dict().duplicate(true)
	runner.check(CareerStore.valid(data), "valid aggregate")
	var archive: Dictionary = data["rivalry_archive"]
	var key: String = archive.keys()[0]
	archive[key]["wins"] = 1000000
	runner.check(not CareerStore.valid(data), "impossible totals rejected")
	data = c.to_dict().duplicate(true)
	data["rivalry_archive"][str(c.user_team)] = CareerRivalries.empty_record()
	runner.check(not CareerStore.valid(data), "self rivalry rejected")
	data = c.to_dict().duplicate(true)
	data["rivalry_archive"][key]["recent"][0]["season"] = c.season
	runner.check(not CareerStore.valid(data), "current season cannot be in archive")


func test_club_crests_use_existing_identity_without_mutating_team() -> void:
	var pair := TeamFactory.quick_pair(826)
	var t := pair[0] as TeamData
	var saved := t.to_dict()
	var a := ClubCrest.for_team(t)
	var b := ClubCrest.for_team(t)
	runner.check(a.primary == t.color1 and a.secondary == t.color2 and a.initials == t.short.to_upper().substr(0, 3), "club colors and initials")
	runner.check(a.pattern == b.pattern and t.to_dict() == saved, "deterministic emblem without mutating club")
	a.free()
	b.free()
