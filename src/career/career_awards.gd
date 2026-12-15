class_name CareerAwards
extends RefCounted
## Objective medals are records of actual season results, not spendable
## currency. Trophies unlock once per career, independently of attributes.

const SEASON_PRIZES := {
	"goals": "Artilheiro da divisão",
	"assists": "Mestre das assistências",
	"tackles": "Líder de desarmes",
	"saves": "Luvas de ouro (mais defesas)",
	"mvp": "Melhor atleta do seu clube",
}
const MVP_MIN_MATCHES := 5

const POINTS_TARGET := 18
const CLEAN_TARGET := 4
const TROPHIES := {
	"first_win": ["Primeira vitória", "Vença uma partida da carreira."],
	"clean_sheet": ["Muralha", "Termine uma partida sem sofrer gols."],
	"three_wins": ["Embalados", "Vença três partidas consecutivas na mesma temporada."],
	"qualification": ["Entre os melhores", "Classifique-se para a fase final."],
	"unbeaten": ["Invictos", "Complete as quinze rodadas da liga sem perder."],
	"division_title": ["Campeões da divisão", "Vença uma fase final de uma divisão."],
	"promotion": ["Subindo de nível", "Conquiste o acesso a uma divisão superior."],
	"cup": ["No topo", "Vença a Copa Pitchbox."],
}
const GOAL_TITLES := {
	"points": "Pontuação da liga",
	"clean": "Defesa sólida",
	"qualified": "Fase final",
	"promotion": "Acesso à divisão superior",
	"cup": "Título da Copa Pitchbox",
}


static func goal_title(id: String) -> String:
	return str(GOAL_TITLES.get(id, id))


static func trophy_title(id: String) -> String:
	var entry: Array = TROPHIES.get(id, [id, ""])
	return str(entry[0])


static func _goal(id: String, detail: String, value: int, target: int, settled: bool) -> Dictionary:
	return {"id": id, "title": goal_title(id), "detail": detail, "value": value, "target": target,
		"achieved": value >= target, "settled": settled}


static func goals(c: Career) -> Array[Dictionary]:
	var d := c.season_user_div()
	var result: Array[Dictionary] = []
	if d < 0 or c.table.size() <= d:
		return result
	var row: Dictionary = c.table[d].get(c.user_team, {})
	var clean := 0
	for game in c.user_calendar():
		var score: Array = game["score"]
		if game["knockout"] or score.size() != 2:
			continue
		var home := int(game["home"]) == c.user_team
		if int(score[1] if home else score[0]) == 0:
			clean += 1
	var league_done := c.matchday >= Career.ROUNDS
	var season_done := c.phase == "offseason"
	var qualified: bool = league_done and c.playoffs[d]["seeds"].has(c.user_team)
	result.append(_goal("points", "Some 18 pontos na fase de liga.", int(row.get("pts", 0)), POINTS_TARGET, league_done))
	result.append(_goal("clean", "Termine quatro rodadas sem sofrer gols.", clean, CLEAN_TARGET, league_done))
	result.append(_goal("qualified", "Termine a liga entre os oito classificados.", int(qualified), 1, league_done))
	if d > 0:
		result.append(_goal("promotion", "Alcance a final e conquiste o acesso.", int(season_done and c.user_div() < d), 1, season_done))
	else:
		result.append(_goal("cup", "Vença a final da primeira divisão.", int(season_done and c.playoff_winner(d) == c.user_team), 1, season_done))
	return result


static func completed_goals(c: Career) -> Array[String]:
	var result: Array[String] = []
	for goal in goals(c):
		if bool(goal["achieved"]):
			result.append(str(goal["id"]))
	return result


