class_name Career
extends RefCounted
## Multi-season career: 64 clubs in 4 divisions of 16, 15-matchday league, top-8 playoffs,
## promotion/relegation, Division 1 playoff = the Pitchbox Cup, RPG-style squad upgrades.

const DIVS := 4
const PER_DIV := 16
const ROUNDS := 15
const DIV_MEANS := [13.5, 10.5, 8.0, 5.5]     # Division 1 .. Division 4
const STAGE_NAMES := ["Quartas de final", "Semifinal", "Final"]
const CUP_NAME := "Copa Pitchbox"

var seed: int = 1
var rng := RandomNumberGenerator.new()
var teams: Array = []           # Array[TeamData], index == id
var divisions: Array = []       # [div][16 team ids], div 0 = Division 1
var user_team: int = 0
var season: int = 1
var phase: String = "league"    # league | playoffs | offseason
var matchday: int = 0
var fixtures: Array = []        # [div][matchday] -> [[home, away], ...]
var results: Array = []         # [div][matchday] -> [[home, away, gh, ga], ...]
var table: Array = []           # [div] -> {team_id: {p,w,d,l,gf,ga,pts}}
var playoffs: Array = []        # [div] -> {seeds: [8], stages: [[[a, b, ga, gb]...], ...]}
var stage: int = 0              # playoff stage 0..2
var history: Array = []
var tactical_season := CareerTacticArchive.empty_season()
var opts := {"length": 180.0, "difficulty": 1, "devices": ["kb1"], "auto_upgrade": false, "roleplay": false, "tactic": ClubTactics.BALANCED, "individual_orders": IndividualTactics.defaults()}
var last_summary := {}          # set after each user match (for the upgrade screen)
var pending_summary := false     # persisted until the earned upgrade is confirmed
var recovery_source := ""        # runtime only, never serialized
var achievements := {}           # permanent trophy id -> first proven season
var rivalry_archive := {}        # completed seasons only, opponent id -> aggregate
var rivalry_since := 1           # first season with known match-by-match records
var news: Array = []            # end-of-season lines
var _training_serial := 0       # ephemeral, never saved
var _training_pending: Dictionary = {}


# ------------------------------------------------------------------ creation

static func create(p_seed: int, options: Dictionary = {}, league: Dictionary = {}) -> Career:
	var c := Career.new()
	c.seed = p_seed
	c.rng.seed = p_seed
	for k in options:
		c.opts[k] = options[k]
	c.opts["tactic"] = c.user_tactic()
	c.opts["individual_orders"] = c.user_orders()
	if league.has("teams"):
		# a custom league from CSV: use it as is, the user picks up a random Division 4 club
		c.teams = league["teams"]
		c.divisions = league["divisions"]
		c.user_team = c.divisions[DIVS - 1][c.rng.randi() % PER_DIV]
		c.start_season()
		return c
	var names := TeamFactory.club_names(c.rng, DIVS * PER_DIV)
	var id := 0
	for d in DIVS:
		var ids: Array = []
		for i in PER_DIV:
			var mean: float = DIV_MEANS[d] + c.rng.randf_range(-1.2, 1.2)
			var t := TeamFactory.make_team(c.rng, id, names[id], mean)
			c.teams.append(t)
			ids.append(id)
			id += 1
		c.divisions.append(ids)
	# the user starts with a random, below-average club in Division 4
	var pick: int = c.divisions[DIVS - 1][c.rng.randi() % PER_DIV]
	var weak := TeamFactory.make_team(c.rng, pick, c.teams[pick].name, 4.5)
	c.teams[pick] = weak
	c.user_team = pick
	c.start_season()
	return c


func start_season() -> void:
	tactical_season = CareerTacticArchive.empty_season()
	phase = "league"
	matchday = 0
	stage = 0
	fixtures.clear()
	results.clear()
	table.clear()
	playoffs.clear()
	for d in DIVS:
		fixtures.append(_round_robin(divisions[d]))
		var rr: Array = []
		for r in ROUNDS:
			rr.append([])
		results.append(rr)
		var tb := {}
		for tid in divisions[d]:
			tb[tid] = {"p": 0, "w": 0, "d": 0, "l": 0, "gf": 0, "ga": 0, "pts": 0}
		table.append(tb)
		playoffs.append({"seeds": [], "stages": []})
	for t in teams:
		for p in (t as TeamData).players:
			(p as PlayerData).reset_season()


