extends RefCounted
var runner


func _sim(field: int = C.FIELD_COURT) -> MatchSim:
	var pair := TeamFactory.quick_pair(189)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false})
	sim.phase = C.PH_PLAY
	return sim


func test_report_counts_only_released_shots_and_target_once() -> void:
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	p.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = p.index
	sim.shoot(p, Vector2.RIGHT, 0.8)
	runner.check(int(sim.stats[0]["released_shots"]) == 0, "windup does not count as a completed shot")
	sim._release_kick(p, p.pending_v, p.pending_kind)
	runner.check(int(sim.stats[0]["released_shots"]) == 1 and int(sim.pstats[p.index]["released_shots"]) == 1, "real release recorded")
	sim._report_target(1)
	runner.check(int(sim.stats[0]["released_on_target"]) == 0, "wrong team rejected")
	sim._report_target(0)
	sim._report_target(0)
	runner.check(int(sim.stats[0]["released_on_target"]) == 1, "target credit once")
	sim._release_kick(p, Vector3(12, 1, 0), "shot")
	sim.touch_id += 1
	sim._report_target(0)
	runner.check(int(sim.stats[0]["released_on_target"]) == 1, "later deflection cannot credit stale shot")


func test_report_passes_count_release_and_verified_reception() -> void:
	var sim := _sim()
	var a := sim.players[1] as SimPlayer
	var b := sim.players[2] as SimPlayer
	a.pos = Vector2.ZERO
	b.pos = Vector2(4, 0)
	a.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = a.index
	sim.ball.pos = C.v3(a.pos, C.BALL_R)
	sim.pass_to(a, b)
	runner.check(int(sim.stats[0]["passes"]) == 0, "unreleased pass does not count")
	sim._release_kick(a, a.pending_v, a.pending_kind)
	sim._gain(b)
	sim._gain(b)
	runner.check(int(sim.stats[0]["passes"]) == 1 and int(sim.stats[0]["completed_passes"]) == 1, "clean pass only credited once")
	a.set_state(C.ST_RUN, 0.0)
	sim.ball.owner = a.index
	sim.pass_to(a, b)
	sim._release_kick(a, a.pending_v, a.pending_kind)
	sim.touch_id += 1
	sim._gain(b)
	runner.check(int(sim.stats[0]["passes"]) == 2 and int(sim.stats[0]["completed_passes"]) == 1, "interrupted pass remains incomplete")
	runner.check(MatchReport.percentage(1, 2) == "50%" and MatchReport.percentage(0, 0) == "—", "accurate display")


func test_report_excludes_inactive_players_and_stoppage_time() -> void:
	var sim := _sim(C.FIELD_STREET)
	sim.phase = C.PH_KICKOFF
	sim.phase_t = 1.0
	sim.tick()
	runner.check(MatchReport.players(sim).is_empty(), "kickoff wait is not play time")
	sim.phase = C.PH_PLAY
	sim.tick()
	var rows := MatchReport.players(sim)
	runner.check(rows.size() == 6, "only six street players participated")
	for row in rows:
		runner.check(int(row["play_ticks"]) == 1 and float(row["seconds"]) > 0.0, "one active tick")
	runner.check(MatchReport.possession(1, 7) == ["13%", "87%"] and MatchReport.possession(0, 0) == ["—", "—"], "possession totals exactly 100 or unavailable")


func test_match_rating_is_bounded_and_prefers_sporting_contribution() -> void:
	var neutral := {"goals": 0, "passes": 0}
	runner.check(MatchReport.rating(neutral) == 6.0, "neutral baseline")
	runner.check(MatchReport.rating({"goals": 2, "assists": 1}) > MatchReport.rating({"passes": 100, "completed_passes": 100}), "goals and assists outweigh pass spam")
	runner.check(MatchReport.rating({"goals": 999}) == 10.0 and MatchReport.rating({"red": 999}) == 1.0, "bounded rating")
	var sim := _sim()
	var p := sim.players[1] as SimPlayer
	sim.pstats[p.index]["play_ticks"] = 100
	sim.pstats[p.index]["goals"] = 2
	sim.pstats[2]["play_ticks"] = 100
	var best := MatchReport.best(MatchReport.players(sim))
	runner.check(int(best["index"]) == p.index, "played scorer becomes highlight")
	var copy := MatchReport.snapshot(sim)
	copy["teams"][0]["passes"] = 999
	runner.check(int(sim.stats[0]["passes"]) == 0, "snapshot independent from simulation")


func test_career_highlight_survives_save_without_changing_upgrade() -> void:
	var c := Career.create(193)
	var fx := c.next_user_fixture()
	var score := [3, 0] if int(fx[0]) == c.user_team else [0, 3]
	var summary := c.record_user_match({"score": score, "report": {"best": {"name": "Destaque", "team": 0, "rating": 8.2}}}, c.fixture_token())
	runner.check(summary["highlight"]["name"] == "Destaque", "match highlight recorded")
	var restored := Career.from_dict(JSON.parse_string(JSON.stringify(c.to_dict())))
	runner.check(restored.last_summary["highlight"]["rating"] == 8.2 and restored.last_summary["level"] == summary["level"], "highlight persisted, upgrade unchanged")
	runner.check(MatchReport.compact_result({"aborted": true, "report": {"best": {"name": "X", "rating": 10.0}}}).is_empty(), "no forfeit highlight")