static func new_goals(c: Career, previous: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for id in completed_goals(c):
		if not previous.has(id):
			result.append(id)
	return result


static func _unlock(c: Career, id: String, earned_season: int, new_ids: Array[String]) -> void:
	if not TROPHIES.has(id) or earned_season < 1 or earned_season > c.season:
		return
	if not c.achievements.has(id):
		c.achievements[id] = earned_season
		new_ids.append(id)
	else:
		c.achievements[id] = mini(int(c.achievements[id]), earned_season)


static func refresh(c: Career) -> Array[String]:
	var new_ids: Array[String] = []
	var streak := 0
	for game in c.user_calendar():
		var score: Array = game["score"]
		if score.size() != 2:
			continue
		var home := int(game["home"]) == c.user_team
		var gf := int(score[0] if home else score[1])
		var ga := int(score[1] if home else score[0])
		if ga == 0:
			_unlock(c, "clean_sheet", c.season, new_ids)
		if gf > ga:
			_unlock(c, "first_win", c.season, new_ids)
			streak += 1
			if streak >= 3:
				_unlock(c, "three_wins", c.season, new_ids)
		else:
			streak = 0
	var d := c.season_user_div()
	if d < 0 or c.table.size() <= d:
		return new_ids
	if c.matchday >= Career.ROUNDS:
		if c.playoffs[d]["seeds"].has(c.user_team):
			_unlock(c, "qualification", c.season, new_ids)
		var row: Dictionary = c.table[d].get(c.user_team, {})
		if int(row.get("p", 0)) == Career.ROUNDS and int(row.get("l", 0)) == 0:
			_unlock(c, "unbeaten", c.season, new_ids)
	if c.phase == "offseason":
		if c.playoff_winner(d) == c.user_team:
			_unlock(c, "division_title", c.season, new_ids)
			if d == 0:
				_unlock(c, "cup", c.season, new_ids)
		if c.user_div() < d:
			_unlock(c, "promotion", c.season, new_ids)
	return new_ids


static func archive_season(c: Career, entry: Dictionary) -> void:
	# Snapshot before the next season clears fixtures and player statistics.
	entry["objectives"] = goals(c)
	entry["medals"] = completed_goals(c).size()


static func restore(c: Career, raw: Variant) -> void:
	c.achievements.clear()
	if raw is Dictionary:
		for key in raw:
			var value: Variant = raw[key]
			if TROPHIES.has(str(key)) and (value is int or value is float):
				var year := int(value)
				if year >= 1 and year <= c.season:
					c.achievements[str(key)] = year
	# Legacy saves: recover only trophies proven by existing historical
	# records. Do not infer a streak or clean sheet from a league position.
	var ignored: Array[String] = []
	for item in c.history:
		if not item is Dictionary:
			continue
		var year := int(item.get("season", 0))
		var pos := int(item.get("user_pos", 0))
		if pos >= 1 and pos <= 8:
			_unlock(c, "qualification", year, ignored)
		var playoff := Career.localized_playoff(str(item.get("user_playoff", "")))
		if playoff == "campeão da fase final" or playoff == "campeão da " + Career.CUP_NAME:
			_unlock(c, "division_title", year, ignored)
		if int(item.get("champion", -1)) == c.user_team:
			_unlock(c, "division_title", year, ignored)
			_unlock(c, "cup", year, ignored)
		if item.has("next_div") and int(item["next_div"]) < int(item.get("user_div", -1)):
			_unlock(c, "promotion", year, ignored)
		if c.phase == "offseason" and year == c.season and not item.has("objectives"):
			archive_season(c, item)
	refresh(c)


static func medal_total(c: Career) -> int:
	var count := 0
	var archived_current := false
	for item in c.history:
		if not item is Dictionary or not item.has("objectives"):
			continue
		var objectives: Variant = item["objectives"]
		if not objectives is Array:
			continue
		for goal in objectives:
			if goal is Dictionary and bool(goal.get("achieved", false)):
				count += 1
		if int(item.get("season", -1)) == c.season:
			archived_current = true
	if not archived_current:
		count += completed_goals(c).size()
	return count


static func _prize_winner(team: TeamData, slot: int, team_id: int) -> Dictionary:
	var pd: PlayerData = team.players[slot]
	return {"team_id": team_id, "slot": slot, "number": pd.number,
		"name": pd.name.substr(0, 80), "club": team.name.substr(0, 80)}


static func season_prizes(c: Career, division: int) -> Array[Dictionary]:
	# All league + playoff counters, using the completed season's membership.
	# Simulated games have no ratings; only the user club is eligible for MVP.
	var prizes: Array[Dictionary] = []
	if division < 0 or division >= c.table.size():
		return prizes
	var ids: Array = c.table[division].keys()
	ids.sort()
	for key in ["goals", "assists", "tackles", "saves"]:
		var best := 0
		var winners: Array[Dictionary] = []
		for id in ids:
			var team: TeamData = c.team(int(id))
			for i in 6:
				if key == "saves" and team.role_of(i) != "GK":
					continue
				var pd: PlayerData = team.players[i]
				var value := int(pd.season.get(key, 0))
				if value <= 0 or value < best:
					continue
				if value > best:
					best = value
					winners.clear()
				winners.append(_prize_winner(team, i, int(id)))
		if not winners.is_empty():
			prizes.append({"id": key, "value": best, "winners": winners})
	var best_sum := 0
	var best_games := 1
	var mvp: Array[Dictionary] = []
	var club := c.user()
	for i in 6:
		var pd: PlayerData = club.players[i]
		var games := int(pd.season.get("rated_matches", 0))
		var total := int(pd.season.get("rating_tenths", 0))
		if games < MVP_MIN_MATCHES or total <= 0 or total * best_games < best_sum * games:
			continue
		if total * best_games > best_sum * games:
			best_sum = total
			best_games = games
			mvp.clear()
		mvp.append(_prize_winner(club, i, c.user_team))
	if not mvp.is_empty():
		prizes.append({"id": "mvp", "value": roundi(float(best_sum) / float(best_games)), "winners": mvp})
	return prizes


static func prize_text(prize: Dictionary) -> String:
	var id := str(prize.get("id", ""))
	var value := int(prize.get("value", 0))
	var names: Array[String] = []
	for winner in prize.get("winners", []):
		names.append("%s (%s)" % [str(winner["name"]), str(winner["club"])])
	var score := ("%.1f" % (float(value) / 10.0)) if id == "mvp" else str(value)
	return "%s · %s — %s" % [str(SEASON_PRIZES.get(id, id)), score, ", ".join(names)]


static func club_prize_count(prizes: Array, club_id: int) -> int:
	var total := 0
	for prize in prizes:
		for winner in prize["winners"]:
			if int(winner["team_id"]) == club_id:
				total += 1
				break
	return total