func _round_robin(ids: Array) -> Array:
	## Circle method: 16 teams -> 15 rounds of 8 matches, alternating home/away.
	var arr := ids.duplicate()
	# shuffle so the schedule differs every season
	for i in range(arr.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var tmp = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
	var n := arr.size()
	# The circle method defines opponents. A cyclic orientation on the
	# shuffled order gives each club seven or eight home games; the old
	# alternating pair index could give some clubs a very uneven split.
	var order := {}
	for i in n:
		order[arr[i]] = i
	var rounds: Array = []
	for r in n - 1:
		var games: Array = []
		for i in n / 2:
			var a = arr[i]
			var b = arr[n - 1 - i]
			var rank_a := int(order[a])
			var rank_b := int(order[b])
			var gap := posmod(rank_b - rank_a, n)
			if gap * 2 < n or (gap * 2 == n and rank_a < rank_b):
				games.append([a, b])
			else:
				games.append([b, a])
		rounds.append(games)
		# rotate all but the first
		var last = arr.pop_back()
		arr.insert(1, last)
	return rounds


# ------------------------------------------------------------------ queries

func team(id: int) -> TeamData:
	return teams[id]


func user() -> TeamData:
	return teams[user_team]


func user_tactic() -> int:
	return ClubTactics.normalized_style(opts.get("tactic", ClubTactics.BALANCED))


func set_user_tactic(style: Variant) -> bool:
	if pending_summary or not ClubTactics.valid_style(style):
		return false
	opts["tactic"] = int(style)
	return true


func user_orders() -> Array:
	return IndividualTactics.normalized(opts.get("individual_orders", []))


func set_user_plan(style: Variant, formation: Variant, orders: Variant) -> bool:
	if pending_summary or not ClubTactics.valid_style(style) or not formation is String or not TeamData.FORMATIONS.has(formation) or not IndividualTactics.valid(orders):
		return false
	# Validate the whole draft before mutating any of the saved choices.
	opts["tactic"] = int(style)
	opts["individual_orders"] = IndividualTactics.normalized(orders)
	user().formation = str(formation)
	return true


func division_of(id: int) -> int:
	for d in DIVS:
		if divisions[d].has(id):
			return d
	return -1


func user_div() -> int:
	return division_of(user_team)


func season_division(id: int) -> int:
	# After promotion/relegation, divisions is next year's membership.
	# The table is authoritative for the season that actually took place.
	for d in table.size():
		if table[d].has(id):
			return d
	return division_of(id)


func season_user_div() -> int:
	return season_division(user_team)


static func div_name(d: int) -> String:
	return "Divisão %d" % (d + 1)


func standings(d: int) -> Array:
	## Team ids sorted by points, goal difference, goals for, name.
	var tb: Dictionary = table[d]
	var ids: Array = tb.keys()
	ids.sort_custom(func(a, b):
		var zero := {"pts": 0, "gf": 0, "ga": 0}
		var ra: Dictionary = tb.get(a, zero)
		var rb: Dictionary = tb.get(b, zero)
		if ra["pts"] != rb["pts"]:
			return ra["pts"] > rb["pts"]
		var gda: int = ra["gf"] - ra["ga"]
		var gdb: int = rb["gf"] - rb["ga"]
		if gda != gdb:
			return gda > gdb
		if ra["gf"] != rb["gf"]:
			return ra["gf"] > rb["gf"]
		if teams[a].name != teams[b].name:
			return teams[a].name < teams[b].name
		return int(a) < int(b))
	return ids


func user_alive_in_playoffs() -> bool:
	if phase != "playoffs":
		return false
	var po: Dictionary = playoffs[user_div()]
	if not po["seeds"].has(user_team):
		return false
	# alive if not eliminated in any finished stage
	for st in po["stages"]:
		for m in st:
			if m.size() >= 4 and (m[0] == user_team or m[1] == user_team):
				var won: bool = (m[2] > m[3]) == (m[0] == user_team)
				if not won:
					return false
	return true


func next_user_fixture() -> Array:
	## [home, away, needs_winner] or [] when the user has nothing to play right now.
	if phase == "league":
		for g in fixtures[user_div()][matchday]:
			if g[0] == user_team or g[1] == user_team:
				return [g[0], g[1], false]
	elif phase == "playoffs" and user_alive_in_playoffs():
		var po: Dictionary = playoffs[user_div()]
		var pairs := _stage_pairs(user_div())
		for g in pairs:
			if g[0] == user_team or g[1] == user_team:
				return [g[0], g[1], true]
	return []


func fixture_token() -> String:
	var fx := next_user_fixture()
	if fx.is_empty():
		return ""
	return "%d:%s:%d:%d:%d:%d" % [season, phase, matchday, stage, fx[0], fx[1]]


func _calendar_row(label: String, home: int, away: int, score: Array, current: bool, knockout: bool) -> Dictionary:
	return {"label": label, "home": home, "away": away, "score": score.duplicate(), "current": current, "knockout": knockout}


func user_calendar() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var d := season_user_div()
	if d < 0:
		return rows
	for round_index in ROUNDS:
		for pair in fixtures[d][round_index]:
			if not pair.has(user_team):
				continue
			var score: Array = []
			for game in results[d][round_index]:
				if game[0] == pair[0] and game[1] == pair[1]:
					score = [game[2], game[3]]
					break
			rows.append(_calendar_row("Rodada %02d" % (round_index + 1), int(pair[0]), int(pair[1]), score, phase == "league" and round_index == matchday, false))
			break
	if phase in ["playoffs", "offseason"]:
		var played: Array = playoffs[d]["stages"]
		for i in played.size():
			for game in played[i]:
				if game[0] == user_team or game[1] == user_team:
					rows.append(_calendar_row(STAGE_NAMES[i], int(game[0]), int(game[1]), [game[2], game[3]], false, true))
					break
		if phase == "playoffs":
			var next := next_user_fixture()
			if not next.is_empty():
				rows.append(_calendar_row(STAGE_NAMES[stage], int(next[0]), int(next[1]), [], true, true))
	return rows


func stage_label() -> String:
	if phase == "league":
		return "Rodada %d / %d" % [matchday + 1, ROUNDS]
	if phase == "playoffs":
		return STAGE_NAMES[stage]
	return "Temporada encerrada"


# ------------------------------------------------------------------ results

func sim_score(a: int, b: int, needs_winner: bool) -> Array:
	var ra := team(a).rating()
	var rb := team(b).rating()
	var diff := ra - rb + 0.4  # small home edge
	var la := 2.1 * exp(diff * 0.095)
	var lb := 2.1 * exp(-diff * 0.095)
	var ga := _poisson(la)
	var gb := _poisson(lb)
	if needs_winner and ga == gb:
		var p := 1.0 / (1.0 + exp(-diff * 0.25))
		if rng.randf() < p:
			ga += 1
		else:
			gb += 1
	_credit_sim_stats(a, ga, gb)
	_credit_sim_stats(b, gb, ga)
	return [ga, gb]


func _poisson(l: float) -> int:
	var L := exp(-l)
	var k := 0
	var p := 1.0
	while true:
		p *= rng.randf()
		if p <= L:
			break
		k += 1
		if k > 15:
			break
	return k


func _credit_sim_stats(tid: int, gf: int, ga: int) -> void:
	var t: TeamData = teams[tid]
	for p in t.players:
		(p as PlayerData).count("apps")
	for g in gf:
		var s := _weighted_player(t, "sht", true)
		s.count("goals")
		if rng.randf() < 0.6:
			var a := _weighted_player(t, "pas", true)
			if a != s:
				a.count("assists")
	var gk: PlayerData = t.players[0]
	gk.count("saves", maxi(0, int(rng.randi_range(1, 5)) - ga / 2))
	for i in rng.randi_range(2, 7):
		_weighted_player(t, "tkl", true).count("tackles")


func _weighted_player(t: TeamData, key: String, outfield: bool) -> PlayerData:
	var total := 0.0
	for i in range(1 if outfield else 0, 6):
		total += pow(float((t.players[i] as PlayerData).stat(key)), 1.5)
	var r := rng.randf() * total
	for i in range(1 if outfield else 0, 6):
		r -= pow(float((t.players[i] as PlayerData).stat(key)), 1.5)
		if r <= 0.0:
			return t.players[i]
	return t.players[5]


func _apply_table(d: int, h: int, a: int, gh: int, ga: int) -> void:
	var tb: Dictionary = table[d]
	var rh: Dictionary = tb[h]
	var ra: Dictionary = tb[a]
	rh["p"] += 1
	ra["p"] += 1
	rh["gf"] += gh
	rh["ga"] += ga
	ra["gf"] += ga
	ra["ga"] += gh
	if gh > ga:
		rh["w"] += 1
		ra["l"] += 1
		rh["pts"] += 3
	elif gh < ga:
		ra["w"] += 1
		rh["l"] += 1
		ra["pts"] += 3
	else:
		rh["d"] += 1
		ra["d"] += 1
		rh["pts"] += 1
		ra["pts"] += 1


## Records the user's match (from MatchView result) and simulates the rest of the matchday/stage.
## `result` needs "score" [home, away] and optionally "pstats" (12 entries, home 0..5, away 6..11).
func record_user_match(result: Dictionary, expected_token: String = "") -> Dictionary:
	if pending_summary:
		return {}
	var fx := next_user_fixture()
	if fx.is_empty() or (expected_token != "" and expected_token != fixture_token()):
		return {}
	var h: int = fx[0]
	var a: int = fx[1]
	var previous_goals := CareerAwards.completed_goals(self)
	var raw_score: Variant = result.get("score", [])
	var aborted := bool(result.get("aborted", false))
	if not aborted:
		if not raw_score is Array or raw_score.size() != 2:
			return {}
		for value in raw_score:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value) < 0.0 or float(value) != floorf(float(value)):
				return {}
		if fx[2] and raw_score[0] == raw_score[1]:
			# Knockout matches must finish through the existing golden goal.
			return {}
	var gh := 0 if aborted else int(raw_score[0])
	var ga := 0 if aborted else int(raw_score[1])
	if aborted:
		# walking off counts as a 0-3 defeat
		gh = 0 if h == user_team else 3
		ga = 3 if h == user_team else 0
	var raw_stats: Variant = result.get("pstats", [])
	var ps: Array = raw_stats if raw_stats is Array else []
	for side in 2:
		var t: TeamData = teams[h if side == 0 else a]
		for i in 6:
			var pd: PlayerData = t.players[i]
			pd.count("apps")
			if ps.size() == 12 and not aborted and ps[side * 6 + i] is Dictionary:
				var st: Dictionary = ps[side * 6 + i]
				for k in ["goals", "assists", "shots", "tackles", "saves"]:
					pd.count(k, maxi(0, int(st.get(k, 0))))
				if int(st.get("play_ticks", 0)) > 0:
					pd.record_rating(MatchReport.rating(st))
	var user_home := h == user_team
	var gf := gh if user_home else ga
	var gagainst := ga if user_home else gh
	var opp := a if user_home else h
	var summary := _award(gf, gagainst, opp)
	if aborted:
		summary["points"] = 0.0
		summary["level"] = 0
	summary["aborted"] = aborted
	summary["player_levels"] = individual_levels(int(summary["level"]), ps, 0 if user_home else 1, aborted)
	summary["fixture"] = fixture_token()
	summary["home"] = h
	summary["away"] = a
	summary["score"] = [gh, ga]
	summary["highlight"] = MatchReport.compact_result(result)
	# Archive before advancing the stage, which may close the season.
	CareerTacticArchive.append_match(tactical_season, result, 0 if user_home else 1, [gh, ga])
	if phase == "league":
		results[user_div()][matchday].append([h, a, gh, ga])
		_apply_table(user_div(), h, a, gh, ga)
		_finish_league_round()
	else:
		_finish_playoff_stage([h, a, gh, ga])
	summary["new_objectives"] = CareerAwards.new_goals(self, previous_goals)
	summary["new_achievements"] = CareerAwards.refresh(self)
	last_summary = summary
	pending_summary = true
	return summary


