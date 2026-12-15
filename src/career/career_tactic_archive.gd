class_name CareerTacticArchive
extends RefCounted
## Compact, optional season analytics. No simulation or progression decisions.

const METRICS := ["ticks", "goals_for", "goals_against", "released_shots", "passes", "completed_passes", "poss"]
const MAX_MATCHES := 18
const MAX_VALUE := 1000000000


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= float(low) and float(value) <= float(high) and floorf(float(value)) == float(value)


static func empty_season() -> Dictionary:
	var styles := []
	for i in 4:
		var row := {"matches": 0}
		for key in METRICS:
			row[key] = 0
		styles.append(row)
	return {"matches": 0, "changes": 0, "styles": styles}


static func valid(value: Variant) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if not _integer(value.get("matches"), 0, MAX_MATCHES) or not _integer(value.get("changes"), 0, MAX_VALUE):
		return false
	var rows: Variant = value.get("styles")
	if not rows is Array or rows.size() != 4:
		return false
	var matches := int(value["matches"])
	var uses := 0
	for row in rows:
		if not row is Dictionary or not _integer(row.get("matches"), 0, matches):
			return false
		var used := int(row["matches"])
		uses += used
		for key in METRICS:
			if not _integer(row.get(key), 0, MAX_VALUE):
				return false
			if used == 0 and int(row[key]) != 0:
				return false
		if int(row["ticks"]) < used or int(row["poss"]) > int(row["ticks"]):
			return false
		if used > 0 and int(row["ticks"]) == 0:
			return false
	return uses >= matches and (matches > 0 or int(value["changes"]) == 0)


static func normalized(value: Variant) -> Dictionary:
	if not valid(value) or value.is_empty():
		return empty_season()
	var result := empty_season()
	result["matches"] = int(value["matches"])
	result["changes"] = int(value["changes"])
	for i in 4:
		var target: Dictionary = result["styles"][i]
		var source: Dictionary = value["styles"][i]
		target["matches"] = int(source["matches"])
		for key in METRICS:
			target[key] = int(source[key])
	return result


static func _match_rows(report: Dictionary, side: int, score: Array) -> Dictionary:
	# Validate both teams against the same physical play time and official
	# score. Missing or inconsistent analytics never invalidate the fixture.
	if side not in [0, 1] or score.size() != 2 or not _integer(report.get("opponent"), 1 - side, 1 - side):
		return {}
	if not _integer(report.get("user_changes"), 0, MAX_VALUE) or not _integer(report.get("opponent_changes"), 0, MAX_VALUE):
		return {}
	var teams: Variant = report.get("teams")
	if not teams is Array or teams.size() != 2:
		return {}
	var clean := []
	var common_ticks := -1
	for team in 2:
		var entry: Variant = teams[team]
		if not entry is Dictionary or not _integer(entry.get("team"), team, team) or not _integer(entry.get("ticks"), 1, MAX_VALUE) or not ClubTactics.valid_style(entry.get("final_style")):
			return {}
		var rows: Variant = entry.get("styles")
		if not rows is Array or rows.is_empty() or rows.size() > 4:
			return {}
		var totals := {"ticks": 0, "goals_for": 0, "goals_against": 0}
		var seen := {}
		var normalized_rows := []
		for row in rows:
			if not row is Dictionary or not ClubTactics.valid_style(row.get("style")):
				return {}
			var style := int(row["style"])
			if seen.has(style):
				return {}
			seen[style] = true
			var checked := {"style": style}
			for key in METRICS:
				if not _integer(row.get(key), 0, MAX_VALUE):
					return {}
				checked[key] = int(row[key])
			if int(checked["ticks"]) <= 0 or int(checked["poss"]) > int(checked["ticks"]):
				return {}
			for key in totals:
				totals[key] += int(checked[key])
			normalized_rows.append(checked)
		if int(totals["ticks"]) != int(entry["ticks"]) or int(totals["goals_for"]) != int(score[team]) or int(totals["goals_against"]) != int(score[1 - team]):
			return {}
		if common_ticks >= 0 and int(totals["ticks"]) != common_ticks:
			return {}
		common_ticks = int(totals["ticks"])
		clean.append(normalized_rows)
	return {"changes": int(report["user_changes"]), "styles": clean[side]}


static func append_match(season_data: Dictionary, result: Dictionary, side: int, score: Array) -> bool:
	if bool(result.get("aborted", false)) or not valid(season_data):
		return false
	var report: Variant = result.get("report")
	if not report is Dictionary:
		return false
	var tactics: Variant = report.get("tactics")
	if not tactics is Dictionary:
		return false
	var match_data := _match_rows(tactics, side, score)
	if match_data.is_empty():
		return false
	var next := normalized(season_data)
	next["matches"] += 1
	next["changes"] += int(match_data["changes"])
	for row in match_data["styles"]:
		var target: Dictionary = next["styles"][int(row["style"])]
		target["matches"] += 1
		for key in METRICS:
			target[key] += int(row[key])
	if not valid(next):
		return false
	season_data.clear()
	season_data.merge(next)
	return true


static func lines(data: Dictionary) -> PackedStringArray:
	var result := PackedStringArray()
	if not valid(data) or data.is_empty() or int(data["matches"]) == 0:
		result.append("Nenhuma partida com análise tática registrada.")
		return result
	var total := 0
	for row in data["styles"]:
		total += int(row["ticks"])
	result.append("%d partidas analisadas · %d trocas de estratégia" % [int(data["matches"]), int(data["changes"])])
	for style in 4:
		var row: Dictionary = data["styles"][style]
		if int(row["matches"]) == 0:
			continue
		result.append("%s · %d jogos · %s (%s) · Gols %d–%d · Chutes %d · Passes iniciados %d / concluídos %d" % [
			ClubTactics.title(style), int(row["matches"]), MatchReport.time_text(float(row["ticks"]) * C.TICK),
			MatchReport.percentage(int(row["ticks"]), total), int(row["goals_for"]), int(row["goals_against"]),
			int(row["released_shots"]), int(row["passes"]), int(row["completed_passes"])])
	return result
