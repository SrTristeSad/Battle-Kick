class_name MatchReport
extends RefCounted
## Read-only match evaluation. No attribute awards, no random numbers, and
## no changes to simulation decisions. Legacy intent counters stay intact.

static func percentage(part: int, total: int) -> String:
	return "—" if total <= 0 else "%d%%" % roundi(clampf(float(part) / float(total), 0.0, 1.0) * 100.0)


static func possession(a: int, b: int) -> Array[String]:
	if a + b <= 0:
		return ["—", "—"]
	var home := roundi(100.0 * float(a) / float(a + b))
	return ["%d%%" % home, "%d%%" % (100 - home)]


static func raw_rating(row: Dictionary) -> float:
	# A compact match rating, not a talent/stat estimate. Bounded component
	# contributions prevent spamming passes or fights from dominating goals.
	var goals := float(row.get("goals", 0))
	var assists := float(row.get("assists", 0))
	var own := float(row.get("own_goals", 0))
	var passes := float(row.get("completed_passes", 0))
	var missed := maxf(0.0, float(row.get("passes", 0)) - passes)
	var target := float(row.get("released_on_target", 0))
	var tackles := float(row.get("tackles", 0))
	var saves := float(row.get("saves", 0))
	var guard := float(row.get("guards", 0))
	var blocks := float(row.get("shot_blocks", 0))
	var score := 6.0 + goals * 0.85 + assists * 0.55
	score += minf(0.80, passes * 0.07) - minf(0.55, missed * 0.04)
	score += minf(0.60, target * 0.16) + minf(1.05, tackles * 0.18)
	score += minf(1.70, saves * 0.30) + minf(0.20, guard * 0.05)
	score += minf(0.65, blocks * 0.18)
	score -= own * 0.80 + float(row.get("fouls", 0)) * 0.09
	score -= float(row.get("yellow", 0)) * 0.25 + float(row.get("red", 0)) * 0.90
	return clampf(score, 1.0, 10.0)


static func rating(row: Dictionary) -> float:
	return snappedf(raw_rating(row), 0.1)


static func players(sim: MatchSim) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for obj in sim.players:
		var p := obj as SimPlayer
		var row: Dictionary = sim.pstats[p.index].duplicate(true)
		if int(row.get("play_ticks", 0)) <= 0:
			continue
		row["index"] = p.index
		row["team"] = p.team
		row["name"] = p.data.name
		row["number"] = p.data.number
		row["role"] = C.role_name(p.role)
		row["seconds"] = int(row["play_ticks"]) * C.TICK
		row["rating"] = rating(row)
		row["rating_raw"] = raw_rating(row)
		row["possession_seconds"] = int(row.get("possession_ticks", 0)) * C.TICK
		row["manual_seconds"] = int(row.get("manual_ticks", 0)) * C.TICK
		rows.append(row)
	rows.sort_custom(func(a, b):
		if a["rating"] != b["rating"]:
			return a["rating"] > b["rating"]
		if not is_equal_approx(float(a["rating_raw"]), float(b["rating_raw"])):
			return float(a["rating_raw"]) > float(b["rating_raw"])
		if a["goals"] != b["goals"]:
			return a["goals"] > b["goals"]
		if a["assists"] != b["assists"]:
			return a["assists"] > b["assists"]
		var defence_a := int(a.get("saves", 0)) + int(a.get("shot_blocks", 0)) + int(a.get("tackles", 0))
		var defence_b := int(b.get("saves", 0)) + int(b.get("shot_blocks", 0)) + int(b.get("tackles", 0))
		if defence_a != defence_b:
			return defence_a > defence_b
		return int(a["index"]) < int(b["index"]))
	return rows


static func best(rows: Array[Dictionary]) -> Dictionary:
	# Do not appoint an arbitrary winner if nobody has a positive rating.
	if rows.is_empty() or float(rows[0]["rating"]) <= 6.0:
		return {}
	return rows[0]