func skip_without_user() -> void:
	## Advance only an elimination round in which the user has no fixture.
	## Never silently omit a scheduled user match or pending reward.
	if pending_summary or not next_user_fixture().is_empty():
		return
	if phase == "playoffs":
		_finish_playoff_stage([])
		CareerAwards.refresh(self)


func _finish_league_round() -> void:
	for d in DIVS:
		for g in fixtures[d][matchday]:
			if g[0] == user_team or g[1] == user_team:
				continue
			var sc := sim_score(g[0], g[1], false)
			results[d][matchday].append([g[0], g[1], sc[0], sc[1]])
			_apply_table(d, g[0], g[1], sc[0], sc[1])
	matchday += 1
	if matchday >= ROUNDS:
		_start_playoffs()


func _start_playoffs() -> void:
	phase = "playoffs"
	stage = 0
	for d in DIVS:
		var top: Array = standings(d).slice(0, 8)
		playoffs[d] = {"seeds": top, "stages": []}


func _stage_pairs(d: int) -> Array:
	var po: Dictionary = playoffs[d]
	if stage == 0:
		var s: Array = po["seeds"]
		return [[s[0], s[7]], [s[3], s[4]], [s[1], s[6]], [s[2], s[5]]]
	var prev: Array = po["stages"][stage - 1]
	var winners: Array = []
	for m in prev:
		winners.append(m[0] if m[2] > m[3] else m[1])
	var out: Array = []
	for i in range(0, winners.size(), 2):
		out.append([winners[i], winners[i + 1]])
	return out