func test_report_leaders_share_ties_and_credit_confirmed_blocks() -> void:
	var sim := _sim()
	for index in [1, 2, 3]:
		sim.pstats[index]["play_ticks"] = 120
	sim.pstats[1]["shot_blocks"] = 2
	sim.pstats[2]["shot_blocks"] = 2
	sim.pstats[1]["completed_passes"] = 3
	sim.pstats[2]["completed_passes"] = 3
	sim.pstats[3]["completed_passes"] = 1
	sim.pstats[1]["manual_ticks"] = 60
	sim.pstats[1]["possession_ticks"] = 30
	var rows := MatchReport.players(sim)
	var leaders := MatchReport.leaders(rows, C.FIELD_COURT)
	runner.check(leaders.size() == 2, "only positive action categories awarded")
	for award in leaders:
		runner.check(award["players"].size() == 2, "equal totals share award")
	runner.check(MatchReport.rating({"shot_blocks": 2}) > 6.0 and MatchReport.rating({"shot_blocks": 999}) <= 6.7, "confirmed blocks contribute bounded rating")
	runner.check(MatchReport.athlete_metrics(rows[0]).contains("Controle humano 00:01"), "actual manual control time displayed")
	runner.check(MatchReport.athlete_text(rows[0]).contains("Bloqueios 2"), "individual block count")
	var p := sim.players[1] as SimPlayer
	sim._report_count(p, "crosses")
	sim._report_count(p, "aerial_shots")
	runner.check(sim.pstats[p.index]["crosses"] == 1 and sim.stats[p.team]["crosses"] == 1 and sim.pstats[p.index]["aerial_shots"] == 1, "new confirmed counters aggregate correctly")


func test_career_tactical_report_counts_effective_play_ticks_and_actions() -> void:
	var pair := TeamFactory.quick_pair(446)
	(pair[1] as TeamData).id = 22
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}], "career_opponent": 1, "career_user_style": ClubTactics.BALANCED})
	sim.phase = C.PH_KICKOFF
	sim.phase_t = 1.0
	sim.tick()
	runner.check(MatchReport.tactics(sim)["teams"][0]["ticks"] == 0, "kickoff does not count")
	sim.phase = C.PH_PLAY
	for i in 30:
		sim.tick({0: InputFrame.new()})
	runner.check(sim.change_career_tactic(ClubTactics.HIGH_PRESS), "actual switch accepted")
	for i in 30:
		sim.tick({0: InputFrame.new()})
	var report := MatchReport.tactics(sim)
	var user: Dictionary = report["teams"][0]
	runner.check(user["ticks"] == 60 and user["styles"].size() == 2, "sixty physical ticks split over two profiles")
	runner.check(user["styles"][0]["ticks"] == 30 and user["styles"][1]["ticks"] == 30 and user["styles"][0]["share"] == "50%", "time allocation correct")
	runner.check(report["teams"][1]["ticks"] == 60 and report["teams"][1]["styles"].size() == 1, "opponent retains identity")
	for team in 2:
		for key in ["released_shots", "passes", "completed_passes", "poss"]:
			var total := 0
			for row in report["teams"][team]["styles"]:
				total += int(row[key])
			runner.check(total == int(sim.stats[team][key]), "profile counters reconcile: " + key)
	var copy := MatchReport.snapshot(sim)
	copy["tactics"]["teams"][0]["styles"][0]["ticks"] = 999
	runner.check(MatchReport.tactics(sim)["teams"][0]["styles"][0]["ticks"] == 30, "report is a detached snapshot")


func test_tactical_report_credits_cross_profile_actions_at_occurrence() -> void:
	var pair := TeamFactory.quick_pair(447)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 1}], "career_opponent": 0})
	sim.phase = C.PH_PLAY
	sim._capture_career_tactic_tick()
	sim.stats[1]["passes"] += 1
	sim._record_career_tactic_tick()
	sim.change_career_tactic(ClubTactics.POSSESSION)
	sim._capture_career_tactic_tick()
	sim.stats[1]["completed_passes"] += 1
	sim.score[1] += 1
	sim._record_career_tactic_tick()
	var report := MatchReport.tactics(sim)
	var rows: Array = report["teams"][1]["styles"]
	runner.check(rows[0]["passes"] == 1 and rows[0]["completed_passes"] == 0 and rows[1]["passes"] == 0 and rows[1]["completed_passes"] == 1, "pass and reception attributed to their actual profiles")
	runner.check(rows[1]["goals_for"] == 1 and report["teams"][0]["styles"][0]["goals_against"] == 1, "goal credited from both perspectives")
	runner.check(MatchReport.tactic_line(rows[1]).contains("concluídos 1"), "report labels actions without misleading accuracy")
	sim.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}]})
	runner.check(MatchReport.tactics(sim).is_empty() and sim.career_style_stats.is_empty(), "analytics isolated and reset")