static func leaders(rows: Array[Dictionary], field: int) -> Array[Dictionary]:
	# Equal positive totals share the award. No award for zero actions.
	var categories := [["Artilharia", "goals"], ["Criação", "assists"], ["Passes certos", "completed_passes"], ["Desarmes", "tackles"], ["Bloqueios", "shot_blocks"]]
	if field == C.FIELD_COURT:
		categories.append(["Defesas", "saves"])
	var result: Array[Dictionary] = []
	for category in categories:
		var key := str(category[1])
		var maximum := 0
		var winners: Array[Dictionary] = []
		for row in rows:
			var value := int(row.get(key, 0))
			if value <= 0 or value < maximum:
				continue
			if value > maximum:
				maximum = value
				winners.clear()
			winners.append({"name": row["name"], "team": row["team"], "number": row["number"]})
		if maximum > 0:
			result.append({"label": category[0], "value": maximum, "players": winners})
	return result


static func athlete_metrics(row: Dictionary) -> String:
	return "No alvo %d/%d · Precisão de passe %s · Posse %s · Controle humano %s" % [
		int(row.get("released_on_target", 0)), int(row.get("released_shots", 0)),
		percentage(int(row.get("completed_passes", 0)), int(row.get("passes", 0))),
		time_text(float(row.get("possession_seconds", 0.0))), time_text(float(row.get("manual_seconds", 0.0)))]


static func tactics(sim: MatchSim) -> Dictionary:
	if sim.career_style_stats.is_empty():
		return {}
	var result := {"opponent": sim.career_opponent, "user_changes": sim.career_tactic_changes,
		"opponent_changes": sim.career_opponent_changes, "teams": []}
	for team in 2:
		var rows := []
		var total := 0
		for row in sim.career_style_stats[team]:
			total += int(row["ticks"])
		for style in 4:
			var source: Dictionary = sim.career_style_stats[team][style]
			if int(source["ticks"]) <= 0:
				continue
			var row := source.duplicate(true)
			row["style"] = style
			row["seconds"] = int(row["ticks"]) * C.TICK
			row["share"] = percentage(int(row["ticks"]), total)
			rows.append(row)
		result["teams"].append({"team": team, "final_style": sim.club_style(team), "ticks": total, "styles": rows})
	return result


static func tactic_line(row: Dictionary) -> String:
	return "%s · %.1f s (%s) · Gols %d–%d · Chutes %d · Passes iniciados %d / concluídos %d" % [
		ClubTactics.title(int(row["style"])), float(row["seconds"]), str(row["share"]),
		int(row["goals_for"]), int(row["goals_against"]), int(row["released_shots"]),
		int(row["passes"]), int(row["completed_passes"])]


static func snapshot(sim: MatchSim) -> Dictionary:
	var athletes := players(sim)
	return {"players": athletes, "best": best(athletes), "teams": sim.stats.duplicate(true),
		"seconds": sim.time_played, "field": sim.field_type, "leaders": leaders(athletes, sim.field_type), "tactics": tactics(sim)}


static func time_text(seconds: float) -> String:
	var whole := maxi(0, floori(seconds))
	return "%02d:%02d" % [whole / 60, whole % 60]


static func athlete_text(row: Dictionary, combat: bool = false) -> String:
	var line := "Gols %d · Assist. %d · Chutes %d · Passes %d/%d · Desarmes %d" % [
		int(row.get("goals", 0)), int(row.get("assists", 0)), int(row.get("released_shots", 0)),
		int(row.get("completed_passes", 0)), int(row.get("passes", 0)), int(row.get("tackles", 0))]
	line += " · Bloqueios %d · Cruzamentos %d · Aéreas %d" % [int(row.get("shot_blocks", 0)), int(row.get("crosses", 0)), int(row.get("aerial_shots", 0))]
	if int(row.get("saves", 0)) > 0:
		line += " · Defesas %d" % int(row["saves"])
	if combat:
		line += " · Poderes %d · Guardas %d" % [int(row.get("powers", 0)), int(row.get("guards", 0))]
	return line


static func compact_result(result: Dictionary) -> Dictionary:
	# Store only the latest match's highlighted athlete in the career save;
	# the full report remains on the full-time screen. Legacy results and
	# abandoned games do not create a synthetic rating.
	if bool(result.get("aborted", false)):
		return {}
	var report: Variant = result.get("report", {})
	if not report is Dictionary:
		return {}
	var row: Variant = report.get("best", {})
	if not row is Dictionary or row.is_empty():
		return {}
	var value: Variant = row.get("rating", 0.0)
	if not (value is float or value is int) or not is_finite(float(value)) or float(value) < 1.0 or float(value) > 10.0:
		return {}
	return {"name": str(row.get("name", "")).substr(0, 80),
		"team": clampi(int(row.get("team", 0)), 0, 1), "rating": float(value)}