func _finish_playoff_stage(user_result: Array) -> void:
	for d in DIVS:
		var pairs := _stage_pairs(d)
		var done: Array = []
		for g in pairs:
			if not user_result.is_empty() and g[0] == user_result[0] and g[1] == user_result[1]:
				done.append(user_result)
			else:
				var sc := sim_score(g[0], g[1], true)
				done.append([g[0], g[1], sc[0], sc[1]])
		playoffs[d]["stages"].append(done)
	stage += 1
	if stage >= 3:
		_end_season()


func playoff_winner(d: int) -> int:
	var st: Array = playoffs[d]["stages"]
	if st.size() < 3:
		return -1
	var f: Array = st[2][0]
	return f[0] if f[2] > f[3] else f[1]


func playoff_finalists(d: int) -> Array:
	var st: Array = playoffs[d]["stages"]
	if st.size() < 3:
		return []
	return [st[2][0][0], st[2][0][1]]


func _end_season() -> void:
	phase = "offseason"
	news.clear()
	var ud := user_div()
	var user_pos := standings(ud).find(user_team) + 1
	var champion := playoff_winner(0)
	var up: Array = []      # [div] -> ids moving up from div
	var down: Array = []    # [div] -> ids moving down from div
	for d in DIVS:
		up.append(playoff_finalists(d) if d > 0 else [])
		var st := standings(d)
		down.append([st[PER_DIV - 1], st[PER_DIV - 2]] if d < DIVS - 1 else [])
	# a finalist that also finished bottom-two cannot happen (finalists are top 8)
	var entry := {
		"season": season, "champion": champion, "champion_name": teams[champion].name,
		"user_div": ud, "user_pos": user_pos, "user_playoff": _user_playoff_text(ud),
	}
	entry["individual_prizes"] = CareerAwards.season_prizes(self, ud)
	entry["tactics"] = tactical_season.duplicate(true)
	history.append(entry)
	news.append("%s venceu a %s!" % [teams[champion].name, CUP_NAME])
	if champion == user_team:
		news.append("VOCÊS SÃO OS CAMPEÕES!")
	for d in DIVS:
		for tid in up[d]:
			divisions[d].erase(tid)
			divisions[d - 1].append(tid)
			if tid == user_team:
				news.append("Promovido à %s!" % div_name(d - 1))
		for tid in down[d]:
			divisions[d].erase(tid)
			divisions[d + 1].append(tid)
			if tid == user_team:
				news.append("Rebaixado à %s." % div_name(d + 1))
	entry["next_div"] = user_div()
	CareerAwards.archive_season(self, entry)
	news.append("Metas da temporada: %d/%d medalhas." % [int(entry["medals"]), entry["objectives"].size()])
	var individual_count := CareerAwards.club_prize_count(entry["individual_prizes"], user_team)
	if individual_count > 0:
		news.append("Seu clube conquistou %d categorias de premiações individuais." % individual_count)
	_ai_offseason()


func _user_playoff_text(d: int) -> String:
	var po: Dictionary = playoffs[d]
	if not po["seeds"].has(user_team):
		return "não classificado para a fase final"
	var reached := 0
	for i in po["stages"].size():
		for m in po["stages"][i]:
			if m[0] == user_team or m[1] == user_team:
				reached = i
				var won: bool = (m[2] > m[3]) == (m[0] == user_team)
				if i == 2 and won:
					return "campeão da fase final" if d > 0 else "campeão da " + CUP_NAME
	return "eliminado na fase: " + STAGE_NAMES[reached].to_lower()


func _ai_offseason() -> void:
	## AI squads drift toward their (new) division's level.
	for d in DIVS:
		for tid in divisions[d]:
			if tid == user_team:
				continue
			var t: TeamData = teams[tid]
			for i in 6:
				var pd: PlayerData = t.players[i]
				for k in C.STAT_KEYS:
					var target: float = DIV_MEANS[d]
					if k == "kep" and i != 0:
						target *= 0.45
					var v := float(pd.stat(k))
					var delta := 0
					if v < target - 1.0 and rng.randf() < 0.6:
						delta = 1
					elif v > target + 1.5 and rng.randf() < 0.5:
						delta = -1
					elif rng.randf() < 0.2:
						delta = rng.randi_range(-1, 1)
					pd.add_stat(k, delta)


func next_season() -> void:
	if phase != "offseason" or pending_summary:
		return
	CareerRivalries.archive_finished_season(self)
	var roster := user()
	for i in 6:
		(roster.players[i] as PlayerData).archive_season(season, roster.role_of(i))
	season += 1
	last_summary.clear()
	start_season()


# ------------------------------------------------------------------ progression

func _award(gf: int, ga: int, opp: int) -> Dictionary:
	var ur := user().rating()
	var orr := team(opp).rating()
	var pts := gf * 0.8 - ga * 0.4
	if gf > ga:
		pts += 1.2
	elif gf == ga:
		pts += 0.4
	pts += (orr - ur) * 0.25
	var level := clampi(int(floor(pts / 1.8)), 0, 4)
	return {"points": snappedf(pts, 0.1), "level": level, "opp_rating": orr, "user_rating": ur}


static func auto_stat(pd: PlayerData, role: String) -> String:
	var prio: Array = {
		"GK": ["kep", "kep", "pas", "spd"],
		"DEF": ["tkl", "spd", "pas", "tkl"],
		"MID": ["pas", "spd", "tkl", "sht"],
		"FWD": ["sht", "spd", "sht", "pas"],
	}[role]
	var best: String = prio[0]
	var bv := 999.0
	for i in prio.size():
		var k: String = prio[i]
		var v := pd.stat(k) + i * 2.0
		if pd.stat(k) < C.STAT_MAX and v < bv:
			bv = v
			best = k
	return best


static func individual_levels(base: int, ps: Array, side: int, aborted: bool) -> Array:
	var levels: Array = []
	for i in 6:
		var earned := clampi(base, 0, 4)
		if aborted:
			earned = 0
		elif ps.size() == 12 and ps[side * 6 + i] is Dictionary:
			var row: Dictionary = ps[side * 6 + i]
			if int(row.get("play_ticks", 0)) > 0:
				var note := MatchReport.rating(row)
				if note >= 8.0:
					earned += 1
				elif note < 5.5:
					earned -= 1
		levels.append(clampi(earned, 0, 4))
	return levels


func pending_player_level(i: int) -> int:
	var levels: Variant = last_summary.get("player_levels", [])
	if levels is Array and levels.size() == 6 and i >= 0 and i < 6:
		var value: Variant = levels[i]
		if (value is int or value is float) and is_finite(float(value)):
			return clampi(int(value), 0, 4)
	return clampi(int(last_summary.get("level", 0)), 0, 4)


func apply_upgrades(choices: Array, level: int, individual: bool = false) -> void:
	## choices[i] = stat key for player i (6 entries). Empty string = auto.
	var earned := clampi(level, 0, 4)
	var t := user()
	for i in 6:
		var amount := pending_player_level(i) if individual else earned
		if amount == 0:
			continue
		var key := str(choices[i]) if i < choices.size() else ""
		if not C.STAT_KEYS.has(key):
			key = auto_stat(t.players[i], t.role_of(i))
		var pd: PlayerData = t.players[i]
		var gained := pd.add_stat(key, amount)
		pd.count("upgrade_points", gained)


func confirm_upgrades(choices: Array = []) -> bool:
	# Consume the reward exactly once, using its recorded level. The
	# caller cannot supply a different level or replay a finished match.
	if not pending_summary:
		return false
	apply_upgrades(choices, int(last_summary.get("level", 0)), true)
	pending_summary = false
	return true


# ------------------------------------------------------------------ individual training

const TRAINING_MATCHES := 3
const TRAINING_FOCUS := {
	"GK": ["kep", "pas", "spd"],
	"DEF": ["tkl", "spd", "pas"],
	"MID": ["pas", "tkl", "sht", "spd"],
	"FWD": ["sht", "spd", "pas"],
}
const TRAINING_NAMES := {
	"kep": "Reflexos e defesas",
	"pas": "Distribuição e passes",
	"spd": "Agilidade e velocidade",
	"tkl": "Marcação e desarmes",
	"sht": "Finalização",
}


func training_choices(i: int) -> Array:
	if i < 0 or i >= 6:
		return []
	return TRAINING_FOCUS.get(user().role_of(i), []).duplicate()


func training_available(i: int) -> int:
	if i < 0 or i >= 6:
		return 0
	var pd: PlayerData = user().players[i]
	var earned := floori(float(pd.career.get("rated_matches", 0)) / float(TRAINING_MATCHES))
	return maxi(0, earned - int(pd.career.get("training_sessions", 0)))


func can_practice(i: int, key: String) -> bool:
	return not pending_summary and phase != "offseason" and not next_user_fixture().is_empty() and training_choices(i).has(key)


func can_train(i: int, key: String) -> bool:
	if not can_practice(i, key) or training_available(i) <= 0:
		return false
	var pd: PlayerData = user().players[i]
	return pd.stat(key) < C.STAT_MAX


func train_player(i: int, key: String) -> bool:
	if not can_train(i, key):
		return false
	var pd: PlayerData = user().players[i]
	var gain := pd.add_stat(key, 1)
	if gain <= 0:
		return false
	pd.training_focus = key
	pd.count("training_sessions")
	pd.count("upgrade_points", gain)
	return true


func begin_training_drill(i: int, key: String) -> String:
	if not can_practice(i, key):
		return ""
	_training_serial += 1
	var fixture := fixture_token()
	var token := "%s/treino/%d" % [fixture, _training_serial]
	_training_pending = {"token": token, "fixture": fixture, "slot": i, "key": key,
		"difficulty": clampi(int(opts.get("difficulty", 1)), 0, 3), "player": user().players[i]}
	return token


func finish_training_drill(i: int, key: String, token: String, result: Dictionary) -> Dictionary:
	var response := {"recorded": false, "awarded": false, "personal_best": false}
	if token == "" or token != str(_training_pending.get("token", "")):
		return response
	# Consume the launch token before inspecting the report. One callback,
	# including an aborted or malformed result, can resolve this launch.
	var attempt := _training_pending
	_training_pending = {}
	if bool(result.get("aborted", true)) or attempt["fixture"] != fixture_token() or attempt["slot"] != i or attempt["key"] != key or not can_practice(i, key):
		return response
	if user().players[i] != attempt["player"] or int(attempt["difficulty"]) != clampi(int(opts.get("difficulty", 1)), 0, 3):
		return response
	var report: Variant = result.get("drill", {})
	if not report is Dictionary:
		return response
	var summary := CareerDrill.record_summary(report)
	if summary.is_empty() or int(summary["slot"]) != i or str(summary["key"]) != key or int(summary["difficulty"]) != int(attempt["difficulty"]):
		return response
	var awarded := bool(summary["passed"]) and train_player(i, key)
	var pd: PlayerData = user().players[i]
	response["recorded"] = true
	response["awarded"] = awarded
	response["personal_best"] = pd.record_training(key, int(summary["difficulty"]), i == 0, season, int(summary["score"]), bool(summary["passed"]), awarded, int(summary["ticks"]))
	return response


# ------------------------------------------------------------------ leaders

func leaders(key: String, d: int = -1, n: int = 10) -> Array:
	## [[PlayerData, TeamData, value], ...] sorted desc, for one division or all (-1).
	var rows: Array = []
	for dd in DIVS:
		if d >= 0 and dd != d:
			continue
		for tid in table[dd].keys():
			var t: TeamData = teams[tid]
			for p in t.players:
				var v := int((p as PlayerData).season.get(key, 0))
				if v > 0:
					rows.append([p, t, v])
	rows.sort_custom(func(x, y): return x[2] > y[2])
	return rows.slice(0, n)


# ------------------------------------------------------------------ persistence

func to_dict() -> Dictionary:
	var ts: Array = []
	for t in teams:
		ts.append((t as TeamData).to_dict())
	var tbl: Array = []
	for d in DIVS:
		var o := {}
		for k in table[d]:
			o[str(k)] = table[d][k]
		tbl.append(o)
	return {
		"version": 4, "seed": seed, "rng_state": str(rng.state), "teams": ts, "divisions": divisions,
		"user_team": user_team, "season": season, "phase": phase, "round": matchday, "stage": stage,
		"fixtures": fixtures, "results": results, "table": tbl, "playoffs": playoffs,
		"history": history, "opts": opts, "news": news,
		"tactical_season": tactical_season.duplicate(true),
		"last_summary": last_summary.duplicate(true), "pending_summary": pending_summary,
		"achievements": achievements.duplicate(),
		"rivalry_archive": rivalry_archive.duplicate(true), "rivalry_since": rivalry_since,
	}


static func from_dict(d: Dictionary) -> Career:
	var c := Career.new()
	c.seed = int(d.get("seed", 1))
	c.rng.seed = c.seed
	if d.has("rng_state"):
		c.rng.state = int(str(d["rng_state"]))
	for td in d["teams"]:
		c.teams.append(TeamData.from_dict(td))
	c.divisions = _int_nested(d["divisions"])
	c.user_team = int(d["user_team"])
	c.season = int(d["season"])
	c.phase = str(d["phase"])
	c.matchday = int(d["round"])
	c.stage = int(d.get("stage", 0))
	c.fixtures = _int_nested(d["fixtures"])
	c.results = _int_nested(d["results"])
	c.table = []
	for o in d["table"]:
		var tb := {}
		for k in o:
			var row := {}
			for f in o[k]:
				row[f] = int(o[k][f])
			tb[int(k)] = row
		c.table.append(tb)
	c.playoffs = []
	for po in d["playoffs"]:
		c.playoffs.append({"seeds": _int_nested(po["seeds"]), "stages": _int_nested(po["stages"])})
	c.history = d.get("history", []).duplicate(true)
	c.tactical_season = CareerTacticArchive.normalized(d.get("tactical_season", {}))
	for entry in c.history:
		if entry.has("tactics"):
			entry["tactics"] = CareerTacticArchive.normalized(entry["tactics"])
	for k in d.get("opts", {}):
		c.opts[k] = d["opts"][k]
	c.opts["tactic"] = c.user_tactic()
	c.opts["individual_orders"] = c.user_orders()
	c.news = d.get("news", [])
	var summary: Variant = d.get("last_summary", {})
	c.last_summary = summary.duplicate(true) if summary is Dictionary else {}
	# Version 1 never persisted pending upgrades. Do not invent rewards
	# when reopening an old save or reapply any already spent attributes.
	c.pending_summary = bool(d.get("pending_summary", false)) and not c.last_summary.is_empty()
	CareerAwards.restore(c, d.get("achievements", {}))
	# Old saves retain only the actual results from the current season.
	# Never fabricate opponents or scores from season-level history.
	c.rivalry_since = c.season
	var raw_archive: Variant = d.get("rivalry_archive", {})
	var since: Variant = d.get("rivalry_since", c.season)
	if int(d.get("version", 1)) >= 4 and CareerRivalries.valid_archive(raw_archive, since, c.season, c.user_team):
		c.rivalry_archive = CareerRivalries.normalized_archive(raw_archive)
		c.rivalry_since = int(since)
	return c


static func _int_nested(v):
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(_int_nested(x))
		return out
	if v is float:
		return int(v)
	return v


static func slot_path(slot: int) -> String:
	return "user://career_%d.json" % slot


func save(slot: int) -> bool:
	if slot < 0 or slot >= 3:
		return false
	var saved := CareerStore.save(slot_path(slot), to_dict())
	if saved:
		recovery_source = ""
	return saved


static func inspect_slot(slot: int) -> Dictionary:
	if slot < 0 or slot >= 3:
		return {"status": "corrupt", "source": "", "data": {}}
	return CareerStore.inspect(slot_path(slot))


static func load_slot(slot: int) -> Career:
	var inspection := inspect_slot(slot)
	var data: Dictionary = inspection["data"]
	if data.is_empty():
		return null
	var c := Career.from_dict(data)
	c.recovery_source = str(inspection["source"])
	return c


static func delete_slot(slot: int) -> bool:
	return slot >= 0 and slot < 3 and CareerStore.delete(slot_path(slot))


static func slot_summary(slot: int) -> String:
	return inspection_summary(inspect_slot(slot))


static func inspection_summary(inspection: Dictionary) -> String:
	var data: Dictionary = inspection["data"]
	if data.is_empty():
		return "" if inspection["status"] == "empty" else "Carreira danificada — sem cópia válida"
	var ut := int(data["user_team"])
	var name := str(data["teams"][ut]["name"])
	var div := 0
	for d in DIVS:
		if data["divisions"][d].has(ut) or data["divisions"][d].has(float(ut)):
			div = d
	var suffix := " · Cópia recuperável" if inspection["status"] == "recovered" else ""
	return "%s — temporada %d, %s%s" % [name, int(data["season"]), div_name(div), suffix]


static func localized_playoff(value: String) -> String:
	# Old saves store the original English display strings.
	match value:
		"missed the playoffs":
			return "não classificado para a fase final"
		"won the playoffs":
			return "campeão da fase final"
		"won the Pitchbox Cup":
			return "campeão da Copa Pitchbox"
		"lost in the quarter-final":
			return "eliminado nas quartas de final"
		"lost in the semi-final":
			return "eliminado na semifinal"
		"lost in the final":
			return "eliminado na final"
	return value


static func localized_news(value: String) -> String:
	if value == "YOU ARE THE CHAMPIONS!":
		return "VOCÊS SÃO OS CAMPEÕES!"
	if value.ends_with(" won the Pitchbox Cup!"):
		return value.trim_suffix(" won the Pitchbox Cup!") + " venceu a Copa Pitchbox!"
	if value.begins_with("Promoted to Division "):
		return value.replace("Promoted to Division ", "Promovido à Divisão ")
	if value.begins_with("Relegated to Division "):
		return value.replace("Relegated to Division ", "Rebaixado à Divisão ")
	return value
