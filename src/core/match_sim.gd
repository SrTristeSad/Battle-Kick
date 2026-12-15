class_name MatchSim
extends RefCounted
## The match engine. Pure logic, fixed step (C.TICK), seeded RNG: the same
## setup + the same inputs give the same match. Rendering reads its state.

# Aerial kinds (SimPlayer.anim while ST_AERIAL)
enum { AER_VOLLEY, AER_HEADER, AER_BICYCLE }

var teams: Array = []          # [TeamData, TeamData]
var players: Array = []        # Array[SimPlayer], 12 entries (team 0: 0..5, team 1: 6..11)
var ball := SimBall.new()
var rng := RandomNumberGenerator.new()

var phase: int = C.PH_KICKOFF
var phase_t: float = 0.0
var clock: float = 180.0       # seconds of play left (<= 0 and length <= 0 = untimed)
var length: float = 180.0
var overtime := false
var needs_winner := false
var ended_after_goal := false
var goal_celebrant := -1
var score := [0, 0]
var kickoff_team := 0
var difficulty := [1, 1]       # 0 easy .. 3 pro, per team
var career_opponent := -1 # only official human career matches
var career_user_style: int = ClubTactics.BALANCED
var career_user_orders: Array = IndividualTactics.defaults()
var career_tactic_changes := 0
var career_opponent_style: int = ClubTactics.BALANCED
var career_opponent_changes := 0
# Bounded per-profile match analytics; only official career play ticks.
var career_style_stats: Array = []
var _career_tactic_before: Array = []
const TACTICAL_METRICS := ["released_shots", "passes", "completed_passes", "poss"]
# Shared pacing for AI teammates in competitive human matches. Human
# commands still use only the original athlete-specific resource limits.
var ai_next_attack_tick := [0, 0]
var ai_next_power_tick := [0, 0]
var practice := false
var roleplay := false
var drill_slot := -1 # optional fixed athlete, including keeper, for career drills
var keeper_shot_drill := false
var finishing_drill := false
var finishing_aim_z := 0.0
var agility_drill := false
var agility_carry := false
var defense_drill := false
var defense_carrier := 11
var defense_receiver := 9
var defense_pass_trial := false
var defense_level := 0
var defense_side := 1.0
var defense_elapsed := 0.0
var defense_pass_sent := false
var passing_drill := false
var passing_receiver := -1
var passing_decoy := -1
var passing_choice := -1
var passing_defender := -1
var passing_origin := Vector2.ZERO
var passing_distance := 0.0
var passing_side := 1.0
var passing_level := 0
var passing_elapsed := 0.0
var auto_switch := true
var fouls_on := true
var street_combat := false
var field_type := C.FIELD_COURT
var surface_type := C.SURFACE_ASPHALT
var goal_marker_types: Array[int] = []
var traffic_enabled := false
var traffic_until := INF
var traffic_direction := 1.0
var traffic_count := 1
var traffic_rng := RandomNumberGenerator.new()
var cards := {}                # player index -> yellow cards
var sp_team := -1              # set piece: team taking it
var sp_penalty := false
var sp_taker := -1
var sp_street_kind := C.RESTART_NONE
var sp_street_spot := Vector2.ZERO
var penalty_lock := false      # during a penalty only taker and keeper move until the kick
var humans: Array = []         # [{id, team, player, input, switch_cd}]
var events: Array = []         # cleared every tick: [{type: String, ...}]
var tick_n: int = 0
var time_played: float = 0.0

var stats: Array = []          # per team {shots, on_target, tackles, saves, poss}
var pstats: Array = []         # per player {goals, assists, shots, tackles, saves}
var goals_log: Array = []      # [{team, scorer, assist, own, time}]

var pass_target: int = -1
var pass_from: int = -1
var pass_t: float = 0.0
var chest_control_owner := -1
# Record of an actual targeted kick, independent of AI pass prediction.
# Also verifies that pass energy and commentary belong to an uninterrupted
# release and reception, rather than a stale tactical pass target.
var visual_pass_target := -1
var visual_pass_from := -1
var visual_pass_touch := -1
var visual_pending_receiver := -1
var visual_pending_kicker := -1
var pending_cross := false
var cross_touch := -1
var shot_id: int = 0
var touch_id: int = 0          # bumps on every touch; a keeper gets one try per touch
var shot_by: int = -1
var shot_live: bool = false
# Analytics uses a released-kick token, separate from the AI shot intent.
var report_shooter := -1
var report_shot_touch := -1
var rebound_team := -1
var rebound_touch := -1
var rebound_remaining := 0.0
var _last_rebound_touch := -1
var ball_path := PackedVector3Array()
var chase_order: Array = [[], []]

# Replay ring buffer
const REPLAY_TICKS := int(C.REPLAY_SECONDS * 60.0) + 120
var replay_buf: Array = []
var replay_head: int = 0
var replay_fire_touch := -1
const REPLAY_HEADER := 5
const REPLAY_PLAYER_STRIDE := 7
const REPLAY_EFFECT_HEADER := 5 # fire, owner, velocity xyz
const REPLAY_EFFECT_STRIDE := 3 # active, power, guard
const REPLAY_SKILL_STRIDE := 4 # remaining, technique, side, dribble

const PATH_N := 40
const PATH_DT := 0.05

const DIFF := [
	{"react": 0.50, "shoot": 0.35, "tackle": 0.35, "aim": 1.6, "steal": 0.6, "gk": -0.10, "onetouch": 0.1, "pace": 0.88},
	{"react": 0.33, "shoot": 0.55, "tackle": 0.8, "aim": 1.15, "steal": 0.85, "gk": 0.0, "onetouch": 0.25, "pace": 0.95},
	{"react": 0.22, "shoot": 0.75, "tackle": 1.3, "aim": 0.9, "steal": 1.05, "gk": 0.04, "onetouch": 0.4, "pace": 1.0},
	{"react": 0.14, "shoot": 0.9, "tackle": 1.9, "aim": 0.75, "steal": 1.2, "gk": 0.08, "onetouch": 0.55, "pace": 1.0},
]


# ------------------------------------------------------------------ setup

func setup(t0: TeamData, t1: TeamData, opts: Dictionary = {}) -> void:
	teams = [t0, t1]
	rng.seed = int(opts.get("seed", 12345))
	length = float(opts.get("length", 180.0))
	clock = length
	needs_winner = bool(opts.get("needs_winner", false))
	difficulty = opts.get("difficulty", [1, 1]).duplicate()
	ai_next_attack_tick = [0, 0]
	ai_next_power_tick = [0, 0]
	practice = bool(opts.get("practice", false))
	roleplay = bool(opts.get("roleplay", false))
	drill_slot = clampi(int(opts.get("drill_slot", -1)), -1, 5)
	keeper_shot_drill = false
	finishing_drill = false
	finishing_aim_z = 0.0
	agility_drill = false
	agility_carry = false
	defense_drill = false
	defense_elapsed = 0.0
	defense_pass_sent = false
	passing_drill = false
	passing_receiver = -1
	passing_decoy = -1
	passing_choice = -1
	passing_defender = -1
	passing_elapsed = 0.0
	auto_switch = bool(opts.get("auto_switch", true))
	street_combat = bool(opts.get("street_combat", false))
	var raw_field := int(opts.get("field_type", C.FIELD_COURT))
	field_type = C.normalize_field(raw_field)
	var map_rng := RandomNumberGenerator.new()
	map_rng.seed = int(opts.get("seed", 12345)) ^ 98267
	var default_surface := C.SURFACE_DIRT if raw_field == C.FIELD_STONES else map_rng.randi_range(C.SURFACE_ASPHALT, C.SURFACE_DIRT)
	surface_type = clampi(int(opts.get("surface_type", default_surface)), C.SURFACE_ASPHALT, C.SURFACE_DIRT)
	goal_marker_types.clear()
	if field_type == C.FIELD_STREET:
		goal_marker_types = C.marker_layout(int(opts.get("seed", 12345)), int(opts.get("marker_layout", -1)))
	ball.field_type = field_type
	ball.surface_type = surface_type
	traffic_enabled = field_type != C.FIELD_COURT and not practice and bool(opts.get("traffic", true))
	traffic_rng.seed = int(opts.get("seed", 12345)) ^ 71913
	traffic_until = traffic_rng.randf_range(C.TRAFFIC_MIN_INTERVAL, C.TRAFFIC_MAX_INTERVAL) if traffic_enabled else INF
	fouls_on = bool(opts.get("fouls", true)) and not practice and not street_combat
	cards.clear()
	penalty_lock = false
	players.clear()
	pstats.clear()
	for t in 2:
		for s in 6:
			var p := SimPlayer.new()
			p.index = players.size()
			p.team = t
			p.slot = s
			p.power_kind = s % C.POWER_NAMES.size()
			p.data = teams[t].players[s]
			p.role = C.STREET_FORMATION[s - 1][0] if field_type == C.FIELD_STREET and s >= 1 and s <= C.STREET_PLAYERS else teams[t].role_of(s)
			p.street_power_scale = field_type == C.FIELD_STREET
			# Keep stable roster/replay indices; open street fields never field a keeper.
			if (field_type == C.FIELD_STREET and (s == 0 or s > C.STREET_PLAYERS)) or (practice and t == 1 and (field_type == C.FIELD_STREET or s != 0)):
				p.active = false
				p.pos = Vector2(0, 99)
			players.append(p)
			pstats.append({"goals": 0, "assists": 0, "shots": 0, "tackles": 0, "saves": 0,
				"released_shots": 0, "released_on_target": 0, "passes": 0, "completed_passes": 0,
				"play_ticks": 0, "manual_ticks": 0, "possession_ticks": 0, "own_goals": 0, "fouls": 0, "yellow": 0, "red": 0,
				"skills": 0, "powers": 0, "combat_hits": 0, "guards": 0, "shot_blocks": 0, "crosses": 0, "aerial_shots": 0})
	stats = []
	for t in 2:
		stats.append({"shots": 0, "on_target": 0, "tackles": 0, "saves": 0, "poss": 0, "fouls": 0, "yellow": 0, "red": 0,
			"released_shots": 0, "released_on_target": 0, "passes": 0, "completed_passes": 0,
			"skills": 0, "powers": 0, "combat_hits": 0, "guards": 0, "shot_blocks": 0, "crosses": 0, "aerial_shots": 0})
	career_opponent = -1
	career_user_style = ClubTactics.BALANCED
	career_user_orders = IndividualTactics.defaults()
	career_tactic_changes = 0
	career_opponent_style = ClubTactics.BALANCED
	career_opponent_changes = 0
	career_style_stats.clear()
	_career_tactic_before.clear()
	humans.clear()
	for h in opts.get("humans", []):
		humans.append({"id": int(h["id"]), "team": int(h["team"]), "player": -1, "input": InputFrame.new(), "switch_cd": 0.0})
	var opponent_side := int(opts.get("career_opponent", -1))
	if opponent_side in [0, 1] and field_type == C.FIELD_COURT and not practice and drill_slot < 0 and not team_has_human(opponent_side) and team_has_human(1 - opponent_side):
		career_opponent = opponent_side
		career_opponent_style = ClubTactics.for_club((teams[opponent_side] as TeamData).id)
		career_user_style = ClubTactics.normalized_style(opts.get("career_user_style", ClubTactics.BALANCED))
		career_user_orders = IndividualTactics.normalized(opts.get("career_user_orders", []))
		_init_career_style_stats()
	replay_buf.clear()
	replay_head = 0
	replay_fire_touch = -1
	start_kickoff(int(opts.get("kickoff", 0)))


func attack_dir(team: int) -> float:
	return 1.0 if team == 0 else -1.0


func half_length() -> float:
	return C.field_half_length(field_type)


func half_width() -> float:
	return C.field_half_width(field_type)


func formation_slot(p: SimPlayer) -> Array:
	if field_type == C.FIELD_STREET and p.slot >= 1 and p.slot <= C.STREET_PLAYERS:
		return C.STREET_FORMATION[p.slot - 1]
	return teams[p.team].slots()[p.slot - 1]


func goal_pos(team: int) -> Vector2:
	## The goal `team` attacks.
	return Vector2(attack_dir(team) * half_length(), 0.0)


func own_goal(team: int) -> Vector2:
	return Vector2(-attack_dir(team) * half_length(), 0.0)


func ball_flat() -> Vector2:
	return Vector2(ball.pos.x, ball.pos.z)


func level(team: int) -> Dictionary:
	return DIFF[clampi(int(difficulty[team]), 0, 3)]


func club_style(team: int) -> int:
	if career_opponent < 0 or team not in [0, 1]:
		return ClubTactics.BALANCED
	if team == career_opponent:
		return career_opponent_style
	return career_user_style


func individual_order(p: SimPlayer) -> int:
	if career_opponent < 0 or p.team != 1 - career_opponent or not p.active or p.human >= 0 or p.slot < 1 or p.slot > IndividualTactics.SLOT_COUNT or p.is_gk():
		return IndividualTactics.NORMAL
	return int(career_user_orders[p.slot - 1])


func update_opponent_tactic() -> bool:
	if not can_change_career_tactic() or phase != C.PH_PLAY or penalty_lock:
		return false
	var base_id := ClubTactics.for_club((teams[career_opponent] as TeamData).id)
	var margin := int(score[career_opponent]) - int(score[1 - career_opponent])
	var desired := ClubTactics.adaptive_style(base_id, margin, clock, length, overtime)
	if desired == career_opponent_style:
		return false
	career_opponent_style = desired
	career_opponent_changes += 1
	# Both sides share the court planning cache. Rebuild the assignments
	# in normal order this tick, without disrupting ball or player state.
	_clear_court_tactics()
	_defense_roles_dirty = true
	return true


func _init_career_style_stats() -> void:
	for team in 2:
		var rows := []
		for style in 4:
			rows.append({"ticks": 0, "goals_for": 0, "goals_against": 0,
				"released_shots": 0, "passes": 0, "completed_passes": 0, "poss": 0})
		career_style_stats.append(rows)
		_career_tactic_before.append([0, 0, 0, 0, 0, 0])


func _capture_career_tactic_tick() -> void:
	if career_style_stats.is_empty():
		return
	for team in 2:
		var before: Array = _career_tactic_before[team]
		before[0] = int(score[team])
		before[1] = int(score[1 - team])
		for i in TACTICAL_METRICS.size():
			before[i + 2] = int(stats[team][TACTICAL_METRICS[i]])


func _record_career_tactic_tick() -> void:
	if career_style_stats.is_empty():
		return
	for team in 2:
		# The effective profile was selected at the beginning of _play_tick.
		# Credit actions to the profile active when each action occurred, not
		# to the profile active when a shot/pass was initiated.
		var row: Dictionary = career_style_stats[team][club_style(team)]
		var before: Array = _career_tactic_before[team]
		row["ticks"] += 1
		row["goals_for"] += maxi(0, int(score[team]) - int(before[0]))
		row["goals_against"] += maxi(0, int(score[1 - team]) - int(before[1]))
		for i in TACTICAL_METRICS.size():
			var key: String = TACTICAL_METRICS[i]
			row[key] += maxi(0, int(stats[team][key]) - int(before[i + 2]))


func career_tactics_summary() -> String:
	if career_opponent not in [0, 1]:
		return ""
	var base_id := ClubTactics.for_club((teams[career_opponent] as TeamData).id)
	return "Táticas · Sua equipe: %s (%d mudanças)\nAdversário: %s → %s (%d mudanças)" % [
		ClubTactics.title(career_user_style), career_tactic_changes,
		ClubTactics.title(base_id), ClubTactics.title(career_opponent_style), career_opponent_changes]


func can_change_career_tactic() -> bool:
	return career_opponent in [0, 1] and field_type == C.FIELD_COURT and not practice and drill_slot < 0 and phase != C.PH_FULLTIME and team_has_human(1 - career_opponent) and not team_has_human(career_opponent)


func change_career_tactic(style: Variant) -> bool:
	if not can_change_career_tactic() or not ClubTactics.valid_style(style):
		return false
	var next := int(style)
	if next == career_user_style:
		return true
	career_user_style = next
	career_tactic_changes += 1
	# Invalidate only tactical decisions. Do not touch physical state,
	# in-flight passes, set pieces, control assignments or the match clock.
	_clear_court_tactics()
	_defense_roles_dirty = true
	return true


func team_has_human(team: int) -> bool:
	for h in humans:
		if h["team"] == team:
			return true
	return false


func human_of(id: int) -> Dictionary:
	for h in humans:
		if h["id"] == id:
			return h
	return {}


func possession_team() -> int:
	if ball.owner < 0:
		return -1
	return (players[ball.owner] as SimPlayer).team


func team_players(team: int, outfield_only: bool = false) -> Array:
	var out: Array = []
	for p in players:
		var sp := p as SimPlayer
		if sp.team == team and sp.active and (not outfield_only or not sp.is_gk()):
			out.append(sp)
	return out


func keeper(team: int) -> SimPlayer:
	return players[team * 6]


# ------------------------------------------------------------------ kickoff / positions

func formation_spot(p: SimPlayer, kickoff: bool) -> Vector2:
	var dirx := attack_dir(p.team)
	if p.is_gk():
		return own_goal(p.team) + Vector2(dirx * C.GK_LINE_OFFSET, 0)
	var s: Array = formation_slot(p)
	var depth: float = s[1]
	var width: float = s[2]
	if kickoff:
		depth = minf(depth * 0.85, -0.1)
	return Vector2(dirx * depth * half_length(), width * half_width() * 0.7)


func start_kickoff(team: int) -> void:
	chest_control_owner = -1
	pending_cross = false
	cross_touch = -1
	if DefensiveTransition.enabled(self):
		reset_transition(team)
	goal_celebrant = -1
	report_shooter = -1
	report_shot_touch = -1
	visual_pending_receiver = -1
	visual_pending_kicker = -1
	visual_pass_target = -1
	visual_pass_from = -1
	visual_pass_touch = -1
	sp_street_kind = C.RESTART_NONE
	street_support_targets.clear()
	street_support_anchor = -1
	street_support_refresh = 0.0
	_clear_court_tactics()
	kickoff_team = team
	phase = C.PH_KICKOFF
	phase_t = C.KICKOFF_DELAY
	ball.reset(Vector2.ZERO)
	pass_target = -1
	pass_from = -1
	shot_live = false
	var kicker: SimPlayer = null
	var best_depth := -99.0
	for p in players:
		var sp := p as SimPlayer
		if not sp.active:
			continue
		sp.vel = Vector2.ZERO
		sp.set_state(C.ST_RUN, 0.0)
		sp.clear_buffer()
		sp.charge_t = -1.0
		sp.ai_run_dir = Vector2.ZERO
		sp.clear_combat_read()
		sp.clear_footwork()
		sp.gk_read_touch = -1
		sp.gk_read_tick = -1
		sp.gk_dive_touch = -1
		sp.touch_cd = 0.0
		sp.blocking = false
		sp.cancel_skill()
		sp.skill_cd = 0.0
		sp.combat_guard_t = 0.0
		sp.power_t = 0.0
		sp.pos = formation_spot(sp, true)
		sp.facing = Vector2(attack_dir(sp.team), 0)
		if sp.team == team and not sp.is_gk():
			var d: float = formation_slot(sp)[1]
			if d > best_depth:
				best_depth = d
				kicker = sp
		if sp.team != team and sp.pos.length() < 3.5:
			sp.pos = sp.pos.normalized() * 3.5 if sp.pos.length() > 0.01 else Vector2(-attack_dir(team) * 3.5, 0)
	if kicker != null:
		kicker.pos = Vector2(-attack_dir(team) * C.DRIBBLE_OFFSET, 0)
		ball.owner = kicker.index
		ball.last_touch = kicker.index
		kicker.steal_guard = 1.0
	_assign_humans_kickoff(kicker)
	events.append({"type": "whistle"})


func _assign_humans_kickoff(kicker: SimPlayer) -> void:
	for p in players:
		(p as SimPlayer).human = -1
	for h in humans:
		h["player"] = -1
		h["switch_cd"] = 0.0
	for h in humans:
		var team: int = h["team"]
		var choice: SimPlayer = null
		if fixed_drill_controller(h):
			var selected := players[drill_slot] as SimPlayer
			if selected.active:
				choice = selected
		if choice != null:
			pass
		elif kicker != null and kicker.team == team and kicker.human < 0:
			choice = kicker
		else:
			choice = _nearest_free_outfield(team, ball_flat())
		if choice != null:
			_give_control(h, choice)


func _nearest_free_outfield(team: int, at: Vector2) -> SimPlayer:
	var best: SimPlayer = null
	var bd := INF
	for sp in team_players(team, true):
		var p := sp as SimPlayer
		if p.human >= 0:
			continue
		# Prefer standing players, but retain a fallback for compulsory assignments.
		var d := p.pos.distance_squared_to(at) + (0.0 if p.can_act() else 1000000.0)
		if d < bd:
			bd = d
			best = p
	return best


func fixed_drill_controller(h: Dictionary) -> bool:
	return field_type == C.FIELD_COURT and drill_slot >= 0 and drill_slot < 6 and roleplay and humans.size() == 1 and int(h["team"]) == 0


func manual_drill_keeper(p: SimPlayer) -> bool:
	return drill_slot == 0 and p.index == 0 and p.human >= 0 and not humans.is_empty() and fixed_drill_controller(humans[0])


func _give_control(h: Dictionary, p: SimPlayer) -> void:
	# Never let two controllers drive the same athlete, even when a
	# compulsory restart bypasses the ordinary switch-candidate filter.
	if fixed_drill_controller(h) and p.index != drill_slot:
		return
	var allow_keeper := fixed_drill_controller(h) and drill_slot == 0 and p.index == 0
	if not p.active or (p.is_gk() and not allow_keeper) or p.team != int(h["team"]) or (p.human >= 0 and p.human != int(h["id"])):
		return
	var cur: int = h["player"]
	if cur == p.index:
		return
	if cur >= 0:
		var previous := players[cur] as SimPlayer
		previous.human = -1
		previous.clear_combat_read()
		previous.clear_footwork()
		previous.charge_t = -1.0
		previous.blocking = false
		previous.cancel_skill()
		previous.clear_buffer()
	h["player"] = p.index
	p.human = h["id"]
	_defense_roles_dirty = true
	p.clear_combat_read()
	p.clear_footwork()
	p.cancel_skill()
	p.clear_buffer()
	p.charge_t = -1.0
	p.blocking = false


func clear_human_commands() -> void:
	for h in humans:
		h["input"] = InputFrame.new()
		var idx: int = h["player"]
		if idx >= 0:
			var p := players[idx] as SimPlayer
			p.charge_t = -1.0
			p.blocking = false
			p.cancel_skill()
			p.clear_footwork()
			p.clear_buffer()


# ------------------------------------------------------------------ main tick

func tick(inputs: Dictionary = {}) -> void:
	var prior_phase := phase
	events.clear()
	tick_n += 1
	var dt := C.TICK
	for h in humans:
		if inputs.has(h["id"]):
			h["input"] = inputs[h["id"]]
	match phase:
		C.PH_KICKOFF:
			phase_t -= dt
			_keep_ball_with_owner()
			if phase_t <= 0.0:
				phase = C.PH_PLAY
		C.PH_PLAY:
			if traffic_enabled:
				traffic_until -= dt
				if traffic_until <= 0.0 and _can_start_traffic():
					_begin_traffic()
					return
			_capture_career_tactic_tick()
			_play_tick(dt)
			_record_career_tactic_tick()
			time_played += dt
			if not overtime and length > 0.0:
				clock -= dt
				if clock <= 0.0 and phase == C.PH_PLAY:
					clock = 0.0
					if needs_winner and score[0] == score[1]:
						overtime = true
						events.append({"type": "overtime"})
					else:
						_full_time()
		C.PH_TRAFFIC:
			# Gameplay is entirely frozen, including ball, combat, powers and clock.
			phase_t = maxf(0.0, phase_t - dt)
			for h in humans:
				(h["input"] as InputFrame).clear_edges()
			if phase_t <= 0.0:
				phase = C.PH_PLAY
				traffic_until = traffic_rng.randf_range(C.TRAFFIC_MIN_INTERVAL, C.TRAFFIC_MAX_INTERVAL)
				events.append({"type": "traffic_end"})
			return
		C.PH_GOAL:
			phase_t -= dt
			_goal_tick(dt)
			if phase_t <= 0.0:
				if ended_after_goal:
					_full_time()
				else:
					var conceding := 1 if goals_log.back()["team"] == 0 else 0
					start_kickoff(conceding)
		C.PH_FULLTIME:
			for p in players:
				(p as SimPlayer).vel *= 0.9
		C.PH_SETPIECE:
			phase_t -= dt
			for p in players:
				(p as SimPlayer).vel = Vector2.ZERO
			if sp_street_kind != C.RESTART_NONE:
				# The ball stays on the restart mark until the whistle.
				ball.pos = C.v3(sp_street_spot, C.BALL_R)
				ball.vel = Vector3.ZERO
				for h in humans:
					(h["input"] as InputFrame).clear_edges()
			else:
				_keep_ball_with_owner()
			if phase_t <= 0.0:
				phase = C.PH_PLAY
				sp_street_kind = C.RESTART_NONE
				penalty_lock = sp_penalty
				events.append({"type": "whistle"})
	# The final live tick may contain a save/block at the whistle.
	if phase != C.PH_FULLTIME or prior_phase == C.PH_PLAY:
		_record()


func _full_time() -> void:
	if DefensiveTransition.enabled(self):
		reset_transition()
	phase = C.PH_FULLTIME
	events.append({"type": "fulltime"})


func winner() -> int:
	if score[0] > score[1]:
		return 0
	if score[1] > score[0]:
		return 1
	return -1


# ------------------------------------------------------------------ traffic interruption

func _can_start_traffic() -> bool:
	# Never interrupt a shot in flight, a restart, or a charged kick.
	if not traffic_enabled or phase != C.PH_PLAY or penalty_lock or ball.owner < 0:
		return false
	var carrier := players[ball.owner] as SimPlayer
	return carrier.active and carrier.state == C.ST_RUN and carrier.charge_t < 0.0 and carrier.skill_t <= 0.0


func _begin_traffic() -> void:
	if DefensiveTransition.enabled(self):
		reset_transition(possession_team())
	phase = C.PH_TRAFFIC
	phase_t = C.TRAFFIC_TOTAL_TIME
	traffic_direction = 1.0 if traffic_rng.randi_range(0, 1) == 0 else -1.0
	traffic_count = 2 if traffic_rng.randf() < C.TRAFFIC_DOUBLE_CHANCE else 1
	for h in humans:
		(h["input"] as InputFrame).clear_edges()
		var idx: int = h["player"]
		if idx >= 0:
			(players[idx] as SimPlayer).clear_buffer()
	events.append({"type": "traffic_begin", "count": traffic_count})


func traffic_elapsed() -> float:
	return C.TRAFFIC_TOTAL_TIME - phase_t if phase == C.PH_TRAFFIC else 0.0


func traffic_clearance() -> float:
	if phase != C.PH_TRAFFIC:
		return 0.0
	var elapsed := traffic_elapsed()
	if elapsed < C.TRAFFIC_CLEAR_TIME:
		return smoothstep(0.0, C.TRAFFIC_CLEAR_TIME, elapsed)
	var return_start := C.TRAFFIC_CLEAR_TIME + C.TRAFFIC_DRIVE_TIME
	return 1.0 - smoothstep(return_start, C.TRAFFIC_TOTAL_TIME, elapsed)


func traffic_player_position(at: Vector2) -> Vector2:
	# Visual displacement only. The match positions are preserved exactly.
	# Monotonic mapping on either side of the central lane keeps players separated.
	var side := -1.0 if at.y < 0.0 else 1.0
	var distance := absf(at.y)
	if distance >= C.TRAFFIC_CLEAR_RADIUS:
		return at
	var sidewalk := lerpf(C.TRAFFIC_CLEARANCE, C.TRAFFIC_CLEAR_RADIUS, distance / C.TRAFFIC_CLEAR_RADIUS)
	return Vector2(at.x, side * lerpf(distance, sidewalk, traffic_clearance()))


func traffic_vehicle_direction(index: int) -> float:
	return traffic_direction if index == 0 else -traffic_direction


func traffic_car_x(index: int = 0) -> float:
	var progress := clampf((traffic_elapsed() - C.TRAFFIC_CLEAR_TIME) / C.TRAFFIC_DRIVE_TIME, 0.0, 1.0)
	return lerpf(-C.TRAFFIC_END_X, C.TRAFFIC_END_X, progress) * traffic_vehicle_direction(index)


func traffic_car_z(index: int = 0) -> float:
	# Two opposing directions use separate halves of the same carriageway.
	# No dedicated football lane, parking lane or shoulder.
	return C.TRAFFIC_LANE_OFFSET * traffic_vehicle_direction(index)


func _play_tick(dt: float) -> void:
	update_opponent_tactic()
	_update_rebound(dt)
	for p in players:
		var sp := p as SimPlayer
		if not sp.active:
			continue
		pstats[sp.index]["play_ticks"] += 1
		if sp.human >= 0:
			pstats[sp.index]["manual_ticks"] += 1
		if street_combat:
			sp.combat_tick(dt)
			sp.power_tick(dt)
		sp.touch_cd = maxf(0.0, sp.touch_cd - dt)
		sp.steal_guard = maxf(0.0, sp.steal_guard - dt)
		if sp.buf_action != C.ACT_NONE:
			sp.buf_t -= dt
			if not sp.buffer_valid(touch_id, ball.owner):
				sp.clear_buffer()
	pass_t -= dt
	if pass_t <= 0.0:
		pass_target = -1
	if ball.owner < 0:
		ball_path = ball.predict(PATH_N, PATH_DT)
	_update_transition(dt)
	_update_attack_combination(dt)
	_compute_chase_order()
	if field_type == C.FIELD_STREET:
		_update_street_support(dt)
	elif not humans.is_empty():
		_update_court_tactics(dt)
	if street_combat:
		# Resolve all guards before any human or AI attacks this tick.
		for obj in players:
			var p := obj as SimPlayer
			if p.human < 0:
				p.blocking = TeamAI.should_block(self, p)
			else:
				p.blocking = false
		for h in humans:
			var idx: int = h["player"]
			if idx >= 0:
				var p := players[idx] as SimPlayer
				var inp: InputFrame = h["input"]
				p.blocking = p.active and p.state == C.ST_RUN and inp.block_held
	for h in humans:
		h["switch_cd"] = maxf(0.0, h["switch_cd"] - dt)
		if penalty_lock and h["player"] != sp_taker:
			continue
		_human_control(h, dt)
	_refresh_defense_after_input()
	if passing_drill:
		passing_elapsed += dt
	if defense_drill:
		defense_elapsed += dt
	for p in players:
		var sp := p as SimPlayer
		if not sp.active:
			continue
		if agility_drill and sp.index != drill_slot:
			sp.vel = Vector2.ZERO
			continue
		if defense_drill and sp.index != drill_slot:
			_defense_partner_motion(sp, dt)
			continue
		if passing_drill and sp.index != drill_slot:
			_passing_partner_motion(sp, dt)
			continue
		if (keeper_shot_drill and sp.index != 0) or (finishing_drill and sp.index != drill_slot):
			sp.vel = Vector2.ZERO
			continue
		if penalty_lock and sp.index != sp_taker and not sp.is_gk():
			sp.vel = Vector2.ZERO
			continue
		if sp.is_gk():
			if not manual_drill_keeper(sp):
				_keeper_ai(sp, dt)
		elif sp.human < 0:
			TeamAI.think(self, sp, dt)
	for p in players:
		var sp := p as SimPlayer
		if sp.active:
			_update_state(sp, dt)
	# Sample the actual pre-integration positions only for interactive
	# games. CPU-only simulations retain the original tackle ordering.
	var slide_before: Array[Vector2] = []
	var ball_before := ball.pos
	if not humans.is_empty():
		for obj in players:
			slide_before.append((obj as SimPlayer).pos)
	_integrate_players(dt)
	# ball
	var straight_shot_path := ball.owner < 0
	if ball.owner >= 0:
		_keep_ball_with_owner()
	else:
		for e in ball.step(dt):
			events.append({"type": e, "speed": ball.vel.length(), "position": ball.pos, "velocity": ball.vel, "touch_id": touch_id})
			if e == "post":
				_mark_rebound(_released_shot_team())
			if e in ["wall", "post", "net", "netsfx", "ball_out"]:
				straight_shot_path = false
	if ball.in_goal != 0:
		_goal_scored(0 if ball.in_goal > 0 else 1)
		return
	if ball.out_of_play:
		_start_street_restart()
		return
	var owner_before_aerials := ball.owner
	var touch_before_aerials := touch_id
	_aerials()
	# A new aerial contact starts a new path, never sweep across a
	# discontinuity belonging to the earlier touch.
	if touch_id != touch_before_aerials or ball.owner != owner_before_aerials:
		ball_before = ball.pos
		straight_shot_path = false
	_slides(slide_before, ball_before)
	if phase != C.PH_PLAY:
		return # a whistle ends this tick's possession contests
	if straight_shot_path:
		_shot_blocks(slide_before, ball_before)
	_keeper_saves()
	_acquire()
	_steals(dt)
	var pt := possession_team()
	if pt >= 0:
		stats[pt]["poss"] += 1
		pstats[ball.owner]["possession_ticks"] += 1
	_auto_switch()


var combination_release_touch := -1
var combination_return_touch := -1
var combination_runner := -1
var combination_receiver := -1
var combination_remaining := 0.0
var combination_replans := 0
var combination_check_t := 0.0
var combination_origin := Vector2.ZERO
var combination_spot := Vector2.ZERO
var transition_owner := -1       # last confirmed possession, not a pass destination
var transition_team := -1
var transition_remaining := 0.0
var transition_loose := 0.0
var presser := [-1, -1]          # per team: the one player who goes for the ball
var _defense_roles_dirty := false
var cover := [-1, -1]            # per team: the one player who covers behind the presser
var street_support_targets: Dictionary = {}
var street_support_anchor := -1
var street_support_mask := 0
var street_support_refresh := 0.0
var court_support_targets: Dictionary = {}
var court_mark_targets: Dictionary = {}
var court_mark_assignments: Dictionary = {}
var court_tactics_anchor := -1
var court_tactics_mask := 0
var court_tactics_roles := Vector2i(-1, -1)
var court_tactics_refresh := 0.0


func clear_attack_combination(clear_release: bool = true) -> void:
	if combination_runner >= 0:
		court_tactics_refresh = 0.0
		street_support_refresh = 0.0
	combination_runner = -1
	combination_receiver = -1
	combination_remaining = 0.0
	combination_replans = 0
	combination_check_t = 0.0
	combination_origin = Vector2.ZERO
	combination_spot = Vector2.ZERO
	if clear_release:
		combination_release_touch = -1
		combination_return_touch = -1


func attack_run_active(index: int) -> bool:
	if index < 0 or index != combination_runner or combination_remaining <= 0.0 or not OffensiveCombination.enabled(self):
		return false
	if ball.owner != combination_receiver or combination_receiver < 0:
		return false
	var p := players[index] as SimPlayer
	var receiver := players[combination_receiver] as SimPlayer
	return OffensiveCombination.eligible_runner(p) and p.team == receiver.team and receiver.active and receiver.state in [C.ST_RUN, C.ST_KICK]


func _update_attack_combination(dt: float) -> void:
	if combination_runner < 0:
		return
	combination_remaining = maxf(0.0, combination_remaining - maxf(0.0, dt))
	if not attack_run_active(combination_runner):
		clear_attack_combination()
		return
	var p := players[combination_runner] as SimPlayer
	var receiver := players[combination_receiver] as SimPlayer
	# Re-evaluate the run at a bounded rate. A single redirection may use
	# the existing time left; never restart the timer or chain free runs.
	combination_check_t -= maxf(0.0, dt)
	if combination_check_t > 0.0:
		return
	combination_check_t = OffensiveCombination.RUN_RECHECK
	if not OffensiveCombination.run_obstructed(self, p, receiver, combination_spot):
		return
	if combination_replans > 0 and combination_remaining >= OffensiveCombination.MIN_REPLAN_TIME:
		var alternative := OffensiveCombination.choose_run(self, p, receiver, combination_remaining)
		if not alternative.is_empty():
			var spot: Vector2 = alternative["spot"]
			if spot.distance_to(combination_spot) >= 0.75:
				combination_spot = spot
				combination_replans -= 1
				court_tactics_refresh = 0.0
				street_support_refresh = 0.0
				return
	clear_attack_combination()


func _attack_pass_received(receiver: SimPlayer, source: int) -> void:
	var returned := source >= 0 and combination_return_touch == touch_id
	var eligible := source >= 0 and combination_release_touch == touch_id
	clear_attack_combination()
	if not OffensiveCombination.enabled(self):
		return
	if returned:
		events.append({"type": "combination", "by": receiver.index, "from": source})
		return # a completed give-and-go cannot recursively start another
	if not eligible:
		return
	var runner := players[source] as SimPlayer
	var plan := OffensiveCombination.choose_run(self, runner, receiver)
	if plan.is_empty():
		return
	combination_runner = runner.index
	combination_receiver = receiver.index
	combination_remaining = OffensiveCombination.WINDOW
	combination_replans = 1
	combination_check_t = 0.0
	combination_origin = runner.pos
	combination_spot = plan["spot"]
	court_tactics_refresh = 0.0
	street_support_refresh = 0.0


func reset_transition(team: int = -1) -> void:
	clear_rebound()
	pending_cross = false
	cross_touch = -1
	clear_attack_combination()
	transition_owner = team
	transition_team = -1
	transition_remaining = 0.0
	transition_loose = 0.0
	court_tactics_refresh = 0.0
	street_support_refresh = 0.0


func _update_transition(dt: float) -> void:
	if not DefensiveTransition.enabled(self):
		return
	if phase != C.PH_PLAY or penalty_lock:
		reset_transition()
		return
	var active_before := transition_team
	transition_remaining = maxf(0.0, transition_remaining - maxf(0.0, dt))
	if transition_remaining <= 0.0:
		transition_team = -1
	var owner := possession_team()
	if owner < 0:
		transition_loose += maxf(0.0, dt)
		if transition_loose > DefensiveTransition.LOOSE_MEMORY:
			transition_owner = -1
	else:
		if transition_owner >= 0 and transition_owner != owner:
			transition_team = owner
			transition_remaining = DefensiveTransition.COUNTER_SECONDS
		transition_owner = owner
		transition_loose = 0.0
	if active_before != transition_team:
		court_tactics_refresh = 0.0
		street_support_refresh = 0.0


func counterattacking(team: int) -> bool:
	if not DefensiveTransition.enabled(self) or phase != C.PH_PLAY or penalty_lock or transition_remaining <= 0.0 or transition_team != team:
		return false
	if ball.owner >= 0:
		return possession_team() == team
	# A directed pass must actually have been released and remain intact.
	if pass_target >= 0 and pass_target < players.size():
		var receiver := players[pass_target] as SimPlayer
		return receiver.team == team and receiver.can_act() and verified_pass_from(receiver) >= 0
	return false


func recovering_shape(team: int) -> bool:
	return counterattacking(1 - team)


func _clear_court_tactics() -> void:
	court_support_targets.clear()
	court_mark_targets.clear()
	court_mark_assignments.clear()
	court_tactics_anchor = -1
	court_tactics_refresh = 0.0


func _update_court_tactics(dt: float) -> void:
	var anchor := ball.owner if ball.owner >= 0 else pass_target
	if phase != C.PH_PLAY or penalty_lock or practice or anchor < 0 or anchor >= players.size():
		_clear_court_tactics()
		return
	var carrier := players[anchor] as SimPlayer
	if not carrier.active:
		_clear_court_tactics()
		return
	var mask := 0
	for obj in players:
		var p := obj as SimPlayer
		if p.can_act() and p.active:
			mask |= 1 << p.index
			if p.human >= 0:
				mask |= 1 << (p.index + 12)
	var defending := 1 - carrier.team
	var roles := Vector2i(presser[defending], cover[defending])
	court_tactics_refresh -= dt
	if anchor == court_tactics_anchor and mask == court_tactics_mask and roles == court_tactics_roles and court_tactics_refresh > 0.0:
		return
	var previous_marks := court_mark_assignments.duplicate()
	if anchor != court_tactics_anchor:
		court_support_targets.clear()
		if court_tactics_anchor < 0 or (players[court_tactics_anchor] as SimPlayer).team != carrier.team:
			previous_marks.clear()
	court_tactics_anchor = anchor
	court_tactics_mask = mask
	court_tactics_roles = roles
	court_tactics_refresh = 0.30
	court_support_targets = TeamAI.court_support_plan(self, carrier)
	court_mark_targets.clear()
	court_mark_assignments.clear()
	var plan := TeamAI.court_mark_plan(self, defending, anchor, previous_marks)
	for index in plan:
		court_mark_targets[index] = plan[index]["spot"]
		court_mark_assignments[index] = plan[index]["rival"]


func _update_street_support(dt: float) -> void:
	var anchor := ball.owner if ball.owner >= 0 else pass_target
	if anchor < 0 or anchor >= players.size() or not (players[anchor] as SimPlayer).active:
		street_support_targets.clear()
		street_support_anchor = -1
		street_support_refresh = 0.0
		return
	var carrier := players[anchor] as SimPlayer
	var mask := 0
	for obj in team_players(carrier.team, true):
		var p := obj as SimPlayer
		if p.can_act() and p.human < 0:
			mask |= 1 << p.index
	street_support_refresh -= dt
	if anchor == street_support_anchor and mask == street_support_mask and street_support_refresh > 0.0:
		return
	if anchor != street_support_anchor:
		street_support_targets.clear()
	street_support_anchor = anchor
	street_support_mask = mask
	street_support_refresh = 0.24
	street_support_targets = TeamAI.street_support_plan(self, carrier)


func _compute_chase_order() -> void:
	_defense_roles_dirty = false
	for t in 2:
		var arr: Array = []
		for sp in team_players(t, true):
			var p := sp as SimPlayer
			if p.state in [C.ST_DOWN, C.ST_RECOVER, C.ST_STAGGER]:
				arr.append([99.0 + p.pos.distance_to(ball_flat()), p.index])
			else:
				arr.append([intercept_time(p), p.index])
		arr.sort_custom(func(a, b): return a[0] < b[0])
		var order: Array = []
		var times := {}
		for a in arr:
			order.append(a[1])
			times[a[1]] = a[0]
		chase_order[t] = order
		_pick_presser(t, order, times)


func _refresh_defense_after_input() -> void:
	if not DefensiveTransition.enabled(self) or phase != C.PH_PLAY or penalty_lock:
		return
	var dirty := _defense_roles_dirty
	for team in 2:
		var press_id := int(presser[team])
		var cover_id := int(cover[team])
		if press_id >= 0 and not (players[press_id] as SimPlayer).can_act():
			dirty = true
		if cover_id >= 0:
			var p := players[cover_id] as SimPlayer
			if p.human >= 0 or not p.can_act():
				dirty = true
	if not dirty:
		return
	_compute_chase_order()
	if field_type == C.FIELD_STREET:
		_update_street_support(0.0)
	else:
		_update_court_tactics(0.0)


func _pick_presser(t: int, order: Array, times: Dictionary) -> void:
	## Exactly one player per team chases the ball. A human-controlled player who is about
	## as close as the best team-mate is the presser himself, so the AI does not join him.
	## The choice is sticky (0.35 s margin) so two players do not swap and both run.
	if order.is_empty():
		presser[t] = -1
		cover[t] = -1
		return
	if field_type == C.FIELD_STREET or not humans.is_empty():
		# Never assign pressing or covering to an athlete who cannot move in
		# coordinated play. Preserve the classic CPU-only balance tuning.
		var available: Array = []
		for idx in order:
			if (players[idx] as SimPlayer).can_act():
				available.append(idx)
		order = available
		if order.is_empty():
			presser[t] = -1
			cover[t] = -1
			return
	if DefensiveTransition.enabled(self):
		var selected := DefensiveTransition.choose_presser(self, t, order, times, int(presser[t]))
		presser[t] = selected
		cover[t] = DefensiveTransition.choose_cover(self, t, order, selected, int(cover[t]))
		return
	var best: int = order[0]
	for h in humans:
		if h["team"] == t and h["player"] >= 0 and order.has(h["player"]) and times.has(h["player"]):
			if float(times[h["player"]]) <= float(times[best]) + 0.6:
				best = h["player"]
	var cur: int = presser[t]
	if cur >= 0 and order.has(cur) and times.has(cur) and cur != best and (players[best] as SimPlayer).human < 0:
		if float(times[cur]) <= float(times[best]) + 0.35 and (players[cur] as SimPlayer).can_act():
			best = cur
	presser[t] = best
	# Classic cover: the next quickest defender or midfielder.
	cover[t] = -1
	for idx in order:
		if idx == best:
			continue
		var q := players[idx] as SimPlayer
		if (field_type == C.FIELD_STREET or q.role != "FWD") and q.human < 0:
			cover[t] = idx
			break


func chase_rank(p: SimPlayer) -> int:
	return chase_order[p.team].find(p.index)


static func interception_reach(p: SimPlayer, target: Vector2, seconds: float, speed: float) -> float:
	# Estimate achievable displacement along the path, starting with the
	# athlete's actual velocity. A player facing the wrong way must brake
	# before accelerating; a moving player can reach a pass sooner.
	var t := maxf(seconds, 0.0)
	var direction := (target - p.pos).normalized()
	var initial := clampf(p.vel.dot(direction), -speed, speed)
	var accel := maxf(p.accel(), 0.01)
	var accelerate_for := minf(t, (speed - initial) / accel)
	var travel := initial * accelerate_for + 0.5 * accel * accelerate_for * accelerate_for
	travel += speed * (t - accelerate_for)
	return maxf(0.0, travel) + C.CONTROL_DIST


func _can_reach_sample(p: SimPlayer, target: Vector2, t: float, speed: float) -> bool:
	if not humans.is_empty() and not practice:
		return p.pos.distance_to(target) <= interception_reach(p, target, t, speed)
	return p.pos.distance_to(target) <= speed * t + C.CONTROL_DIST


func intercept_time(p: SimPlayer) -> float:
	if ball.owner >= 0:
		return p.pos.distance_to(ball_flat()) / p.max_speed()
	var sp := p.max_speed()
	var top := _reach_y(p)
	for k in ball_path.size():
		var t := (k + 1) * PATH_DT
		var bp := ball_path[k]
		if bp.y > top:
			continue
		if _can_reach_sample(p, Vector2(bp.x, bp.z), t, sp):
			return t
	return PATH_N * PATH_DT + p.pos.distance_to(ball_flat()) / sp


func _reach_y(p: SimPlayer) -> float:
	## Highest ball a player plans to meet: the receiver of a lob goes where it drops to
	## his chest, everyone else also counts balls he could head.
	if is_cross_for(p):
		return 2.0
	return C.CHEST_MAX_Y - 0.1 if p.index == pass_target else 2.0


func intercept_point(p: SimPlayer) -> Vector2:
	if ball.owner >= 0:
		# go for the ball in front of the carrier, not his back
		var o := players[ball.owner] as SimPlayer
		return ball_flat() + o.vel * 0.3
	var sp := p.max_speed()
	var top := _reach_y(p)
	for k in ball_path.size():
		var t := (k + 1) * PATH_DT
		var bp := ball_path[k]
		if bp.y > top:
			continue
		var f := Vector2(bp.x, bp.z)
		if _can_reach_sample(p, f, t, sp):
			return f
	if ball_path.size() > 0:
		var last := ball_path[ball_path.size() - 1]
		return Vector2(last.x, last.z)
	return ball_flat()


# ------------------------------------------------------------------ humans

# Keep only the most recent football intent. Recovery cannot synthesize
# a tackle, a power activation, a feint, or an extra kick during wind-up.
static func football_command(inp: InputFrame) -> int:
	if inp.pass_pressed:
		return C.ACT_PASS
	if inp.lob_pressed:
		return C.ACT_LOB
	if inp.aerial_pressed:
		return C.ACT_AERIAL
	if inp.shoot_pressed:
		return C.ACT_SHOOT
	return C.ACT_NONE


func _incoming_for(p: SimPlayer) -> bool:
	if ball.owner >= 0:
		return false
	var displacement := p.pos - ball_flat()
	return pass_target == p.index or (displacement.length() < 7.0 and Vector2(ball.vel.x, ball.vel.z).dot(displacement) > 0.0)


func _buffer_recovery_command(p: SimPlayer, inp: InputFrame) -> void:
	# Do not shorten actual animation states or accept commands during a
	# pending kick, tackle, knockdown, stagger or celebration.
	if not p.active or p.state not in [C.ST_RECOVER, C.ST_KICK] or p.kick_t > 0.0 or p.state_t > C.BUFFER_TIME:
		return
	if inp.block_held or inp.attack_pressed or inp.power_pressed or inp.skill_pressed:
		p.clear_buffer()
		return
	var action := football_command(inp)
	if action == C.ACT_NONE:
		return
	var movement := inp.move.limit_length(1.0)
	var dir := human_pass_direction(p, movement)
	var shot_hint := dir if field_type == C.FIELD_STREET else movement
	if ball.owner == p.index:
		p.buffer(action, shot_hint if action == C.ACT_SHOOT else dir, touch_id, true)
	elif _incoming_for(p):
		# A high incoming ball still needs the normal aerial reach and
		# contact checks once recovery ends. No forced reception.
		if ball.pos.y > C.AERIAL_MIN_Y and action in [C.ACT_SHOOT, C.ACT_LOB]:
			action = C.ACT_AERIAL
		p.buffer(action, shot_hint if action == C.ACT_SHOOT else dir, touch_id)


func _free_street_pass(p: SimPlayer, hint: Vector2, lob: bool = false) -> void:
	# No eligible receiver in the selected direction: play into space.
	# Do not keep a previous assisted destination or turn toward the goal.
	var dir := manual_street_direction(p, hint)
	pass_target = -1
	pass_from = -1
	pass_t = 0.0
	if lob:
		lob_to(p, ball_flat() + dir * 14.0, -1, false, true)
	else:
		kick(p, C.v3(dir * ground_pass_speed(5.0), 0.14), "pass")


func _execute_carrier_command(p: SimPlayer, action: int, dir: Vector2, held: bool, dt: float) -> void:
	if action == C.ACT_NONE:
		return
	p.clear_buffer()
	p.charge_t = -1.0
	match action:
		C.ACT_PASS:
			var target := choose_pass_target(p, dir)
			if target >= 0:
				pass_to(p, players[target])
			elif field_type == C.FIELD_STREET and p.human >= 0:
				_free_street_pass(p, dir)
			else:
				kick(p, C.v3(dir * 12.0, 0.3), "pass")
		C.ACT_LOB:
			var target := choose_pass_target(p, dir, true)
			if target >= 0:
				directed_lob(p, players[target] as SimPlayer)
			elif field_type == C.FIELD_STREET and p.human >= 0:
				_free_street_pass(p, dir, true)
			else:
				lob_to(p, p.pos + dir * 14.0, -1)
		C.ACT_AERIAL:
			flick_up(p, dir)
		C.ACT_SHOOT:
			p.charge_t = 0.0
			if not held:
				shoot(p, dir, minf(dt / C.SHOT_CHARGE_TIME, 1.0))
				p.charge_t = -1.0


func _human_control(h: Dictionary, dt: float) -> void:
	var idx: int = h["player"]
	if idx < 0:
		return
	var p := players[idx] as SimPlayer
	var inp: InputFrame = h["input"]
	p.control_move = Vector2.ZERO
	if agility_drill and p.index == drill_slot:
		_agility_control(p, inp, dt)
		return
	if passing_drill and p.index == drill_slot:
		_passing_control(p, inp, dt)
		return
	if finishing_drill and p.index == drill_slot:
		_finishing_control(p, inp, dt)
		return
	if manual_drill_keeper(p):
		_manual_keeper_control(p, inp, dt)
		return
	if p.buf_action != C.ACT_NONE and not p.buffer_valid(touch_id, ball.owner):
		p.clear_buffer()
	# Switching is a controller command, not an athlete action.
	if inp.switch_pressed and not roleplay and ball.owner != p.index:
		if _switch_to_nearest(h):
			return
	if not p.can_act() or p.state == C.ST_HOLD:
		p.charge_t = -1.0
		_buffer_recovery_command(p, inp)
		return
	var command := football_command(inp)
	if p.buf_possession and (command != C.ACT_NONE or inp.block_held or inp.attack_pressed or inp.power_pressed or inp.skill_pressed):
		p.clear_buffer()
	var queued_carrier := p.buf_possession and p.buffer_valid(touch_id, ball.owner)
	if street_combat:
		p.blocking = inp.block_held and p.state == C.ST_RUN
		if inp.power_pressed and not p.blocking and try_power(p, inp.move):
			if p.state != C.ST_RUN:
				return
		if inp.attack_pressed and not p.blocking and try_combat_attack(p):
			p.charge_t = -1.0
			return
	var has_ball := ball.owner == p.index
	var mv := inp.move.limit_length(1.0)
	p.control_move = mv
	if not has_ball:
		p.dribble_phase = 0.0
		if p.skill_dribble:
			p.cancel_skill()
	var mul := C.CARRY_SPEED_MUL if has_ball else 1.0
	if street_combat and p.blocking:
		p.cancel_skill()
		mul *= 0.55
	var direct_action := queued_carrier or DribbleControl.football_priority(inp, p.charge_t)
	if inp.skill_pressed and not direct_action:
		try_skill(p, mv)
	if p.skill_t > 0.0:
		if not direct_action:
			# Change direction immediately but stay on the physical pitch and
			# preserve collisions. No teleport, stun or invulnerability.
			var burst := C.STREET_SKILL_SPEED_MUL if field_type == C.FIELD_STREET else C.SKILL_SPEED_MUL
			var technique_speed := SkillTechnique.speed_factor(p.skill_kind, p.skill_t)
			p.steer(p.skill_dir * p.max_speed() * burst * mul * technique_speed, dt, burst)
			return
		p.cancel_skill()
	p.steer_controlled(mv * p.max_speed() * mul, dt)
	var dir := human_pass_direction(p, mv)
	if has_ball:
		# A different football action cancels any unfinished shot; otherwise a
		# simultaneous button release could replace a pass during its wind-up.
		if queued_carrier and command == C.ACT_NONE:
			var queued_action := p.buf_action
			var queued_dir := p.buf_dir
			_execute_carrier_command(p, queued_action, queued_dir, inp.shoot_held, dt)
		elif command != C.ACT_NONE:
			_execute_carrier_command(p, command, mv if command == C.ACT_SHOOT else dir, inp.shoot_held, dt)
		if p.charge_t >= 0.0 and ball.owner == p.index:
			# Saturate the meter but let the human choose when to shoot.
			p.charge_t = minf(p.charge_t + dt, C.SHOT_CHARGE_TIME)
			if not inp.shoot_held:
				shoot(p, mv, p.charge_t / C.SHOT_CHARGE_TIME)
				p.charge_t = -1.0
		return
	p.charge_t = -1.0
	var bf := ball_flat()
	var near := p.pos.distance_to(bf)
	var loose := ball.owner < 0
	var airborne := loose and ball.pos.y > C.AERIAL_MIN_Y
	var incoming := _incoming_for(p)
	var opp_has := ball.owner >= 0 and (players[ball.owner] as SimPlayer).team != p.team
	var aerial_window := loose and AerialPlay.can_buffer(self, p, dir) if (inp.aerial_pressed or inp.shoot_pressed or inp.lob_pressed) else false
	if inp.aerial_pressed or ((inp.shoot_pressed or inp.lob_pressed) and ((airborne and near < 4.0) or (is_cross_for(p) and aerial_window))):
		if aerial_window or (airborne and near < 5.0):
			p.buffer(C.ACT_AERIAL, dir, touch_id)
		else:
			_start_aerial_anim(p, dir)
	elif inp.shoot_pressed:
		if incoming and not opp_has:
			p.buffer(C.ACT_SHOOT, dir if field_type == C.FIELD_STREET else mv, touch_id)
		elif not (ball.owner >= 0 and not opp_has):
			start_slide(p, dir)
	elif inp.pass_pressed:
		if incoming:
			p.buffer(C.ACT_PASS, dir, touch_id)
		elif not roleplay:
			_switch_to_nearest(h)
	elif inp.lob_pressed:
		if incoming:
			p.buffer(C.ACT_LOB, dir, touch_id)


func _switch_candidate(p: SimPlayer, h: Dictionary) -> bool:
	return p.active and p.team == int(h["team"]) and p.human < 0 and not p.is_gk() and p.state == C.ST_RUN


func _assign_switch(h: Dictionary, target: SimPlayer, reason: String, cooldown: float) -> void:
	var previous: int = h["player"]
	_give_control(h, target)
	if h["player"] != target.index or previous == target.index:
		return
	h["switch_cd"] = cooldown
	events.append({"type": "switch", "human": h["id"], "from": previous, "to": target.index, "reason": reason})


func _switch_to_nearest(h: Dictionary) -> bool:
	if roleplay:
		return false
	var team: int = h["team"]
	var current: int = h["player"]
	var receiver := visible_pass_receiver()
	if receiver >= 0 and ball.owner < 0:
		var q := players[receiver] as SimPlayer
		if q.index != current and _switch_candidate(q, h):
			_assign_switch(h, q, "manual_receive", 0.45)
			return true
	var best: SimPlayer = null
	var bd := INF
	for sp in team_players(team, true):
		var p := sp as SimPlayer
		if p.index == current or not _switch_candidate(p, h):
			continue
		var d := intercept_time(p)
		if d < bd:
			bd = d
			best = p
	if best == null:
		return false
	_assign_switch(h, best, "manual", 0.45)
	return true


func _auto_switch() -> void:
	if roleplay:
		return
	for h in humans:
		var idx: int = h["player"]
		var team: int = h["team"]
		var p: SimPlayer = players[idx] as SimPlayer if idx >= 0 else null
		# Transfer the passer's controller only after a directed kick is released.
		if ball.owner < 0 and idx >= 0 and visual_pass_from == idx and visual_pass_touch == touch_id:
			var receiver := visible_pass_receiver()
			if receiver >= 0:
				var q := players[receiver] as SimPlayer
				if _switch_candidate(q, h):
					_assign_switch(h, q, "pass", 0.45)
					continue
		if h["switch_cd"] > 0.0:
			continue
		if ball.owner >= 0 and ball.owner != idx:
			var owner := players[ball.owner] as SimPlayer
			if _switch_candidate(owner, h):
				_assign_switch(h, owner, "possession", 0.30)
				continue
		if not auto_switch or possession_team() == team:
			continue
		# Retain the intended receiver during ball travel.
		if idx >= 0 and ball.owner < 0 and visible_pass_receiver() == idx:
			continue
		var best: SimPlayer = null
		for candidate in chase_order[team]:
			var q := players[int(candidate)] as SimPlayer
			if _switch_candidate(q, h):
				best = q
				break
		if best == null:
			continue
		if p == null or not p.can_act() or intercept_time(best) + 0.6 < intercept_time(p):
			_assign_switch(h, best, "defence", 0.9)


# ------------------------------------------------------------------ actions

var _instant_kick := false     # first-time actions skip the wind-up


func kick(p: SimPlayer, v: Vector3, kind: String, visual_receiver: int = -1, is_cross: bool = false, presentation: int = -1) -> void:
	if chest_control_owner == p.index and ball.owner == p.index:
		ball.pos.y = C.BALL_R
	chest_control_owner = -1
	pending_cross = is_cross and kind == "lob" and visual_receiver >= 0
	var style := presentation if presentation >= 0 else KickPresentation.kick_style(kind, pending_cross, false, _instant_kick, p.state == C.ST_HOLD)
	cross_touch = -1
	# Record only the destination explicitly supplied by pass_to/lob_to.
	# It does not affect targeting, movement or ball physics.
	visual_pending_receiver = visual_receiver
	visual_pending_kicker = p.index
	visual_pass_target = -1
	visual_pass_from = -1
	visual_pass_touch = -1
	## A kick from the feet has a short wind-up: the ball stays at the foot until the
	## kicking leg reaches it, so the animation and the ball leaving agree.
	if ball.owner == p.index and p.state == C.ST_RUN and kind != "flick" and not _instant_kick:
		p.set_state(C.ST_KICK, C.KICK_WINDUP + C.KICK_RECOVERY_TIME, style)
		p.kick_t = C.KICK_WINDUP
		p.pending_v = v
		p.pending_kind = kind
		p.clear_buffer()
		if kind not in ["shot", "fire_shot"]:
			shot_live = false
		events.append({"type": "windup", "kind": kind, "by": p.index})
		return
	_release_kick(p, v, kind, style)


func _release_kick(p: SimPlayer, v: Vector3, kind: String, presentation: int = -1) -> void:
	clear_rebound()
	var style := presentation if presentation >= 0 else KickPresentation.kick_style(kind, pending_cross, false, _instant_kick, p.state == C.ST_HOLD)
	var counter := counterattacking(p.team) and kind in ["pass", "lob", "shot"] and v.x * attack_dir(p.team) > 3.0
	var crossed := pending_cross and kind == "lob" and visual_pending_kicker == p.index and visual_pending_receiver >= 0
	pending_cross = false
	cross_touch = -1
	var ground_link := OffensiveCombination.enabled(self) and kind == "pass" and visual_pending_kicker == p.index and visual_pending_receiver >= 0
	var returning := ground_link and p.index == combination_receiver and visual_pending_receiver == combination_runner and attack_run_active(combination_runner)
	clear_attack_combination()
	ball.owner = -1
	if v.length() > C.BALL_MAX_SPEED:
		v = v.normalized() * C.BALL_MAX_SPEED
	ball.vel = v
	ball.pos.y = maxf(ball.pos.y, C.BALL_R)
	ball.last_touch = p.index
	var prior_touch := touch_id
	touch_id += 1
	report_shooter = -1
	report_shot_touch = -1
	if kind in ["shot", "fire_shot"]:
		_report_shot(p)
	elif kind in ["pass", "lob"]:
		_report_count(p, "passes")
	if visual_pending_kicker == p.index and kind in ["pass", "lob"] and visual_pending_receiver >= 0:
		visual_pass_target = visual_pending_receiver
		visual_pass_from = p.index
		visual_pass_touch = touch_id
		if crossed:
			cross_touch = touch_id
			_report_count(p, "crosses")
			events.append({"type": "cross", "by": p.index, "receiver": visual_pass_target, "position": ball.pos, "velocity": v, "touch_id": touch_id})
		if ground_link:
			if returning:
				combination_return_touch = touch_id
			else:
				combination_release_touch = touch_id
	else:
		visual_pass_target = -1
		visual_pass_from = -1
		visual_pass_touch = -1
	visual_pending_receiver = -1
	visual_pending_kicker = -1
	penalty_lock = false
	p.touch_cd = C.TOUCH_COOLDOWN
	p.clear_buffer()
	p.kick_t = 0.0
	if p.state == C.ST_RUN or p.state == C.ST_HOLD:
		p.set_state(C.ST_KICK, C.KICK_RECOVERY_TIME, style)
	if kind not in ["shot", "fire_shot"]:
		shot_live = false
	# Capture contact before the ball is integrated or deflected.
	events.append({"type": "kick", "kind": kind, "power": v.length(), "by": p.index, "team": p.team, "counter": counter,
		"position": ball.pos, "velocity": v, "touch_id": touch_id, "prior_touch": prior_touch, "style": style})
	if kind == "fire_shot":
		replay_fire_touch = touch_id
		events.append({"type": "fire_shot", "by": p.index, "touch_id": touch_id,
			"position": ball.pos, "velocity": v})


func kick_origin_height(p: SimPlayer) -> float:
	# A buffered action retains its normal responsiveness. A new foot kick
	# uses the same grounded origin that kick() will actually release from.
	return C.BALL_R if chest_control_owner == p.index and ball.owner == p.index else ball.pos.y


func _noise_dir(d: Vector2, sigma_deg: float) -> Vector2:
	return d.rotated(deg_to_rad(rng.randfn(0.0, sigma_deg)))


func shoot(p: SimPlayer, hint: Vector2, power01: float, aim_z: float = 999.0, first_time: bool = false, fire: bool = false) -> void:
	var g := goal_pos(p.team)
	var from := ball_flat()
	# Gozinho is directional, not a goal-targeted shooting minigame.
	# Explicit scripted/AI aim and Fut Fight retain the existing policy.
	var manual := field_type == C.FIELD_STREET and p.human >= 0 and aim_z > 100.0
	if not manual and aim_z > 100.0:
		if hint.length() > 0.3 and absf(hint.normalized().y) > 0.3:
			aim_z = clampf(hint.normalized().y * 1.5, -1.0, 1.0) * (C.goal_half_width(field_type) - 0.4)
		elif field_type == C.FIELD_STREET:
			aim_z = 0.0
		else:
			var gk := keeper(1 - p.team)
			var side := -signf(gk.pos.y - from.y * 0.3)
			if side == 0.0:
				side = 1.0 if rng.randf() < 0.5 else -1.0
			aim_z = side * (C.goal_half_width(field_type) - 0.55)
	# Use a local, power-dependent reference for the kick arc and spread.
	# Never derive either from a goal the player did not aim at.
	var d := manual_street_direction(p, hint) * lerpf(5.0, 10.0, clampf(power01, 0.0, 1.0)) if manual else Vector2(g.x, aim_z) - from
	var dist := d.length()
	var s01 := C.stat01(p.data.stat("sht"))
	var speed := lerpf(C.SHOT_MIN, C.SHOT_MAX, s01 * 0.55 + power01 * 0.45)
	var sigma := lerpf(8.0, 2.2, s01) * (1.0 + dist / 22.0)
	if field_type == C.FIELD_STREET:
		speed = lerpf(C.STREET_SHOT_MIN, C.STREET_SHOT_MAX, s01 * 0.55 + power01 * 0.45)
		sigma *= 0.55
	if p.human < 0:
		sigma *= level(p.team)["aim"]
	if first_time:
		sigma *= 1.15
		speed *= 1.05
	if fire:
		speed = C.STREET_POWER_FIRE_SPEED if field_type == C.FIELD_STREET else C.POWER_FIRE_SPEED
		sigma *= 0.55
	var low := 0.25 if field_type == C.FIELD_COURT else 0.19
	var high := 1.9 if field_type == C.FIELD_COURT else 0.42
	var height_noise := 1.0
	var placed := false
	if OffensiveCombination.enabled(self) and not first_time and not fire and ball.owner == p.index:
		var profile := FinishingPlay.profile(self, p, power01, dist, d.normalized())
		sigma *= float(profile["sigma_scale"])
		low = float(profile["height_low"])
		high = float(profile["height_high"])
		height_noise = float(profile["height_noise"])
		placed = bool(profile["placed"])
	var dir := _noise_dir(d.normalized(), sigma)
	var t := dist / speed
	var h := rng.randf_range(low, high)
	var vy := (h - kick_origin_height(p) + 0.5 * C.GRAVITY * t * t) / maxf(t, 0.05)
	vy += rng.randfn(0.0, lerpf(1.2, 0.3, s01) * (1.0 if field_type == C.FIELD_COURT else 0.45) * height_noise)
	var kind := "fire_shot" if fire else "shot"
	var style := KickPresentation.kick_style(kind, false, placed, first_time, p.state == C.ST_HOLD)
	kick(p, Vector3(dir.x * speed, vy, dir.y * speed), kind, -1, false, style)
	_register_shot(p)


func _report_count(p: SimPlayer, key: String) -> void:
	pstats[p.index][key] += 1
	stats[p.team][key] += 1


func clear_rebound() -> void:
	rebound_team = -1
	rebound_touch = -1
	rebound_remaining = 0.0


func _released_shot_team() -> int:
	if ball.owner >= 0 or not shot_live or report_shot_touch != touch_id or report_shooter < 0 or report_shooter >= players.size() or ball.last_touch != report_shooter:
		return -1
	return (players[report_shooter] as SimPlayer).team


func _mark_rebound(team: int) -> void:
	if team not in [0, 1] or not OffensiveCombination.enabled(self) or ball.owner >= 0 or touch_id == _last_rebound_touch:
		return
	rebound_team = team
	rebound_touch = touch_id
	rebound_remaining = FinishingPlay.REBOUND_WINDOW
	_last_rebound_touch = touch_id


func rebound_active(team: int) -> bool:
	return OffensiveCombination.enabled(self) and team >= 0 and rebound_team == team and rebound_touch == touch_id and rebound_remaining > 0.0 and ball.owner < 0


func _update_rebound(dt: float) -> void:
	rebound_remaining = maxf(0.0, rebound_remaining - maxf(0.0, dt))
	if not rebound_active(rebound_team):
		clear_rebound()


func _report_shot(p: SimPlayer) -> void:
	_report_count(p, "released_shots")
	report_shooter = p.index
	report_shot_touch = touch_id


func _report_target(team: int) -> void:
	# Only a registered shot's uninterrupted touch can earn a target.
	# Consume the token so a save followed by a goal cannot count twice.
	if report_shooter < 0 or report_shot_touch != touch_id:
		return
	var shooter := players[report_shooter] as SimPlayer
	if shooter.team != team:
		return
	_report_count(shooter, "released_on_target")
	report_shooter = -1
	report_shot_touch = -1


func _report_pass(from: int) -> void:
	if from >= 0:
		_report_count(players[from] as SimPlayer, "completed_passes")


func _register_shot(p: SimPlayer) -> void:
	shot_id += 1
	shot_by = p.index
	shot_live = true
	stats[p.team]["shots"] += 1
	pstats[p.index]["shots"] += 1
	# The kick already carries its actual presentation subtype.


func ground_pass_speed(distance: float) -> float:
	if field_type == C.FIELD_STREET:
		return clampf(C.STREET_PASS_MIN + distance * 0.75, C.STREET_PASS_MIN, C.STREET_PASS_MAX)
	return clampf(C.PASS_MIN + distance * 0.75, C.PASS_MIN, C.PASS_MAX)


func controlled_pass_aim(from: Vector2, receiver_pos: Vector2, receiver_vel: Vector2, windup: float = 0.0) -> Vector2:
	# Estimate the arrival time using the actual pass speed and the surface
	# friction. A bounded lead avoids sending the ball far past the receiver
	# when auto-switch hands control to a human who may change direction.
	var aim := receiver_pos
	var max_lead := C.CONTROL_PASS_LEAD_STREET if field_type == C.FIELD_STREET else C.CONTROL_PASS_LEAD_COURT
	for i in 3:
		var distance := from.distance_to(aim)
		var speed := ground_pass_speed(distance)
		var decel := ball.roll_decel() + C.BALL_AIR_DRAG * speed
		var arrival_speed := sqrt(maxf(0.0, speed * speed - 2.0 * decel * distance))
		var travel := 2.0 * distance / maxf(speed + arrival_speed, 0.1)
		var lead_time := clampf(travel + maxf(windup, 0.0), 0.0, C.CONTROL_PASS_LEAD_TIME)
		aim = receiver_pos + (receiver_vel * lead_time * 0.85).limit_length(max_lead)
		aim.x = clampf(aim.x, -half_length() + 0.6, half_length() - 0.6)
		aim.y = clampf(aim.y, -half_width() + 0.6, half_width() - 0.6)
	return aim


func pass_aim(p: SimPlayer, q: SimPlayer, first_time: bool = false) -> Vector2:
	var from := ball_flat()
	var lead_t := from.distance_to(q.pos) / (12.0 if field_type == C.FIELD_STREET else 15.0)
	var aim := q.pos + q.vel * lead_t * 0.85
	if p.human >= 0 or (not humans.is_empty() and not practice):
		var windup := C.KICK_WINDUP if not first_time and ball.owner == p.index and p.state == C.ST_RUN else 0.0
		aim = controlled_pass_aim(from, q.pos, q.vel, windup)
		aim = OffensiveCombination.limit_receiver_lead(self, q, aim)
	aim.x = clampf(aim.x, -half_length() + 0.6, half_length() - 0.6)
	aim.y = clampf(aim.y, -half_width() + 0.6, half_width() - 0.6)
	return aim


func pass_to(p: SimPlayer, q: SimPlayer, first_time: bool = false) -> void:
	var from := ball_flat()
	var aim := pass_aim(p, q, first_time)
	var d := aim - from
	var dist := d.length()
	var speed := ground_pass_speed(dist)
	var sigma := lerpf(7.0, 1.4, C.stat01(p.data.stat("pas")))
	var lift := 0.4
	if field_type == C.FIELD_STREET:
		sigma *= 0.68
		lift = 0.14
	if first_time:
		sigma *= 1.2
	var dir := _noise_dir(d.normalized(), sigma)
	kick(p, Vector3(dir.x * speed, lift, dir.y * speed), "pass", q.index)
	pass_target = q.index
	pass_from = p.index
	pass_t = 3.0


func directed_lob(p: SimPlayer, receiver: SimPlayer, first_time: bool = false) -> void:
	var option := AerialPlay.cross_plan(self, p, receiver)
	if not option.is_empty():
		lob_to(p, option["spot"], receiver.index, true)
	else:
		var spot := receiver.pos + receiver.vel * 0.6
		if OffensiveCombination.enabled(self):
			var windup := C.KICK_WINDUP if not first_time and ball.owner == p.index and p.state == C.ST_RUN else 0.0
			spot = moving_lob_aim(receiver, windup)
		lob_to(p, spot, receiver.index)


func moving_lob_aim(receiver: SimPlayer, windup: float = 0.0) -> Vector2:
	var start := ball_flat()
	var aim := receiver.pos
	var limit := 2.2 if field_type == C.FIELD_STREET else 3.8
	# Use the same flight-time rule as lob_to and bound the lead at each pass.
	for i in 3:
		var t := clampf(start.distance_to(aim) / C.LOB_SPEED_H, 0.75, 1.6)
		aim = receiver.pos + (receiver.vel * (t * 0.80 + maxf(windup, 0.0))).limit_length(limit)
		aim = OffensiveCombination.limit_receiver_lead(self, receiver, aim)
		aim.x = clampf(aim.x, -half_length() + 1.0, half_length() - 1.0)
		aim.y = clampf(aim.y, -half_width() + 1.0, half_width() - 1.0)
	return aim


func is_cross_for(p: SimPlayer) -> bool:
	return phase == C.PH_PLAY and cross_touch >= 0 and cross_touch == touch_id and pass_t > 0.0 and verified_pass_from(p) >= 0


func lob_to(p: SimPlayer, at: Vector2, receiver: int, is_cross: bool = false, free_direction: bool = false) -> void:
	if not free_direction:
		at.x = clampf(at.x, -half_length() + 1.0, half_length() - 1.0)
		at.y = clampf(at.y, -half_width() + 1.0, half_width() - 1.0)
	var from := ball_flat()
	var d := at - from
	var dist := maxf(d.length(), 2.0)
	var t := clampf(dist / C.LOB_SPEED_H, 0.75, 1.6)
	var vh := dist / t * (1.0 + C.BALL_AIR_DRAG * t * 0.5)
	var arrival := AerialPlay.CROSS_ARRIVAL_Y if is_cross else C.LOB_ARRIVE_Y
	var vy := (arrival - kick_origin_height(p)) / t + 0.5 * C.GRAVITY * t
	var sigma := lerpf(8.0, 2.0, C.stat01(p.data.stat("pas")))
	var dir := _noise_dir(d.normalized(), sigma)
	vh *= 1.0 + rng.randfn(0.0, 0.05)
	kick(p, Vector3(dir.x * vh, vy, dir.y * vh), "lob", receiver, is_cross)
	if receiver >= 0:
		pass_target = receiver
		pass_from = p.index
		pass_t = t + 1.5


func flick_up(p: SimPlayer, dir: Vector2) -> void:
	## Pops the ball up in front of the carrier: sets up a volley or a bicycle kick.
	kick(p, C.v3(dir * 1.6 + p.vel * 0.5, 5.2), "flick")
	p.touch_cd = 0.2


func start_slide(p: SimPlayer, dir: Vector2) -> void:
	p.facing = dir.normalized() if dir.length() > 0.1 else p.facing
	p.set_state(C.ST_SLIDE, C.SLIDE_TIME)
	p.slide_done = false
	p.vel = p.facing * C.SLIDE_SPEED
	events.append({"type": "slide", "by": p.index, "position": C.v3(p.pos, 0.06)})


func _start_aerial_anim(p: SimPlayer, dir: Vector2) -> void:
	var g := manual_street_direction(p, dir) if field_type == C.FIELD_STREET and p.human >= 0 else goal_pos(p.team) - p.pos
	var kind := AER_VOLLEY
	if p.facing.dot(g.normalized()) < -0.2:
		kind = AER_BICYCLE
	if dir.length() > 0.1:
		p.facing = dir.normalized()
	p.set_state(C.ST_AERIAL, C.AERIAL_TIME, kind)


static func manual_street_direction(p: SimPlayer, hint: Vector2) -> Vector2:
	if hint.is_finite() and hint.length() > 0.2:
		return hint.normalized()
	if p.facing.is_finite() and p.facing.length_squared() > 0.01:
		return p.facing.normalized()
	return Vector2.RIGHT if p.team == 0 else Vector2.LEFT


static func human_pass_direction(p: SimPlayer, movement: Vector2) -> Vector2:
	# Keep the preview and the actual human input exactly on the same rule.
	return movement.normalized() if movement.length() > 0.2 else p.facing


func human_pass_preview() -> Dictionary:
	if phase != C.PH_PLAY or ball.owner < 0 or penalty_lock:
		return {}
	var carrier := players[ball.owner] as SimPlayer
	if not carrier.active or carrier.human < 0 or carrier.state != C.ST_RUN or carrier.charge_t >= 0.0:
		return {}
	var h := human_of(carrier.human)
	if h.is_empty():
		return {}
	var inp: InputFrame = h["input"]
	var direction := human_pass_direction(carrier, inp.move)
	var target := choose_pass_target(carrier, direction)
	if target < 0:
		return {}
	return {"from": carrier.index, "to": target}


func visible_pass_receiver() -> int:
	# A kick may have been interrupted, blocked or intercepted. Never display
	# a stale destination after another touch or after a stoppage.
	if phase != C.PH_PLAY:
		return -1
	var target := -1
	var source := -1
	if ball.owner >= 0:
		var p := players[ball.owner] as SimPlayer
		if p.index == visual_pending_kicker and p.state == C.ST_KICK and p.kick_t > 0.0 and p.pending_kind in ["pass", "lob"]:
			target = visual_pending_receiver
			source = p.index
	elif visual_pass_touch == touch_id and ball.last_touch == visual_pass_from and pass_t > 0.0 and not shot_live:
		target = visual_pass_target
		source = visual_pass_from
	if target < 0 or target >= players.size() or source < 0 or source >= players.size():
		return -1
	var receiver := players[target] as SimPlayer
	var passer := players[source] as SimPlayer
	if not receiver.can_act() or receiver.team != passer.team or not team_has_human(passer.team):
		return -1
	return target


func choose_pass_target(p: SimPlayer, dir: Vector2, prefer_forward: bool = false) -> int:
	var best := -1
	var best_s := -INF
	var dirx := attack_dir(p.team)
	var manual_street := field_type == C.FIELD_STREET and p.human >= 0
	for sq in team_players(p.team):
		var q := sq as SimPlayer
		if q.index == p.index:
			continue
		if (field_type == C.FIELD_STREET or not humans.is_empty() or p.human >= 0) and not q.can_act():
			continue
		var to := q.pos - p.pos
		var dist := to.length()
		if dist < (C.STREET_PASS_DISTANCE if field_type == C.FIELD_STREET else 2.0):
			continue
		var align := to.normalized().dot(dir.normalized()) if dir.length() > 0.1 else 0.0
		if dir.length() > 0.1 and align < (0.75 if manual_street else 0.2):
			continue
		if q.is_gk() and align < 0.85:
			continue
		var open_lane := _lane_open(p.pos, q.pos, p.team)
		var s := align * (6.0 if manual_street else 3.0) + open_lane * 0.45 - dist * 0.05
		if field_type == C.FIELD_STREET:
			s += open_lane * 0.35 - dist * 0.035
		if not manual_street:
			s += to.x * dirx * (0.08 if prefer_forward else 0.03)
		if s > best_s:
			best_s = s
			best = q.index
	return best


func _lane_open(a: Vector2, b: Vector2, team: int) -> float:
	## Distance (capped at 4) from the closest opponent to the segment a-b.
	var m := 4.0
	for so in team_players(1 - team):
		var o := so as SimPlayer
		var q := Geometry2D.get_closest_point_to_segment(o.pos, a, b)
		m = minf(m, q.distance_to(o.pos))
	return m


func lane_open(a: Vector2, b: Vector2, team: int) -> float:
	return _lane_open(a, b, team)


# ------------------------------------------------------------------ state machine / movement

func _update_state(p: SimPlayer, dt: float) -> void:
	match p.state:
		C.ST_SLIDE:
			p.state_t -= dt
			var k := clampf(p.state_t / C.SLIDE_TIME, 0.0, 1.0)
			p.vel = p.facing * C.SLIDE_SPEED * sqrt(k)
			if p.state_t <= 0.0:
				p.set_state(C.ST_RECOVER, C.SLIDE_RECOVER)
				p.vel *= 0.2
		C.ST_RECOVER, C.ST_DOWN, C.ST_STAGGER:
			p.state_t -= dt
			p.vel *= 0.85
			if p.state_t <= 0.0:
				p.set_state(C.ST_RUN, 0.0)
		C.ST_AERIAL:
			p.state_t -= dt
			p.vel *= 0.9
			if p.state_t <= 0.0:
				if p.anim == AER_BICYCLE:
					p.set_state(C.ST_DOWN, C.BICYCLE_LANDING_TIME, C.DOWN_BICYCLE)
				else:
					p.set_state(C.ST_RUN, 0.0)
		C.ST_DIVE:
			p.state_t -= dt
			p.vel *= 0.93
			if p.state_t <= 0.0:
				p.set_state(C.ST_RECOVER, C.GK_RECOVER_TIME, p.anim)
				p.vel = Vector2.ZERO
		C.ST_KICK:
			p.state_t -= dt
			p.vel *= 0.92
			if p.kick_t > 0.0:
				p.kick_t -= dt
				if KickPresentation.windup_finished(p.kick_t):
					if ball.owner == p.index:
						p.state_t = C.KICK_RECOVERY_TIME
						_release_kick(p, p.pending_v, p.pending_kind, p.anim)
					else:
						p.kick_t = 0.0      # robbed during the wind-up
			if p.state_t <= 0.0:
				p.set_state(C.ST_RUN, 0.0)
		C.ST_CELEBRATE:
			p.state_t -= dt


func _integrate_players(dt: float) -> void:
	for sp in players:
		var p := sp as SimPlayer
		if not p.active:
			continue
		var before := p.pos
		p.pos += p.vel * dt
		if p.state != C.ST_SLIDE and p.state != C.ST_DIVE:
			p.update_facing(dt)
		_clamp_player(p)
		if ball.owner == p.index and p.human >= 0 and p.state == C.ST_RUN and not p.blocking and p.skill_t <= 0.0 and not penalty_lock:
			p.dribble_phase = DribbleControl.advance_phase(p.dribble_phase, p.pos.distance_to(before), field_type)
	# separation
	for i in players.size():
		var a := players[i] as SimPlayer
		if not a.active:
			continue
		for j in range(i + 1, players.size()):
			var b := players[j] as SimPlayer
			if not b.active:
				continue
			var d := b.pos - a.pos
			var mind := C.PLAYER_R * 1.9
			var l2 := d.length_squared()
			if l2 < mind * mind and l2 > 0.000001:
				var l := sqrt(l2)
				var push := d / l * (mind - l) * 0.5
				a.pos -= push
				b.pos += push
	# Separation happens after the first clamp. It must not push an
	# athlete through a court board or a rounded corner.
	for obj in players:
		var p := obj as SimPlayer
		if p.active:
			_clamp_player(p)


func _clamp_player(p: SimPlayer) -> void:
	var r := C.PLAYER_R
	p.pos.x = clampf(p.pos.x, -half_length() + r, half_length() - r)
	p.pos.y = clampf(p.pos.y, -half_width() + r, half_width() - r)
	if field_type == C.FIELD_STREET:
		return
	if manual_drill_keeper(p):
		var g := own_goal(p.team)
		var dir := attack_dir(p.team)
		p.pos.x = g.x + dir * clampf((p.pos.x - g.x) * dir, r, C.BOX_DEPTH - r)
		p.pos.y = clampf(p.pos.y, -C.BOX_HW + r, C.BOX_HW - r)
	var cx := half_length() - C.CORNER_R
	var cz := half_width() - C.CORNER_R
	if absf(p.pos.x) > cx and absf(p.pos.y) > cz:
		var c := Vector2(signf(p.pos.x) * cx, signf(p.pos.y) * cz)
		var d := p.pos - c
		var lim := C.CORNER_R - r
		if d.length() > lim:
			p.pos = c + d.normalized() * lim


func is_shielding(p: SimPlayer) -> bool:
	return field_type == C.FIELD_STREET and street_combat and p.active and p.state == C.ST_RUN and p.blocking and ball.owner == p.index


func _street_dribble_target(p: SimPlayer) -> Vector2:
	var speed_ratio := clampf(p.vel.length() / maxf(p.max_speed(), 0.01), 0.0, 1.0)
	# A small alternating lateral foot touch, driven by simulation time, not frame rate.
	var foot := p.facing.orthogonal()
	var cadence := sin(time_played * TAU * (1.8 + speed_ratio * 0.8) + float(p.index) * 0.4)
	var normal_target := p.pos + p.facing * lerpf(C.STREET_DRIBBLE_CLOSE, C.STREET_DRIBBLE_RUN, speed_ratio)
	normal_target += foot * (C.STREET_DRIBBLE_LATERAL * cadence * speed_ratio)
	if not is_shielding(p):
		return normal_target
	# Keep the ball on the side farthest from the nearest opponent. Choose a legal
	# foot position instead of pushing it through the curb at a narrow corner.
	var threat: SimPlayer = null
	var nearest := C.STREET_SHIELD_THREAT
	var human_guard := p.human >= 0 and phase == C.PH_PLAY and not penalty_lock
	var nearby: Array[Vector2] = []
	for obj in team_players(1 - p.team):
		var rival := obj as SimPlayer
		if not rival.can_act():
			continue
		var distance := rival.pos.distance_to(p.pos)
		if human_guard and distance < C.STREET_SHIELD_THREAT:
			nearby.append(rival.pos)
		if distance < nearest:
			nearest = distance
			threat = rival
	if human_guard:
		return DribbleControl.shield_target(p, nearby, ball_flat(), Vector2(half_length() - C.BALL_R, half_width() - C.BALL_R))
	if threat == null:
		return p.pos + p.facing * C.STREET_SHIELD_OFFSET
	var away := (p.pos - threat.pos).normalized()
	if away.length_squared() < 0.001:
		away = p.facing
	var best := p.pos + p.facing * C.STREET_SHIELD_OFFSET
	var best_score := -INF
	for angle in [0.0, PI / 4.0, -PI / 4.0, PI / 2.0, -PI / 2.0, PI]:
		var direction := away.rotated(angle)
		var candidate := p.pos + direction * C.STREET_SHIELD_OFFSET
		if absf(candidate.x) > half_length() - C.BALL_R or absf(candidate.y) > half_width() - C.BALL_R:
			continue
		var score := candidate.distance_to(threat.pos) + 0.08 * direction.dot(p.facing)
		if score > best_score:
			best_score = score
			best = candidate
	return best


func _street_steal_multiplier(carrier: SimPlayer, challenger: SimPlayer, at: Vector2) -> float:
	# Protection depends on actual geometry: a defender reaching the exposed foot
	# still has a normal chance. No immunity and no random bonus while unshielded.
	var to_ball := at - carrier.pos
	var to_rival := challenger.pos - carrier.pos
	if to_ball.length_squared() < 0.01 or to_rival.length_squared() < 0.01:
		return 1.0
	if to_ball.normalized().dot(to_rival.normalized()) < -0.15:
		return C.STREET_SHIELD_STEAL_MUL if is_shielding(carrier) else C.STREET_BODY_STEAL_MUL
	return 1.0


func _court_control_target(p: SimPlayer) -> Vector2:
	# Preserve the centre mark while stationary, extend the running touch and
	# alternate feet only while moving. AI and dead-ball positioning stay unchanged.
	var ratio := clampf(p.vel.length() / maxf(p.max_speed(), 0.01), 0.0, 1.0)
	var cadence := sin(time_played * TAU * 2.2 + float(p.index) * 0.4)
	return p.pos + p.facing * lerpf(C.DRIBBLE_OFFSET, C.COURT_DRIBBLE_RUN, ratio) + p.facing.orthogonal() * (C.COURT_DRIBBLE_LATERAL * cadence * ratio)


static func controlled_ball_step(current: Vector2, target: Vector2, carrier: Vector2, velocity: Vector2, dt: float = C.TICK) -> Vector2:
	# Transport the existing touch with the runner before correcting towards
	# the next foot. This avoids a persistent trailing ball at running speed.
	# Bound the offset after sharp direction changes or possession transfers.
	var carried := current + velocity * maxf(dt, 0.0) * C.CONTROL_BALL_LEAD
	var next := carried.lerp(target, C.CONTROL_BALL_CORRECTION)
	return carrier + (next - carrier).limit_length(C.CONTROL_BALL_MAX_REACH)


func _pressure_foot_target(p: SimPlayer, ordinary: Vector2) -> Vector2:
	var desired := Vector2.ZERO
	if p.control_move.length_squared() >= 0.04:
		for obj in players:
			var rival := obj as SimPlayer
			if rival.team == p.team or p.pos.distance_squared_to(rival.pos) >= DribbleControl.PRESSURE_RANGE * DribbleControl.PRESSURE_RANGE:
				continue
			var bias := DribbleControl.pressure_offset(p, ordinary, rival)
			if bias.length_squared() > desired.length_squared():
				desired = bias
	p.pressure_bias = DribbleControl.pressure_step(p.pressure_bias, desired, C.TICK)
	return DribbleControl.pressure_target(p, ordinary)


func _keep_ball_with_owner() -> void:
	if ball.owner < 0:
		chest_control_owner = -1
		return
	var p := players[ball.owner] as SimPlayer
	var chest_control := chest_control_owner == p.index and phase == C.PH_PLAY and p.state == C.ST_RUN and p.skill_t <= 0.0 and not p.blocking
	if not chest_control:
		chest_control_owner = -1
	if p.state == C.ST_HOLD:
		var hp := p.pos + p.facing * 0.38
		ball.pos = Vector3(hp.x, 1.05, hp.y)
		ball.vel = Vector3.ZERO
		return
	var controlled_run := p.human >= 0 and phase == C.PH_PLAY and p.state == C.ST_RUN
	var footwork := controlled_run and p.skill_t <= 0.0 and not p.blocking and not penalty_lock
	var target := _street_dribble_target(p) if field_type == C.FIELD_STREET else p.pos + p.facing * C.DRIBBLE_OFFSET
	if controlled_run and field_type == C.FIELD_COURT:
		target = _court_control_target(p)
	if footwork:
		target = DribbleControl.target(p, field_type)
		if not chest_control:
			target = _pressure_foot_target(p, target)
		else:
			p.pressure_bias = Vector2.ZERO
	else:
		p.pressure_bias = Vector2.ZERO
	if p.skill_t > 0.0:
		# Directional techniques change the path of the close touch,
		# not the ownership or maximum reach of the ball.
		target = SkillTechnique.target(p)
	if chest_control:
		target = p.pos + p.facing * 0.43
	# Keep the court's original arcade roll-in rule. Street goals must
	# come from actual ball position and momentum, not a snap or boost.
	if field_type == C.FIELD_COURT and not chest_control and absf(target.x) > half_length() - 0.25 and absf(target.y) < C.goal_half_width(field_type) - 0.2:
		ball.owner = -1
		ball.vel = Vector3(p.vel.x * 1.2 + signf(target.x) * 2.0, 0.0, p.vel.y)
		p.touch_cd = 0.3
		return
	if field_type == C.FIELD_STREET and phase == C.PH_PLAY and p.state == C.ST_RUN and not is_shielding(p) and not chest_control:
		var end_sign := signf(target.x)
		var outward := p.vel.x * end_sign
		var at_mouth := absf(ball.pos.z) <= C.goal_half_width(field_type) - C.BALL_R and ball.pos.x * end_sign >= half_length() - C.BALL_R - 0.15
		var aiming_out := p.facing.x * end_sign > 0.25 and (p.human < 0 or p.control_move.x * end_sign > 0.2)
		if at_mouth and aiming_out and outward > 0.25 and absf(target.x) > half_length() - 0.25:
			ball.owner = -1
			ball.vel = C.v3(p.vel)
			ball.last_touch = p.index
			_invalidate_tackle_path()
			p.touch_cd = 0.3
			return
	target.x = clampf(target.x, -half_length() + C.BALL_R, half_length() - C.BALL_R)
	target.y = clampf(target.y, -half_width() + C.BALL_R, half_width() - C.BALL_R)
	# A manual shield uses the same bounded foot correction as ordinary
	# dribbling, including the around-the-body arc on large direction changes.
	# Keep AI guarding, special techniques, kick wind-up and set pieces intact.
	if controlled_run and is_shielding(p) and p.skill_t <= 0.0 and not penalty_lock:
		var next := controlled_ball_step(ball_flat(), target, p.pos, p.vel)
		next = DribbleControl.arc_follow(ball_flat(), target, p.pos, p.vel, next, C.TICK)
		ball.pos.x = clampf(next.x, -half_length() + C.BALL_R, half_length() - C.BALL_R)
		ball.pos.z = clampf(next.y, -half_width() + C.BALL_R, half_width() - C.BALL_R)
	elif (controlled_run and p.skill_t <= 0.0 and not is_shielding(p) and not penalty_lock) or chest_control:
		var next := controlled_ball_step(ball_flat(), target, p.pos, p.vel)
		if footwork and not chest_control:
			next = DribbleControl.arc_follow(ball_flat(), target, p.pos, p.vel, next, C.TICK)
		ball.pos.x = clampf(next.x, -half_length() + C.BALL_R, half_length() - C.BALL_R)
		ball.pos.z = clampf(next.y, -half_width() + C.BALL_R, half_width() - C.BALL_R)
	elif p.human >= 0 and p.skill_t > 0.0 and p.skill_dribble and p.skill_kind != SkillTechnique.LEGACY and not p.blocking and not penalty_lock:
		var next := controlled_ball_step(ball_flat(), target, p.pos, p.vel)
		next = DribbleControl.arc_follow(ball_flat(), target, p.pos, p.vel, next, C.TICK)
		ball.pos.x = clampf(next.x, -half_length() + C.BALL_R, half_length() - C.BALL_R)
		ball.pos.z = clampf(next.y, -half_width() + C.BALL_R, half_width() - C.BALL_R)
	else:
		ball.pos.x = lerpf(ball.pos.x, target.x, 0.55)
		ball.pos.z = lerpf(ball.pos.z, target.y, 0.55)
	if chest_control:
		ball.pos.y = DribbleControl.chest_height_step(ball.pos.y, C.TICK)
		if ball.pos.y <= C.BALL_R + 0.001:
			ball.pos.y = C.BALL_R
			chest_control_owner = -1
	else:
		ball.pos.y = C.BALL_R
	ball.vel = Vector3(p.vel.x, 0.0, p.vel.y)
	ball.spin += p.vel.length() * C.TICK / C.BALL_R


# ------------------------------------------------------------------ ball contests

func _assisted_receiver() -> SimPlayer:
	# Only a genuine live directed ground pass qualifies. No help for shots,
	# deflections, opponents, inactive athletes or a stale pass marker.
	if phase != C.PH_PLAY or shot_live or pass_t <= 0.0 or ball.owner >= 0 or ball.pos.y > C.CONTROL_MAX_Y:
		return null
	if pass_target < 0 or pass_target >= players.size() or pass_from < 0 or pass_from >= players.size():
		return null
	if visual_pass_touch != touch_id or visual_pass_target != pass_target or visual_pass_from != pass_from or ball.last_touch != pass_from:
		return null
	var p := players[pass_target] as SimPlayer
	var passer := players[pass_from] as SimPlayer
	if p.human < 0 or p.team != passer.team or not p.can_act() or not p.can_touch() or p.is_gk():
		return null
	if p.pos.distance_to(ball_flat()) >= C.CONTROL_DIST + C.CONTROL_PASS_RECEIVE_MARGIN:
		return null
	return p


func _acquire() -> void:
	if ball.owner >= 0:
		return
	var interactive := OffensiveCombination.enabled(self)
	var bf := ball_flat()
	var best: SimPlayer = null
	var bd := INF
	for sp in players:
		var p := sp as SimPlayer
		if not p.can_touch() or p.is_gk():
			continue
		if p.state == C.ST_SLIDE:
			continue
		var max_y := C.CONTROL_MAX_Y
		if p.index == pass_target and ball.vel.y < 0.0 and (not interactive or (not shot_live and pass_t > 0.0 and verified_pass_from(p) >= 0)):
			max_y = C.CHEST_MAX_Y        # the receiver of a lob takes it on the chest
		if ball.pos.y > max_y:
			continue
		var d := p.pos.distance_to(bf)
		if d >= C.CONTROL_DIST:
			continue
		var cost := d
		if interactive and not shot_live and ball.pos.y <= C.CONTROL_MAX_Y:
			cost = TackleContact.reception_cost(p, bf, Vector2(ball.vel.x, ball.vel.z))
		if cost < bd:
			bd = cost
			best = p
	if best == null:
		# Ordinary interception always takes precedence over the small assist.
		best = _assisted_receiver()
	if best == null:
		return
	var p := best
	var pass_author := verified_pass_from(p)
	# buffered first-time action
	_instant_kick = true
	var done := _first_time(p)
	_instant_kick = false
	if done:
		_report_pass(pass_author)
		return
	# An unusable one-touch command must not fire later on an unrelated
	# possession. The player can still trap or deflect the ball normally.
	if p.human >= 0:
		p.clear_buffer()
	var rel := (Vector2(ball.vel.x, ball.vel.z) - p.vel).length()
	var limit := 15.0 + p.data.stat("pas") * 0.4
	var verified := interactive and not shot_live and pass_t > 0.0 and pass_author >= 0
	var chest := verified and ball.pos.y > C.CONTROL_MAX_Y
	if chest:
		var contact := bf - p.pos
		var front := p.facing.dot(contact.normalized()) if contact.length() > 0.05 else p.facing.dot(-Vector2(ball.vel.x, ball.vel.z).normalized())
		rel = Vector2(rel, ball.vel.y).length()
		limit = DribbleControl.chest_control_limit(limit, front)
	if rel < limit:
		var height := ball.pos.y
		var side := p.facing.orthogonal().dot(bf - p.pos)
		var completed_pass_team := p.team if pass_author >= 0 else -1
		_gain(p)
		if chest:
			chest_control_owner = p.index
		elif verified:
			p.dribble_phase = DribbleControl.reception_phase(side)
		# Record the actual contact for presentation; never credit a deflection.
		events.append({"type": "receive", "by": p.index, "height": height, "speed": rel, "side": side, "chest": chest, "completed_pass_team": completed_pass_team, "position": C.v3(bf, height)})
	else:
		# too hot to trap: bounces off the player
		var n := (bf - p.pos).normalized()
		var v := Vector2(ball.vel.x, ball.vel.z)
		var vn := v.dot(n)
		if vn < 0.0:
			v -= n * vn * 1.4
		v *= 0.55
		ball.vel = Vector3(v.x, absf(ball.vel.y) * 0.3 + 1.0, v.y)
		ball.last_touch = p.index
		if interactive:
			_invalidate_tackle_path()
		else:
			touch_id += 1
		p.touch_cd = 0.2
		shot_live = false
		events.append({"type": "deflect", "by": p.index})


func _first_time(p: SimPlayer) -> bool:
	## Buffered first-time action (pressed before the ball arrived). Returns true if used.
	if not p.buffer_valid(touch_id, ball.owner) or p.buf_possession:
		p.clear_buffer()
		return false
	if p.buf_action == C.ACT_SHOOT:
		var aim := 999.0
		if p.human < 0 and rebound_active(p.team):
			aim = float(FinishingPlay.option_at(self, p, ball_flat())["aim"])
		ball.owner = p.index
		shoot(p, p.buf_dir, 0.75, aim, true)
		return true
	if p.buf_action == C.ACT_PASS:
		var t := choose_pass_target(p, p.buf_dir)
		if t >= 0:
			ball.owner = p.index
			pass_to(p, players[t], true)
			return true
		if field_type == C.FIELD_STREET and p.human >= 0:
			ball.owner = p.index
			_free_street_pass(p, p.buf_dir)
			return true
	if p.buf_action == C.ACT_LOB:
		var lt := choose_pass_target(p, p.buf_dir, true)
		ball.owner = p.index
		if lt >= 0:
			if OffensiveCombination.enabled(self):
				directed_lob(p, players[lt] as SimPlayer, true)
			else:
				lob_to(p, (players[lt] as SimPlayer).pos, lt)
		elif field_type == C.FIELD_STREET and p.human >= 0:
			_free_street_pass(p, p.buf_dir, true)
		else:
			lob_to(p, p.pos + p.buf_dir.normalized() * 14.0, -1)
		return true
	return false


func verified_pass_from(p: SimPlayer) -> int:
	if ball.owner >= 0 or pass_target != p.index or visual_pass_target != p.index or visual_pass_touch != touch_id:
		return -1
	if visual_pass_from < 0 or visual_pass_from >= players.size() or visual_pass_from == p.index or ball.last_touch != visual_pass_from:
		return -1
	var passer := players[visual_pass_from] as SimPlayer
	return passer.index if passer.team == p.team else -1


func _gain(p: SimPlayer) -> void:
	clear_rebound()
	chest_control_owner = -1
	var prev := possession_team()
	if ball.owner >= 0 and ball.owner != p.index:
		var former := players[ball.owner] as SimPlayer
		former.pressure_bias = Vector2.ZERO
		if former.human >= 0 and former.skill_dribble:
			former.cancel_skill()
	var completed_from := verified_pass_from(p)
	_report_pass(completed_from)
	if street_combat and completed_from >= 0:
		var passer := players[completed_from] as SimPlayer
		passer.gain_power(C.POWER_PASS_GAIN)
		p.gain_power(C.POWER_PASS_GAIN * 0.5)
	ball.owner = p.index
	p.dribble_phase = 0.0
	p.pressure_bias = Vector2.ZERO
	if ball.last_touch >= 0 and (players[ball.last_touch] as SimPlayer).team != p.team:
		pass_from = -1
	ball.last_touch = p.index
	ball.vel = Vector3.ZERO
	p.steal_guard = 0.35
	shot_live = false
	if pass_target == p.index:
		pass_target = -1
	if not humans.is_empty() and not practice:
		_attack_pass_received(p, completed_from)
	if prev != p.team:
		events.append({"type": "control", "by": p.index, "team": p.team})


func _shot_blocks(previous: Array[Vector2], prior_ball: Vector3) -> void:
	# Fast ordinary shots may strike a standing opponent before reaching
	# the keeper. Never infer a block from a pass, a power shot or a teleport.
	if not OffensiveCombination.enabled(self) or ball.owner >= 0 or not shot_live or replay_fire_touch == touch_id:
		return
	if report_shot_touch != touch_id or report_shooter < 0 or report_shooter >= players.size() or ball.last_touch != report_shooter:
		return
	if previous.size() != players.size() or ball.ground_speed() < TackleContact.BLOCK_MIN_SPEED:
		return
	if prior_ball.distance_to(ball.pos) > TackleContact.MAX_CONTINUOUS_DISTANCE:
		return
	var shooter := players[report_shooter] as SimPlayer
	var before := Vector2(prior_ball.x, prior_ball.z)
	var after := ball_flat()
	var best: SimPlayer = null
	var best_t := INF
	for obj in team_players(1 - shooter.team, true):
		var p := obj as SimPlayer
		if p.state != C.ST_RUN or not p.can_touch():
			continue
		var old := TackleContact.continuous(previous[p.index], p.pos)
		var contact := TackleContact.shot_contact(prior_ball, ball.pos, old, p.pos)
		if contact >= 0.0 and contact < best_t:
			best_t = contact
			best = p
	if best == null:
		return
	var hit := prior_ball.lerp(ball.pos, best_t)
	var centre := TackleContact.continuous(previous[best.index], best.pos).lerp(best.pos, best_t)
	var incoming := Vector2(ball.vel.x, ball.vel.z)
	var normal := Vector2(hit.x, hit.z) - centre
	var outgoing := TackleContact.block_velocity(incoming, normal)
	# Keep the rebound free for either team. A block is neither a tackle
	# nor a completed save, and cannot trigger a fake pass/shot statistic.
	ball.pos = hit
	ball.vel = Vector3(outgoing.x, clampf(absf(ball.vel.y) * 0.28 + 0.8, 0.8, 3.2), outgoing.y)
	ball.last_touch = best.index
	best.touch_cd = maxf(best.touch_cd, 0.20)
	_invalidate_tackle_path()
	_mark_rebound(shooter.team)
	_report_count(best, "shot_blocks")
	events.append({"type": "shot_block", "by": best.index, "from": shooter.index, "attacking_team": shooter.team, "position": hit, "speed": incoming.length(), "touch_id": touch_id})


func _steals(dt: float) -> void:
	if ball.owner < 0:
		return
	var c := players[ball.owner] as SimPlayer
	if c.state == C.ST_HOLD or c.steal_guard > 0.0:
		return
	var bf := ball_flat()
	var interactive := not humans.is_empty()
	var candidates: Array[SimPlayer] = []
	for so in players:
		var o := so as SimPlayer
		if o.team == c.team or not o.can_act() or o.is_gk() or o.touch_cd > 0.0:
			continue
		if o.pos.distance_to(bf) > C.STEAL_DIST:
			continue
		candidates.append(o)
	if interactive and candidates.size() > 1:
		# Test the best exposed-foot opportunity first, not array order.
		candidates.sort_custom(func(a, b):
			var left := TackleContact.standing_quality(a, c, bf)
			var right := TackleContact.standing_quality(b, c, bf)
			if field_type == C.FIELD_STREET:
				left *= _street_steal_multiplier(c, a, bf)
				right *= _street_steal_multiplier(c, b, bf)
			return a.index < b.index if is_equal_approx(left, right) else left > right)
	for o in candidates:
		var mult: float = 1.0 if o.human >= 0 else float(level(o.team)["steal"])
		var att := float(o.data.stat("tkl")) + 5.0
		var dfn := float(c.data.stat("pas") + c.data.stat("spd")) * 0.5 + 5.0
		var rate := C.STEAL_RATE * mult * att / dfn
		if field_type == C.FIELD_STREET:
			rate *= _street_steal_multiplier(c, o, bf)
		if interactive:
			rate *= TackleContact.standing_quality(o, c, bf)
		if c.skill_t > 0.0:
			rate *= C.SKILL_STEAL_MUL
		if rng.randf() < 1.0 - exp(-rate * dt):
			c.touch_cd = 0.4
			_gain(o)
			_invalidate_tackle_path()
			o.steal_guard = 0.5
			_credit_tackle(o)
			events.append({"type": "tackle", "by": o.index, "victim": c.index,
				"slide": false, "won_ball": true, "position": C.v3(bf, ball.pos.y)})
			return


# ------------------------------------------------------------------ street combat

func power_status(p: SimPlayer) -> String:
	if not street_combat:
		return "disabled"
	if p.power_t > 0.0:
		return "active"
	if p.power_cd > 0.0:
		return "cooldown"
	if phase != C.PH_PLAY or penalty_lock or not p.active or p.state != C.ST_RUN:
		return "state"
	if p.blocking:
		return "guard"
	if p.power_energy < C.POWER_COST:
		return "energy"
	if p.power_kind == C.POWER_FIRE and ball.owner != p.index:
		return "ball"
	return "ready"


func try_power(p: SimPlayer, aim: Vector2 = Vector2.ZERO, aim_z: float = 999.0) -> bool:
	if power_status(p) != "ready":
		return false
	p.power_energy -= C.POWER_COST
	p.power_cd = C.POWER_CD
	match p.power_kind:
		C.POWER_STRENGTH:
			p.power_t = C.STREET_POWER_STRENGTH_TIME if field_type == C.FIELD_STREET else C.POWER_STRENGTH_TIME
		C.POWER_SPEED:
			p.power_t = C.STREET_POWER_SPEED_TIME if field_type == C.FIELD_STREET else C.POWER_SPEED_TIME
		C.POWER_FIRE:
			p.charge_t = -1.0
			shoot(p, aim, 1.0, aim_z, false, true)
	_report_count(p, "powers")
	events.append({"type": "power_activate", "by": p.index, "team": p.team, "power_kind": p.power_kind, "position": C.v3(p.pos, 0.12)})
	return true


func try_skill(p: SimPlayer, movement: Vector2) -> bool:
	if not street_combat or phase != C.PH_PLAY or penalty_lock:
		return false
	if not p.active or p.is_gk() or p.state != C.ST_RUN or p.blocking or p.charge_t >= 0.0:
		return false
	if p.skill_cd > 0.0 or p.resistance < C.SKILL_COST:
		return false
	var direction := movement.normalized() if movement.length() > 0.2 else p.facing
	if direction.length_squared() < 0.01:
		return false
	# Don't spend the resource on a dash that would immediately hit a wall.
	var ahead := p.pos + direction * 0.65
	if absf(ahead.x) > half_length() - C.PLAYER_R or absf(ahead.y) > half_width() - C.PLAYER_R:
		return false
	p.skill_cd = C.SKILL_COOLDOWN
	p.skill_t = C.SKILL_TIME
	p.skill_dir = direction
	p.skill_origin = p.facing
	var has_ball := ball.owner == p.index
	p.skill_kind = SkillTechnique.choose(p.facing, movement, has_ball, p.human >= 0)
	p.skill_side = SkillTechnique.side_for(p.facing, direction, p.slot)
	p.skill_dribble = has_ball
	p.resistance -= C.SKILL_COST
	p.combat_regen_t = C.COMBAT_REGEN_DELAY
	p.facing = direction
	var speed := C.STREET_SKILL_SPEED_MUL if field_type == C.FIELD_STREET else C.SKILL_SPEED_MUL
	p.vel = direction * p.max_speed() * speed * (C.CARRY_SPEED_MUL if has_ball else 1.0) * SkillTechnique.speed_factor(p.skill_kind, p.skill_t)
	_report_count(p, "skills")
	events.append({"type": "skill", "by": p.index, "team": p.team, "dribble": has_ball, "side": p.skill_side, "technique": p.skill_kind, "position": C.v3(p.pos, 0.06), "velocity": C.v3(p.vel)})
	return true


func try_combat_attack(attacker: SimPlayer, preferred_target: int = -1) -> bool:
	if not street_combat or phase != C.PH_PLAY or penalty_lock:
		return false
	if not attacker.active or attacker.state != C.ST_RUN or attacker.blocking:
		return false
	if attacker.combat_cd > 0.0 or attacker.resistance < C.COMBAT_COST:
		return false
	attacker.cancel_skill()
	attacker.combat_cd = C.COMBAT_COOLDOWN
	attacker.resistance -= C.COMBAT_COST
	attacker.combat_regen_t = C.COMBAT_REGEN_DELAY
	var target: SimPlayer = null
	var best := C.COMBAT_REACH
	for obj in players:
		var victim := obj as SimPlayer
		if preferred_target >= 0 and victim.index != preferred_target:
			continue
		if victim.team == attacker.team or victim.combat_protected():
			continue
		var delta := victim.pos - attacker.pos
		var dist := delta.length()
		if dist > best or (dist > 0.001 and attacker.facing.dot(delta / dist) < 0.25):
			continue
		target = victim
		best = dist
	events.append({"type": "combat_attack", "by": attacker.index, "contact": target != null, "position": C.v3(attacker.pos, 0.94)})
	if target == null:
		return true
	var guarded := target.blocking and target.facing.dot((attacker.pos - target.pos).normalized()) > 0.0
	var damage := C.COMBAT_HIT * (C.COMBAT_BLOCK_MUL if guarded else 1.0)
	var empowered := attacker.power_kind == C.POWER_STRENGTH and attacker.power_t > 0.0
	if empowered:
		damage *= attacker.strength_multiplier()
	target.resistance = maxf(0.0, target.resistance - damage)
	target.combat_regen_t = C.COMBAT_REGEN_DELAY
	_report_count(attacker, "combat_hits")
	if guarded:
		_report_count(target, "guards")
	events.append({"type": "combat_hit", "by": attacker.index, "victim": target.index, "blocked": guarded, "damage": damage, "empowered": empowered, "position": C.v3(target.pos, 0.94), "velocity": C.v3(target.pos - attacker.pos)})
	if target.resistance <= 0.0:
		target.knock_down()
		target.combat_guard_t = C.COMBAT_GRACE
		target.resistance = C.COMBAT_MAX * 0.35
		target.vel = (target.pos - attacker.pos).normalized() * C.COMBAT_KNOCKBACK
		if ball.owner == target.index:
			ball.owner = -1
			ball.vel = C.v3(attacker.facing * 4.0, 0.8)
			touch_id += 1
			target.touch_cd = C.TOUCH_COOLDOWN
			pass_target = -1
			pass_from = -1
			shot_live = false
		events.append({"type": "combat_down", "by": attacker.index, "victim": target.index, "position": C.v3(target.pos, 0.35)})
	elif not guarded:
		var winding := ball.owner == target.index and target.state == C.ST_KICK and target.kick_t > 0.0
		var charging := ball.owner == target.index and target.charge_t >= 0.0
		var cancelled_special := winding and target.pending_kind == "fire_shot"
		if target.stagger_from_hit(target.pos - attacker.pos, empowered):
			if winding or charging:
				# The ball remains at the player's feet, but no delayed kick survives.
				shot_live = false
				pass_from = -1
				pass_target = -1
			events.append({"type": "combat_stagger", "by": attacker.index, "victim": target.index, "interrupted": winding or charging, "special": cancelled_special})
	return true


func _invalidate_tackle_path() -> void:
	clear_rebound()
	chest_control_owner = -1
	pending_cross = false
	cross_touch = -1
	clear_attack_combination()
	# A tackle is a new contact. Do not keep the previous pass's receiver,
	# fire-shot token or shot attribution after the ball changes hands.
	touch_id += 1
	pass_from = -1
	pass_target = -1
	pass_t = 0.0
	visual_pass_from = -1
	visual_pass_target = -1
	visual_pass_touch = -1
	visual_pending_kicker = -1
	visual_pending_receiver = -1
	report_shooter = -1
	report_shot_touch = -1
	shot_live = false


func _credit_tackle(p: SimPlayer) -> void:
	stats[p.team]["tackles"] += 1
	pstats[p.index]["tackles"] += 1
	if street_combat:
		p.gain_power(C.POWER_TACKLE_GAIN)


func _slide_protected(p: SimPlayer) -> bool:
	return not p.active or p.state == C.ST_DOWN or p.state == C.ST_HOLD or (street_combat and p.combat_protected())


func _slides(previous: Array[Vector2] = [], prior_ball: Vector3 = Vector3.ZERO) -> void:
	var interactive := not humans.is_empty()
	var sampled := interactive and previous.size() == players.size()
	for sp in players:
		var p := sp as SimPlayer
		if not p.active or p.state != C.ST_SLIDE or p.slide_done:
			continue
		var hp := p.pos + p.facing * TackleContact.FOOT_OFFSET
		var foot_before := TackleContact.continuous(previous[p.index] + p.facing * TackleContact.FOOT_OFFSET, hp) if sampled else hp
		var bf := ball_flat()
		var bf_before := TackleContact.continuous(Vector2(prior_ball.x, prior_ball.z), bf) if sampled else bf
		var owner_team := possession_team()
		var owner: SimPlayer = players[ball.owner] as SimPlayer if ball.owner >= 0 else null
		var ball_time := -1.0
		if ball.pos.y < TackleContact.MAX_BALL_HEIGHT and owner_team != p.team:
			ball_time = TackleContact.first_contact(foot_before, hp, bf_before, bf, C.SLIDE_REACH)
			if ball_time >= 0.0 and owner != null and _slide_protected(owner):
				p.slide_done = true
				continue
		var body: SimPlayer = null
		var body_time := -1.0
		var owner_body_time := -1.0
		for so in players:
			var o := so as SimPlayer
			if o.team == p.team or _slide_protected(o):
				continue
			var old := TackleContact.continuous(previous[o.index], o.pos) if sampled else o.pos
			var contact := TackleContact.first_contact(foot_before, hp, old, o.pos, TackleContact.BODY_REACH)
			if contact < 0.0:
				continue
			if o == owner:
				owner_body_time = contact
			if body == null or contact < body_time:
				body = o
				body_time = contact
		var clean := ball_time >= 0.0 and (not interactive or TackleContact.ball_first(ball_time, body_time, body == owner))
		if clean:
			p.slide_done = true
			if owner != null:
				var behind := TackleContact.behind(p, owner)
				# Preserve the existing foul/card rules for a tackle from
				# behind. A real ball-only contact otherwise avoids a fall.
				if fouls_on and behind:
					owner.knock_down()
					_foul(p, owner, true)
					return
				if not interactive or owner_body_time >= 0.0:
					owner.knock_down()
				elif owner.skill_dribble:
					owner.cancel_skill()
				if interactive:
					owner.touch_cd = maxf(owner.touch_cd, 0.4)
				_credit_tackle(p)
			var dir := p.facing.rotated(rng.randf_range(-0.45, 0.45))
			var spd := 7.0 + p.data.stat("tkl") * 0.25
			var contact_at := bf_before.lerp(bf, ball_time)
			ball.owner = -1
			ball.vel = Vector3(dir.x * spd, 1.2, dir.y * spd)
			ball.last_touch = p.index
			_invalidate_tackle_path()
			if interactive:
				p.touch_cd = maxf(p.touch_cd, 0.18)
			events.append({"type": "tackle", "by": p.index, "slide": true,
				"won_ball": owner != null, "position": C.v3(contact_at, ball.pos.y)})
			# Later slides must sample the new touch at its actual position.
			prior_ball = ball.pos
			continue
		if body == null:
			continue
		# Body-first contact is not a successful steal. Street mode keeps
		# its original no-whistle rules, but never awards a fake tackle.
		body.knock_down()
		p.slide_done = true
		events.append({"type": "trip", "by": p.index, "victim": body.index,
			"position": C.v3(body.pos, 0.35)})
		if fouls_on:
			_foul(p, body, TackleContact.behind(p, body))
			return
		if ball.owner == body.index:
			ball.owner = -1
			ball.vel = C.v3(p.facing * 4.0, 1.0)
			# The defender hit the athlete, not the ball; preserve the
			# actual last toucher but invalidate the previous trajectory.
			_invalidate_tackle_path()
			prior_ball = ball.pos


# ------------------------------------------------------------------ fouls and set pieces

func _foul(offender: SimPlayer, victim: SimPlayer, from_behind: bool) -> void:
	var team := victim.team
	var spot := ball_flat() if ball.owner == victim.index else victim.pos
	stats[offender.team]["fouls"] += 1
	pstats[offender.index]["fouls"] += 1
	var card := ""
	if from_behind and rng.randf() < 0.65:
		card = "yellow"
		# denying a clear run on goal: nobody but the keeper between victim and goal
		var g := goal_pos(team)
		if ball.owner == victim.index and victim.pos.distance_to(g) < 16.0:
			var covered := false
			for so in team_players(offender.team, true):
				var d := so as SimPlayer
				if d.index != offender.index and absf(d.pos.x - g.x) < absf(victim.pos.x - g.x):
					covered = true
			if not covered:
				card = "red"
	if card == "yellow":
		cards[offender.index] = int(cards.get(offender.index, 0)) + 1
		stats[offender.team]["yellow"] += 1
		pstats[offender.index]["yellow"] += 1
		if cards[offender.index] >= 2:
			card = "second_yellow"
	var og := own_goal(offender.team)
	var penalty := absf(spot.x - og.x) < C.BOX_DEPTH and absf(spot.y) < C.BOX_HW
	events.append({"type": "foul", "by": offender.index, "victim": victim.index, "card": card, "penalty": penalty})
	if card == "red" or card == "second_yellow":
		stats[offender.team]["red"] += 1
		pstats[offender.index]["red"] += 1
		_send_off(offender)
	start_setpiece(team, spot, penalty)


func _send_off(p: SimPlayer) -> void:
	p.active = false
	p.pos = Vector2(p.pos.x, half_width() + 6.0)
	p.vel = Vector2.ZERO
	if ball.owner == p.index:
		ball.owner = -1
	for h in humans:
		if h["player"] == p.index:
			p.human = -1
			h["player"] = -1
			var q := _nearest_free_outfield(h["team"], ball_flat())
			if q != null:
				_give_control(h, q)


func _start_street_restart() -> void:
	report_shooter = -1
	report_shot_touch = -1
	# Classify the first crossed boundary before reset() clears the ball metadata.
	var crossing := ball_flat()
	var axis := ball.exit_axis
	var last_team := -1
	if ball.last_touch >= 0 and ball.last_touch < players.size():
		last_team = (players[ball.last_touch] as SimPlayer).team
	var side := signf(crossing.y) if absf(crossing.y) > 0.001 else 1.0
	var end_side := signf(crossing.x) if absf(crossing.x) > 0.001 else 1.0
	var kind := C.RESTART_SIDE
	var team := 0 if last_team < 0 else 1 - last_team
	var spot := Vector2(clampf(crossing.x, -half_length() + 1.2, half_length() - 1.2), side * (half_width() - C.STREET_RESTART_INSET))
	var facing := Vector2(attack_dir(team) * 0.35, -side).normalized()
	if axis == C.EXIT_END:
		var defender := 1 if end_side > 0.0 else 0
		if last_team == defender and not practice:
			kind = C.RESTART_CORNER
			team = 1 - defender
			spot = Vector2(end_side * (half_length() - C.STREET_RESTART_INSET), side * (half_width() - C.STREET_RESTART_INSET))
			facing = Vector2(-end_side, -side).normalized()
		else:
			kind = C.RESTART_CLEARANCE
			team = defender
			spot = Vector2(end_side * (half_length() - 2.4), clampf(crossing.y, -1.0, 1.0))
			facing = Vector2(attack_dir(team), 0.0)
	if practice:
		team = 0
		if kind == C.RESTART_CLEARANCE:
			# Solo practice always returns possession safely to the practicing team.
			spot = Vector2(own_goal(0).x + 2.4, 0.0)
			facing = Vector2.RIGHT
		elif kind == C.RESTART_SIDE:
			facing = Vector2(0.35, -side).normalized()
	_start_street_setpiece(team, spot, facing, kind, crossing)


func _start_street_setpiece(team: int, spot: Vector2, facing: Vector2, kind: int, crossing: Vector2) -> void:
	if DefensiveTransition.enabled(self):
		reset_transition(team)
	phase = C.PH_SETPIECE
	phase_t = C.FIELD_RESTART_DELAY
	sp_team = team
	sp_penalty = false
	penalty_lock = false
	sp_street_kind = kind
	sp_street_spot = spot
	street_support_targets.clear()
	street_support_anchor = -1
	street_support_refresh = 0.0
	pass_target = -1
	pass_from = -1
	shot_live = false
	ball.reset(spot)
	var taker := _nearest_free_outfield_any(team, spot)
	sp_taker = taker.index if taker != null else -1
	for obj in players:
		var p := obj as SimPlayer
		if not p.active:
			continue
		p.vel = Vector2.ZERO
		p.clear_buffer()
		p.charge_t = -1.0
		p.blocking = false
		if p.state != C.ST_DOWN or p == taker:
			p.set_state(C.ST_RUN, 0.0)
		if p == taker:
			p.pos = spot - facing * C.DRIBBLE_OFFSET
			_clamp_player(p)
			p.facing = facing
			p.steal_guard = 1.2
			p.combat_guard_t = maxf(p.combat_guard_t, C.COMBAT_HIT_GRACE)
			p.think_t = 0.5
		elif p.team != team:
			p.pos = _street_restart_space(p.pos, spot)
	if taker != null:
		ball.owner = taker.index
		ball.last_touch = taker.index
		_assign_restart_controller(taker)
	events.append({"type": "street_restart", "team": team, "kind": kind, "spot": spot, "crossing": crossing})


func _street_restart_space(at: Vector2, spot: Vector2) -> Vector2:
	if at.distance_to(spot) >= C.STREET_RESTART_CLEARANCE:
		return at
	# Find the nearest legal location outside the restart radius, including at corners.
	var best := at
	var best_cost := INF
	for i in 24:
		var direction := Vector2.from_angle(TAU * float(i) / 24.0)
		var candidate := spot + direction * (C.STREET_RESTART_CLEARANCE + 0.05)
		candidate.x = clampf(candidate.x, -half_length() + C.PLAYER_R, half_length() - C.PLAYER_R)
		candidate.y = clampf(candidate.y, -half_width() + C.PLAYER_R, half_width() - C.PLAYER_R)
		if candidate.distance_to(spot) < C.STREET_RESTART_CLEARANCE - 0.001:
			continue
		var cost := at.distance_squared_to(candidate)
		if cost < best_cost:
			best_cost = cost
			best = candidate
	return best


func start_setpiece(team: int, spot: Vector2, penalty: bool) -> void:
	if DefensiveTransition.enabled(self):
		reset_transition(team)
	sp_street_kind = C.RESTART_NONE
	phase = C.PH_SETPIECE
	phase_t = C.SETPIECE_DELAY + (0.6 if penalty else 0.0)
	sp_team = team
	sp_penalty = penalty
	pass_target = -1
	pass_from = -1
	shot_live = false
	var dirx := attack_dir(team)
	if penalty:
		spot = Vector2(dirx * (half_length() - C.PENALTY_SPOT), 0.0)
	spot.x = clampf(spot.x, -half_length() + 1.0, half_length() - 1.0)
	spot.y = clampf(spot.y, -half_width() + 1.0, half_width() - 1.0)
	ball.reset(spot)
	var to_goal := (goal_pos(team) - spot).normalized()
	var taker := _nearest_free_outfield_any(team, spot)
	sp_taker = taker.index if taker else -1
	var box_x := dirx * (half_length() - C.BOX_DEPTH - 1.0)
	for so in players:
		var p := so as SimPlayer
		if not p.active:
			continue
		p.vel = Vector2.ZERO
		p.clear_buffer()
		p.charge_t = -1.0
		if p.state != C.ST_DOWN:
			p.set_state(C.ST_RUN, 0.0)
		if p == taker:
			p.pos = spot - to_goal * C.DRIBBLE_OFFSET
			p.facing = to_goal
			p.steal_guard = 1.2
			p.think_t = 0.5
			p.set_state(C.ST_RUN, 0.0)
			continue
		if penalty:
			if p.is_gk() and p.team != team:
				p.pos = own_goal(p.team) + Vector2(attack_dir(p.team) * 0.3, 0)
				p.facing = Vector2(attack_dir(p.team), 0)
				continue
			if absf(p.pos.x) > absf(box_x) and signf(p.pos.x) == signf(dirx) and absf(p.pos.y) < C.BOX_HW + 0.5:
				p.pos.x = box_x
		elif p.team != team and p.pos.distance_to(spot) < C.WALL_DIST:
			var away := (p.pos - spot)
			if away.length() < 0.1:
				away = -to_goal
			p.pos = spot + away.normalized() * C.WALL_DIST
			_clamp_player(p)
	if taker:
		ball.owner = taker.index
		ball.last_touch = taker.index
		_assign_restart_controller(taker)
	events.append({"type": "setpiece", "team": team, "penalty": penalty})


func _assign_restart_controller(taker: SimPlayer) -> void:
	# A teammate already controlling the taker keeps that assignment.
	if taker.human >= 0:
		return
	for h in humans:
		if int(h["team"]) == taker.team:
			_give_control(h, taker)
			return


func _nearest_free_outfield_any(team: int, at: Vector2) -> SimPlayer:
	var best: SimPlayer = null
	var bd := INF
	for sp in team_players(team, true):
		var p := sp as SimPlayer
		if p.state == C.ST_DOWN:
			continue
		var d := p.pos.distance_squared_to(at)
		if d < bd:
			bd = d
			best = p
	if best == null:
		var all := team_players(team, true)
		if not all.is_empty():
			best = all[0]
	return best


func _aerials() -> void:
	if ball.owner >= 0:
		return
	var bf := ball_flat()
	var interactive := AerialPlay.interactive(self)
	var selected := AerialPlay.choose_contact(self) if interactive else -1
	if interactive and selected < 0:
		return
	for sp in players:
		var p := sp as SimPlayer
		if interactive and p.index != selected:
			continue
		if p.buf_action != C.ACT_AERIAL or not p.buffer_valid(touch_id, ball.owner) or p.buf_possession or not p.can_act() or p.touch_cd > 0.0:
			continue
		if ball.pos.y < C.AERIAL_MIN_Y or ball.pos.y > C.AERIAL_MAX_Y:
			continue
		if p.pos.distance_to(bf) > C.AERIAL_REACH:
			continue
		var g := goal_pos(p.team)
		var to_goal := (g - p.pos).normalized()
		var manual := field_type == C.FIELD_STREET and p.human >= 0
		var contact_dir := manual_street_direction(p, p.buf_dir) if manual else to_goal
		var kind := AER_VOLLEY
		if ball.pos.y >= C.HEADER_MIN_Y and p.facing.dot(to_goal) > -0.3:
			kind = AER_HEADER
		elif p.facing.dot(to_goal) < 0.15:
			kind = AER_BICYCLE
		if interactive:
			kind = AerialPlay.contact_kind(self, p, ball.pos.y, p.buf_dir)
		var s01 := C.stat01(p.data.stat("sht"))
		var speed: float
		var vy: float
		var d := contact_dir * 8.0
		if not manual:
			var aim_z := clampf(p.buf_dir.y, -1.0, 1.0) * (C.goal_half_width(field_type) - 0.4) if absf(p.buf_dir.y) > 0.3 else rng.randf_range(-1.0, 1.0) * (C.goal_half_width(field_type) - 0.6)
			d = Vector2(g.x, aim_z) - bf
		var sigma := lerpf(16.0, 6.0, s01) * (1.0 + d.length() / 18.0)
		if p.human < 0:
			sigma *= level(p.team)["aim"]
		match kind:
			AER_HEADER:
				speed = lerpf(13.0, 19.0, s01)
				vy = rng.randf_range(-3.0, 1.5)
			AER_BICYCLE:
				speed = lerpf(18.0, 26.0, s01)
				vy = rng.randf_range(-1.0, 3.5)
				sigma *= 1.25
			_:
				speed = lerpf(19.0, 28.0, s01)
				vy = rng.randf_range(-0.5, 3.5)
		var is_shot := bf.distance_to(g) < 18.0 and contact_dir.dot(to_goal) > 0.5 if manual else d.length() < 18.0
		if not is_shot and not manual:
			# far from goal: an aerial is a clearance up the pitch
			sigma = 30.0
			speed = rng.randf_range(13.0, 19.0)
			vy = rng.randf_range(4.0, 7.0)
		var dir := _noise_dir(d.normalized(), sigma)
		var author := verified_pass_from(p)
		var crossed := is_cross_for(p)
		var contact := ball.pos
		var prior_touch := touch_id
		if interactive:
			# Count the directed pass once, before the aerial kick replaces
			# its touch token. No reward for deflected or intercepted lobs.
			_report_pass(author)
			if author >= 0:
				pass_from = author
			elif ball.last_touch != p.index:
				pass_from = -1
			pass_target = -1
			pass_t = 0.0
		p.facing = contact_dir if kind != AER_BICYCLE else -contact_dir
		kick(p, Vector3(dir.x * speed, vy, dir.y * speed), "aerial")
		p.set_state(C.ST_AERIAL, C.AERIAL_TIME, kind)
		if is_shot:
			_register_shot(p)
			_report_shot(p)
			_report_count(p, "aerial_shots")
		events.append({"type": "aerial", "kind": kind, "by": p.index, "team": p.team, "position": contact,
			"velocity": ball.vel, "shot": is_shot, "cross": crossed, "touch_id": touch_id, "prior_touch": prior_touch})
		return


# ------------------------------------------------------------------ keeper

func _shot_threat(gk: SimPlayer) -> Dictionary:
	if ball.owner >= 0:
		return {}
	var gx := own_goal(gk.team).x
	var vx := ball.vel.x
	if vx * signf(gx) <= 2.0:
		return {}
	var t := (gx - ball.pos.x) / vx
	if t < 0.0 or t > 1.6:
		return {}
	var z := ball.pos.z + ball.vel.z * t
	var y := ball.pos.y + ball.vel.y * t - 0.5 * C.GRAVITY * t * t
	if absf(z) > C.goal_half_width(field_type) + 0.8 or y > C.goal_height(field_type) + 0.6:
		return {}
	return {"t": t, "z": z, "y": maxf(y, 0.0)}


func keeper_goal_threat(gk: SimPlayer) -> Dictionary:
	# Project a potential shot to the keeper's line and then to the mouth.
	# Use drag, gravity, floor bounce and rolling friction. Do not simulate
	# side-board rebounds or invent a goal from a ball that stops short.
	if field_type != C.FIELD_COURT or ball.owner >= 0:
		return {}
	var g := own_goal(gk.team)
	var dirx := attack_dir(gk.team)
	var v := ball.vel
	var at := ball.pos
	if v.x * dirx >= -2.0:
		return {}
	var line := g.x + dirx * C.GK_LINE_OFFSET
	var reach := {}
	var step := 1.0 / 30.0
	var drag := 1.0 - C.BALL_AIR_DRAG * step
	for i in 48:
		var before := at
		v.y -= C.GRAVITY * step
		v *= drag
		at += v * step
		if at.y < C.BALL_R:
			at.y = C.BALL_R
			if v.y < -1.5:
				v.y = -v.y * ball.floor_restitution()
				v.x *= 0.92
				v.z *= 0.92
			else:
				v.y = 0.0
		if at.y <= C.BALL_R + 0.001 and v.y == 0.0:
			var flat := Vector2(v.x, v.z)
			var speed := flat.length()
			if speed > 0.0:
				flat *= maxf(0.0, speed - ball.roll_decel() * step) / speed
				v.x = flat.x
				v.z = flat.y
		if absf(at.z) > half_width() - C.BALL_R:
			return {}
		if reach.is_empty() and (at.x - line) * dirx <= 0.0:
			var fraction := clampf((line - before.x) / (at.x - before.x), 0.0, 1.0) if absf(at.x - before.x) > 0.0001 else 0.0
			var point := before.lerp(at, fraction)
			reach = {"t": (float(i) + fraction) * step, "z": point.z, "y": point.y}
		if (at.x - g.x) * dirx <= 0.0:
			var fraction := clampf((g.x - before.x) / (at.x - before.x), 0.0, 1.0) if absf(at.x - before.x) > 0.0001 else 0.0
			var point := before.lerp(at, fraction)
			if absf(point.z) > C.GOAL_HW + 0.20 or point.y > C.GOAL_H + 0.20:
				return {}
			return reach
		if v.x * dirx >= -0.05:
			break
	return {}


static func keeper_reaction_ticks(lvl: Dictionary) -> int:
	return ceili(clampf(float(lvl["react"]) * 0.42, 0.055, 0.22) / C.TICK)


func keeper_should_claim(p: SimPlayer) -> bool:
	# A keeper may collect a loose ball in the box, but not abandon the goal
	# when an opponent can reach it first or a teammate is receiving safely.
	if ball.owner >= 0 or ball.pos.y >= 2.2 or ball.ground_speed() >= 10.0:
		return false
	if pass_target >= 0 and pass_target < players.size():
		var receiver := players[pass_target] as SimPlayer
		if receiver.team == p.team and receiver.can_act() and not receiver.is_gk():
			return false
	var target := intercept_point(p)
	var g := own_goal(p.team)
	var depth := (target.x - g.x) * attack_dir(p.team)
	if depth < C.PLAYER_R or depth > C.BOX_DEPTH - 0.5 or absf(target.y) > C.BOX_HW - 0.5:
		return false
	var arrival := intercept_time(p)
	for obj in team_players(1 - p.team, true):
		var rival := obj as SimPlayer
		if rival.can_act() and intercept_time(rival) + 0.12 < arrival:
			return false
	return true


func prepare_agility_trial(origin: Vector2, carry: bool) -> bool:
	if not agility_drill or humans.size() != 1 or not fixed_drill_controller(humans[0]) or carry != (drill_slot > 0):
		return false
	start_kickoff(0)
	phase = C.PH_PLAY
	phase_t = 0.0
	penalty_lock = false
	agility_carry = carry
	for obj in players:
		var athlete := obj as SimPlayer
		athlete.pos = Vector2(12.0 + float(athlete.slot) * 1.7, -11.0 if athlete.team == 0 else 11.0)
		athlete.vel = Vector2.ZERO
		athlete.steal_guard = 0.0
	var runner := players[drill_slot] as SimPlayer
	runner.pos = origin
	runner.facing = Vector2.RIGHT
	runner.vel = Vector2.ZERO
	# For the keeper's footwork course, park the ball with a stationary
	# outfield athlete far from the exercise instead of moving it artificially.
	var carrier := runner if carry else players[11] as SimPlayer
	carrier.steal_guard = 90.0
	ball.reset(carrier.pos)
	ball.owner = carrier.index
	ball.last_touch = carrier.index
	_keep_ball_with_owner()
	return true


func _agility_control(p: SimPlayer, inp: InputFrame, dt: float) -> void:
	# A pure movement exercise. Ordinary acceleration, turning, carry
	# speed and controlled dribble physics remain in effect.
	if p.state != C.ST_RUN:
		return
	p.control_move = inp.move.limit_length(1.0)
	var mul := C.CARRY_SPEED_MUL if agility_carry and ball.owner == p.index else 1.0
	p.steer_controlled(p.control_move * p.max_speed() * mul, dt)


func prepare_defense_trial(pass_trial: bool, side: float, difficulty: int) -> bool:
	if not defense_drill or drill_slot <= 0 or humans.size() != 1 or not fixed_drill_controller(humans[0]):
		return false
	# Cards end an attempt, not the isolated five-attempt session.
	var defender := players[drill_slot] as SimPlayer
	defender.active = true
	cards.erase(drill_slot)
	start_kickoff(1)
	phase = C.PH_PLAY
	phase_t = 0.0
	penalty_lock = false
	pass_t = 0.0
	defense_pass_trial = pass_trial
	defense_level = clampi(difficulty, 0, 3)
	defense_side = -1.0 if side < 0.0 else 1.0
	defense_elapsed = 0.0
	defense_pass_sent = false
	for obj in players:
		var athlete := obj as SimPlayer
		athlete.pos = Vector2(13.0 + float(athlete.slot) * 1.4, -11.0 if athlete.team == 0 else 11.0)
		athlete.vel = Vector2.ZERO
		athlete.steal_guard = 0.0
	var carrier := players[defense_carrier] as SimPlayer
	carrier.pos = Vector2(6.0, defense_side * (5.0 if pass_trial else 4.2))
	carrier.facing = Vector2.LEFT
	carrier.steal_guard = 0.25
	defender.pos = Vector2(-2.0, -defense_side * 2.0)
	defender.facing = Vector2.RIGHT
	if pass_trial:
		var receiver := players[defense_receiver] as SimPlayer
		receiver.pos = Vector2(-9.0, -defense_side * 4.5)
		receiver.facing = Vector2.LEFT
	ball.reset(carrier.pos)
	ball.owner = carrier.index
	ball.last_touch = carrier.index
	_keep_ball_with_owner()
	return true


func _defense_partner_motion(p: SimPlayer, dt: float) -> void:
	if p.state != C.ST_RUN:
		return
	if p.index == defense_carrier:
		if ball.owner != p.index:
			p.vel = Vector2.ZERO
			return
		if defense_pass_trial:
			p.vel = Vector2.ZERO
			p.facing = Vector2.LEFT
			if not defense_pass_sent and defense_elapsed >= 1.8 - float(defense_level) * 0.22:
				defense_pass_sent = true
				pass_to(p, players[defense_receiver] as SimPlayer)
		else:
			var lateral := defense_side * cos(defense_elapsed * (1.2 + float(defense_level) * 0.32))
			var pace := 3.3 + float(defense_level) * 0.55
			p.steer(Vector2(-1.0, lateral * (0.30 + float(defense_level) * 0.12)).normalized() * pace, dt)
		return
	if defense_pass_trial and p.index == defense_receiver:
		var target := Vector2(-9.0 - minf(defense_elapsed, 3.0) * 0.7, -defense_side * (4.5 + sin(defense_elapsed * 1.4) * 0.6))
		p.steer(((target - p.pos) * 5.0).limit_length(3.0 + float(defense_level) * 0.45), dt)
		return
	p.vel = Vector2.ZERO


func prepare_passing_trial(distance: float, side: float, difficulty: int) -> bool:
	if not passing_drill or humans.size() != 1 or not fixed_drill_controller(humans[0]):
		return false
	start_kickoff(0)
	phase = C.PH_PLAY
	phase_t = 0.0
	penalty_lock = false
	passing_origin = own_goal(0) + Vector2(2.0, 0.0) if drill_slot == 0 else Vector2(-10.0, 0.0)
	passing_distance = clampf(distance, 5.0, 13.0)
	passing_side = -1.0 if side < 0.0 else 1.0
	passing_level = clampi(difficulty, 0, 3)
	passing_elapsed = 0.0
	passing_choice = -1
	var partners: Array[int] = []
	for i in range(1, 6):
		if i != drill_slot:
			partners.append(i)
	passing_receiver = partners[0]
	passing_decoy = partners[1]
	passing_defender = 8 if passing_level > 0 else -1
	for obj in players:
		var athlete := obj as SimPlayer
		athlete.pos = Vector2(13.0 + float(athlete.slot) * 1.4, -11.0 if athlete.team == 0 else 11.0)
		athlete.vel = Vector2.ZERO
		if athlete.index in [passing_receiver, passing_decoy, passing_defender]:
			athlete.pos = _passing_position(athlete.index)
	var passer := players[drill_slot] as SimPlayer
	passer.pos = passing_origin
	passer.facing = Vector2.RIGHT
	passer.steal_guard = 12.0
	ball.reset(passing_origin)
	ball.owner = passer.index
	ball.last_touch = passer.index
	if passer.is_gk():
		passer.set_state(C.ST_HOLD, 0.0)
		passer.gk_hold_t = 12.0
	_keep_ball_with_owner()
	return true


func _passing_position(index: int) -> Vector2:
	var wave := sin(passing_elapsed * (1.1 + float(passing_level) * 0.32))
	if index == passing_receiver:
		return passing_origin + Vector2(passing_distance, passing_side * (3.0 + wave * 1.3))
	if index == passing_decoy:
		return passing_origin + Vector2(passing_distance - 0.8, -passing_side * (3.2 - wave * 0.9))
	return passing_origin + Vector2(passing_distance * 0.53, passing_side * (1.3 + wave * (1.6 + float(passing_level) * 0.3)))


func _passing_partner_motion(p: SimPlayer, dt: float) -> void:
	if p.index not in [passing_receiver, passing_decoy, passing_defender]:
		p.vel = Vector2.ZERO
		return
	if p.state != C.ST_RUN:
		return
	var pace := 3.5 + float(passing_level) * 0.6
	var destination := _passing_position(p.index)
	p.steer(((destination - p.pos) * 6.0).limit_length(pace), dt)


func _passing_control(p: SimPlayer, inp: InputFrame, _dt: float) -> void:
	p.vel = Vector2.ZERO
	p.facing = Vector2.RIGHT
	if not p.can_act() or ball.owner != p.index:
		return
	if inp.move.length() > 0.15:
		var best := 0.12
		var chosen := -1
		for i in [passing_receiver, passing_decoy]:
			if i < 0:
				continue
			var q := players[i] as SimPlayer
			var alignment := (q.pos - p.pos).normalized().dot(inp.move.normalized())
			if alignment > best:
				best = alignment
				chosen = i
		passing_choice = chosen
	if passing_choice < 0:
		return
	var receiver := players[passing_choice] as SimPlayer
	if inp.pass_pressed:
		pass_to(p, receiver)
	elif inp.lob_pressed:
		lob_to(p, moving_lob_aim(receiver), receiver.index)


func prepare_finishing_trial(origin: Vector2) -> bool:
	if not finishing_drill or drill_slot <= 0 or humans.size() != 1 or not fixed_drill_controller(humans[0]):
		return false
	start_kickoff(0)
	phase = C.PH_PLAY
	phase_t = 0.0
	penalty_lock = false
	for obj in players:
		var athlete := obj as SimPlayer
		if athlete.index != drill_slot:
			athlete.pos = Vector2(-4.0 - float(athlete.slot) * 2.2, -10.0 if athlete.team == 0 else 10.0)
			athlete.vel = Vector2.ZERO
	var shooter := players[drill_slot] as SimPlayer
	shooter.pos = origin
	shooter.facing = Vector2.RIGHT
	shooter.vel = Vector2.ZERO
	shooter.steal_guard = 12.0
	finishing_aim_z = 0.0
	ball.reset(origin)
	ball.owner = shooter.index
	ball.last_touch = shooter.index
	_keep_ball_with_owner()
	return true


func _finishing_control(p: SimPlayer, inp: InputFrame, dt: float) -> void:
	# Stationary aiming exercise; retain ordinary charge, spread and physics.
	p.vel = Vector2.ZERO
	p.facing = Vector2.RIGHT
	if p.state != C.ST_RUN or ball.owner != p.index:
		p.charge_t = -1.0
		return
	if absf(inp.move.y) > 0.15:
		finishing_aim_z = clampf(inp.move.y, -1.0, 1.0) * (C.GOAL_HW - 0.35)
	elif absf(inp.move.x) > 0.25:
		finishing_aim_z = 0.0
	if inp.shoot_pressed and p.charge_t < 0.0:
		p.charge_t = 0.0
	if p.charge_t >= 0.0:
		p.charge_t = minf(p.charge_t + dt, C.SHOT_CHARGE_TIME)
		if not inp.shoot_held:
			shoot(p, Vector2.RIGHT, p.charge_t / C.SHOT_CHARGE_TIME, finishing_aim_z)
			p.charge_t = -1.0


func prepare_keeper_trial(origin: Vector2) -> bool:
	if not keeper_shot_drill or not manual_drill_keeper(keeper(0)):
		return false
	start_kickoff(1)
	penalty_lock = false
	phase = C.PH_PLAY
	phase_t = 0.0
	# Other athletes stay outside the shooting lane only during this drill.
	for i in range(1, 11):
		var spectator := players[i] as SimPlayer
		spectator.pos = Vector2(4.0 + float(i % 5) * 3.0, -9.0 if i <= 5 else 9.0)
		spectator.vel = Vector2.ZERO
	var shooter := players[11] as SimPlayer
	shooter.pos = origin
	shooter.facing = Vector2.LEFT
	shooter.vel = Vector2.ZERO
	shooter.steal_guard = 3.0
	ball.reset(origin)
	ball.owner = shooter.index
	ball.last_touch = shooter.index
	_keep_ball_with_owner()
	return true


func launch_keeper_trial(target_z: float, target_height: float, speed: float) -> bool:
	if not keeper_shot_drill or phase != C.PH_PLAY or ball.owner != 11:
		return false
	var shooter := players[11] as SimPlayer
	var path := Vector2(own_goal(0).x, target_z) - ball_flat()
	var horizontal := clampf(speed, 14.0, 29.0)
	var flight := path.length() / horizontal
	flight *= 1.0 + C.BALL_AIR_DRAG * flight * 0.5
	var vertical := (target_height - ball.pos.y + 0.5 * C.GRAVITY * flight * flight) / maxf(flight, 0.05)
	var direction := path.normalized()
	kick(shooter, Vector3(direction.x * horizontal, vertical, direction.y * horizontal), "shot")
	_register_shot(shooter)
	return true


const MANUAL_DIVE_BUFFER := 0.14


func _manual_keeper_control(p: SimPlayer, inp: InputFrame, dt: float) -> void:
	var dir := attack_dir(p.team)
	var move := inp.move.limit_length(1.0)
	p.control_move = Vector2.ZERO
	if p.state == C.ST_HOLD:
		p.gk_manual_buffer = 0.0
		p.gk_manual_side = 0
		p.vel = Vector2.ZERO
		p.facing = Vector2(dir, 0.0)
		p.gk_hold_t -= dt
		if inp.pass_pressed or inp.lob_pressed or inp.shoot_pressed or p.gk_hold_t <= 0.0:
			var aim := move if move.length() > 0.15 else Vector2(dir, 0.0)
			var receiver := choose_pass_target(p, aim)
			if receiver < 0:
				receiver = choose_pass_target(p, Vector2.ZERO)
			if receiver >= 0:
				var target := players[receiver] as SimPlayer
				if inp.lob_pressed or inp.shoot_pressed:
					lob_to(p, target.pos, receiver)
				else:
					pass_to(p, target)
			else:
				lob_to(p, p.pos + Vector2(dir * 12.0, 0.0), -1)
		return
	p.gk_manual_buffer = maxf(0.0, p.gk_manual_buffer - dt)
	if p.gk_manual_buffer <= 0.0:
		p.gk_manual_side = 0
	var can_queue := p.state == C.ST_RUN or (p.state == C.ST_RECOVER and p.state_t <= MANUAL_DIVE_BUFFER)
	if inp.shoot_pressed and can_queue and ball.owner != p.index:
		p.gk_manual_buffer = MANUAL_DIVE_BUFFER
		p.gk_manual_side = int(signf(move.y)) if absf(move.y) > 0.15 else 0
	if p.gk_manual_buffer > 0.0 and absf(move.y) > 0.15 and p.gk_manual_side == 0:
		p.gk_manual_side = int(signf(move.y))
	if p.state != C.ST_RUN:
		return
	p.control_move = move
	if p.gk_manual_buffer > 0.0 and p.gk_manual_side != 0 and ball.owner != p.index:
		var side := p.gk_manual_side
		p.gk_manual_buffer = 0.0
		p.gk_manual_side = 0
		p.set_state(C.ST_DIVE, C.GK_DIVE_TIME, side)
		p.vel = Vector2(0.0, float(side) * 9.0)
		p.facing = Vector2(dir, 0.0)
		return
	p.steer_controlled(move * p.max_speed(), dt)
	if move.length() <= 0.15:
		p.facing = Vector2(dir, 0.0)


func _keeper_ai(p: SimPlayer, dt: float) -> void:
	var dirx := attack_dir(p.team)
	var g := own_goal(p.team)
	if p.state == C.ST_HOLD:
		p.vel *= 0.8
		p.gk_hold_t -= dt
		p.facing = Vector2(dirx, 0)
		if p.gk_hold_t <= 0.0:
			p.set_state(C.ST_RUN, 0.0)
			var t := -1
			if not humans.is_empty() and not practice:
				var option := TeamAI.individual_pass_option(self, p, 1.8)
				if not option.is_empty() and float(option["lane"]) >= 1.1 and float(option["space"]) >= 1.0:
					t = int(option["index"])
			else:
				t = choose_pass_target(p, Vector2(dirx, 0))
				if t < 0:
					t = choose_pass_target(p, Vector2.ZERO)
			if t >= 0 and t != p.index and (players[t] as SimPlayer).can_act():
				var q := players[t] as SimPlayer
				if q.pos.distance_to(p.pos) > 16.0:
					lob_to(p, moving_lob_aim(q) if OffensiveCombination.enabled(self) else q.pos, t)
				else:
					pass_to(p, q)
			else:
				lob_to(p, p.pos + Vector2(dirx * 18.0, rng.randf_range(-5, 5)), -1)
		return
	if not p.can_act():
		return
	var lvl := level(p.team)
	var bf := ball_flat()
	var home := g + Vector2(dirx * C.GK_LINE_OFFSET, 0)
	var target := home
	var mul := 1.0
	var interactive := not humans.is_empty() and not practice
	var threat := keeper_goal_threat(p) if interactive else _shot_threat(p)
	if not threat.is_empty():
		# the keeper reads the shot with an error: more for hard shots and weaker keepers
		if p.gk_read_touch != touch_id:
			p.gk_read_touch = touch_id
			p.gk_read_tick = tick_n
			var k01 := C.stat01(p.data.stat("kep"))
			var sp := ball.vel.length()
			var lvl_gk: float = float(lvl.get("gk", 0.0)) if p.human < 0 else 0.0
			var on_body := absf(threat["z"] - p.pos.y) < 0.45
			p.gk_read_err = (0.25 if on_body else 1.0) * rng.randfn(0.0, lerpf(1.6, 0.55, k01) * clampf(sp / 22.0, 0.5, 1.4) * (1.0 - lvl_gk))
		if interactive and tick_n - p.gk_read_tick < keeper_reaction_ticks(lvl):
			# Body saves still work during the reaction delay; only deliberate
			# lateral movement and diving wait for the shot to be read.
			p.steer(Vector2.ZERO, dt)
			return
		target = Vector2(home.x, clampf(threat["z"] + p.gk_read_err, -C.goal_half_width(field_type) + 0.25, C.goal_half_width(field_type) - 0.25))
		mul = 1.35
		var gap := target.distance_to(p.pos)
		var lateral_gap := absf(target.y - p.pos.y)
		var dive_gap := lateral_gap if interactive else gap
		var fresh_dive := not interactive or p.gk_dive_touch != touch_id
		if dive_gap > 0.5 and threat["t"] < 0.55 and p.gk_tried_shot != touch_id and fresh_dive:
			var side := 1 if (target - p.pos).y > 0 else -1
			p.gk_dive_touch = touch_id
			p.set_state(C.ST_DIVE, C.GK_DIVE_TIME, side)
			p.vel = (target - p.pos).normalized() * minf(gap / maxf(threat["t"], 0.15), 9.0)
			p.facing = Vector2(dirx, 0)
			return
	else:
		var in_box := absf(bf.x - g.x) < C.BOX_DEPTH and absf(bf.y) < C.BOX_HW
		var owner_opp := ball.owner >= 0 and (players[ball.owner] as SimPlayer).team != p.team
		if ball.owner < 0 and in_box and ball.ground_speed() < 10.0 and ball.pos.y < 2.2 and (not interactive or keeper_should_claim(p)):
			target = intercept_point(p)
			mul = 1.2
		elif owner_opp and in_box and bf.distance_to(g) < 7.0:
			target = keeper_guard_spot(g, bf, dirx, C.goal_half_width(field_type))
		else:
			var to := bf - g
			var off := clampf(to.length() * 0.1, C.GK_LINE_OFFSET, 2.3)
			target = g + to.normalized() * off
			target.y = clampf(target.y, -C.goal_half_width(field_type) + 0.2, C.goal_half_width(field_type) - 0.2)
		# stay in the box
		target.x = g.x + dirx * clampf((target.x - g.x) * dirx, C.PLAYER_R, C.BOX_DEPTH - 0.5)
		target.y = clampf(target.y, -C.BOX_HW + 0.5, C.BOX_HW - 0.5)
	var to_t := target - p.pos
	var desired := to_t * 6.0
	p.steer(desired, dt, mul * float(lvl["pace"]) if p.human < 0 else mul)
	var look := bf - p.pos
	if look.length() > 0.1 and p.vel.length() < 1.5:
		p.facing = p.facing.lerp(look.normalized(), 0.2).normalized()


static func keeper_guard_spot(goal: Vector2, threat: Vector2, direction: float, half_goal: float) -> Vector2:
	# Close the shooting angle without giving up the goal to a square pass.
	var depth := clampf((threat.x - goal.x) * direction * 0.45, C.GK_LINE_OFFSET, 2.6)
	var lateral := clampf((threat.y - goal.y) * 0.40, -half_goal + 0.25, half_goal - 0.25)
	return goal + Vector2(direction * depth, lateral)


func _keeper_saves() -> void:
	if passing_drill or finishing_drill or field_type == C.FIELD_STREET:
		return
	## A keeper gets one try per touch, decided when the ball first comes within reach.
	## The decision uses the ball's closest approach to his body over the next moment,
	## not its current distance: a ball flying at the keeper's body is always stopped
	## (caught or parried), only balls passing beside him at the edge of his reach can beat him.
	if ball.owner >= 0:
		return
	for t in 2:
		var p := keeper(t)
		if not p.active or not (p.state == C.ST_RUN or p.state == C.ST_DIVE):
			continue
		if p.touch_cd > 0.0:
			continue
		var bf := ball_flat()
		var d := bf.distance_to(p.pos)
		var diving := p.state == C.ST_DIVE
		var reach := C.GK_REACH + (C.GK_DIVE_REACH * 0.7 if diving else 0.0)
		var max_y := 2.55 if diving else 2.45
		if d > reach or ball.pos.y > max_y:
			continue
		var g := own_goal(t)
		if absf(p.pos.x - g.x) > C.BOX_DEPTH + 0.5 or absf(p.pos.y) > C.BOX_HW + 0.5:
			continue
		var speed := ball.vel.length()
		var k01 := C.stat01(p.data.stat("kep"))
		var toward_goal := ball.vel.x * signf(g.x) > 2.0
		if (speed < 9.0 or not toward_goal and speed < 16.0) and not shot_live:
			_catch(p)
			return
		if p.gk_tried_shot == touch_id:
			continue
		p.gk_tried_shot = touch_id
		# closest approach of the ball to the keeper over the next 0.15 s
		var v2 := Vector2(ball.vel.x, ball.vel.z)
		var ahead := bf + v2 * 0.15
		var closest := Geometry2D.get_closest_point_to_segment(p.pos, bf, ahead).distance_to(p.pos)
		var body := 0.5 if not diving else 0.75     # a diving keeper covers more with his body
		var chance: float
		if closest < body and ball.pos.y < 2.0:
			chance = 1.0
		else:
			var edge := clampf((closest - body) / maxf(reach - body, 0.1), 0.0, 1.0)
			chance = 0.66 + k01 * 0.25 - (speed - 20.0) * 0.025 - edge * 0.6
			if p.human < 0:
				chance += float(level(t)["gk"])
			chance = clampf(chance, 0.05, 0.95)
		if rng.randf() < chance:
			var attacking_team := 1 - t if shot_live and shot_by >= 0 and (players[shot_by] as SimPlayer).team != t else -1
			var released_team := _released_shot_team()
			stats[t]["saves"] += 1
			pstats[p.index]["saves"] += 1
			if street_combat:
				p.gain_power(C.POWER_SAVE_GAIN)
			if shot_live and shot_by >= 0 and (players[shot_by] as SimPlayer).team != t:
				stats[1 - t]["on_target"] += 1
				_report_target(1 - t)
			var contact := ball.pos
			var incoming := ball.vel
			if keeper_can_hold(speed, k01, closest, ball.pos.y, diving):
				_catch(p)
				events.append({"type": "save", "by": p.index, "team": t, "catch": true, "position": contact, "velocity": incoming, "speed": speed, "diving": diving, "attacking_team": attacking_team})
			else:
				# parry: away from goal and to the side the ball came from
				var dirx := attack_dir(t)
				var side := signf(bf.y - p.pos.y) if absf(bf.y - p.pos.y) > 0.05 else (1.0 if rng.randf() < 0.5 else -1.0)
				var out := Vector3(dirx * speed * rng.randf_range(0.25, 0.45), rng.randf_range(2.5, 6.0), side * rng.randf_range(3.0, 8.0))
				ball.vel = out
				ball.pos = Vector3(p.pos.x + dirx * 0.45, ball.pos.y, ball.pos.z)
				ball.last_touch = p.index
				touch_id += 1
				p.touch_cd = 0.4
				shot_live = false
				pass_target = -1
				pass_from = -1
				pending_cross = false
				cross_touch = -1
				clear_attack_combination()
				clear_rebound()
				if released_team == attacking_team:
					_mark_rebound(released_team)
				events.append({"type": "save", "by": p.index, "team": t, "catch": false, "attacking_team": attacking_team, "position": contact, "velocity": incoming, "outgoing": out, "speed": speed, "diving": diving, "touch_id": touch_id})
			return
		else:
			# beaten: the dive is late, so the body does not end up on the ball's line
			p.vel *= 0.35
			p.touch_cd = 0.35
			events.append({"type": "miss_save", "by": p.index})


func _catch(p: SimPlayer) -> void:
	clear_rebound()
	chest_control_owner = -1
	clear_attack_combination()
	_report_pass(verified_pass_from(p))
	pending_cross = false
	cross_touch = -1
	ball.owner = p.index
	ball.last_touch = p.index
	ball.vel = Vector3.ZERO
	pass_target = -1
	pass_from = -1
	shot_live = false
	p.set_state(C.ST_HOLD, 0.0)
	p.gk_hold_t = C.GK_HOLD_TIME
	events.append({"type": "catch", "by": p.index})


static func keeper_can_hold(speed: float, skill: float, offset: float, height: float, diving: bool) -> bool:
	var limit := lerpf(14.0, 19.0, clampf(skill, 0.0, 1.0))
	if diving:
		limit *= 0.82
	return speed < limit and offset < (0.8 if diving else 1.0) and height <= (1.8 if diving else 2.15)


# ------------------------------------------------------------------ goals

func _goal_scored(team: int) -> void:
	if DefensiveTransition.enabled(self):
		reset_transition()
	score[team] += 1
	var scorer := ball.last_touch
	var own := scorer >= 0 and (players[scorer] as SimPlayer).team != team
	var assist := -1
	if not own and pass_from >= 0 and pass_from != scorer and (players[pass_from] as SimPlayer).team == team:
		assist = pass_from
	if scorer >= 0 and not own:
		pstats[scorer]["goals"] += 1
		if shot_live:
			stats[team]["on_target"] += 1
			_report_target(team)
	if own:
		pstats[scorer]["own_goals"] += 1
	if assist >= 0:
		pstats[assist]["assists"] += 1
	goals_log.append({"team": team, "scorer": scorer, "assist": assist, "own": own, "time": time_played})
	phase = C.PH_GOAL
	phase_t = C.GOAL_PAUSE
	ended_after_goal = overtime or (length > 0.0 and clock <= 0.0)
	var late_lead: bool = length > 0.0 and clock <= minf(30.0, length * 0.18) and int(score[team]) == int(score[1 - team]) + 1
	events.append({"type": "goal", "team": team, "scorer": scorer, "own": own, "overtime": overtime, "late_lead": late_lead, "position": ball.pos})
	# Keep the original single celebration RNG draw for a normal scorer.
	# All group reactions are deterministic and occur only during stoppage.
	var choice := rng.randi_range(0, 2) if scorer >= 0 and not own else 0
	if scorer >= 0 and not own and not practice and not humans.is_empty():
		choice = MatchCelebration.contextual_style(choice, late_lead, overtime)
	goal_celebrant = MatchCelebration.leader(self, team, scorer, own)
	for sp in players:
		var p := sp as SimPlayer
		p.clear_buffer()
		p.charge_t = -1.0
		if not p.active or p.state == C.ST_DOWN:
			continue
		var reaction := MatchCelebration.goal_reaction(p, team, scorer, own, goal_celebrant, choice)
		p.set_state(C.ST_CELEBRATE, C.GOAL_PAUSE, reaction)


func set_celebration(kind: int) -> void:
	if phase != C.PH_GOAL or goal_celebrant < 0:
		return
	var p := players[goal_celebrant] as SimPlayer
	if p.active and p.state == C.ST_CELEBRATE:
		p.anim = MatchCelebration.selected_style(kind)


func _goal_tick(dt: float) -> void:
	ball.step(dt)
	var spot := Vector2.ZERO
	if goal_celebrant >= 0:
		spot = (players[goal_celebrant] as SimPlayer).pos
	for sp in players:
		var p := sp as SimPlayer
		if not p.active:
			continue
		match p.state:
			C.ST_CELEBRATE:
				if p.index == goal_celebrant:
					var away := Vector2(attack_dir(p.team) * 0.4, signf(p.pos.y) if p.pos.y != 0.0 else 1.0).normalized()
					p.steer(away * p.max_speed() * 0.65, dt)
				elif p.anim == C.CELEBRATE_SUPPORT and not p.is_gk() and goal_celebrant >= 0:
					var to := MatchCelebration.support_target(self, p, spot) - p.pos
					p.steer(to.normalized() * minf(p.max_speed() * 0.72, to.length() * 2.4), dt)
				else:
					p.steer(Vector2.ZERO, dt)
				p.state_t = maxf(0.0, p.state_t - dt)
			C.ST_RUN:
				p.steer(Vector2.ZERO, dt)
			_:
				_update_state(p, dt)
		p.pos += p.vel * dt
		p.update_facing(dt)
		_clamp_player(p)


# ------------------------------------------------------------------ replay

static func replay_effect_offset(count: int) -> int:
	return REPLAY_HEADER + count * REPLAY_PLAYER_STRIDE


static func replay_has_effects(frame: PackedFloat32Array, count: int) -> bool:
	return frame.size() >= replay_effect_offset(count) + REPLAY_EFFECT_HEADER + count * REPLAY_EFFECT_STRIDE


static func replay_skill_offset(count: int) -> int:
	return replay_effect_offset(count) + REPLAY_EFFECT_HEADER + count * REPLAY_EFFECT_STRIDE


static func replay_has_skills(frame: PackedFloat32Array, count: int) -> bool:
	return frame.size() >= replay_skill_offset(count) + count * REPLAY_SKILL_STRIDE


static func interpolate_replay(first: PackedFloat32Array, second: PackedFloat32Array, fraction: float, count: int) -> PackedFloat32Array:
	# Keep the old snapshot fields intact. Interpolate kinematics, never
	# blend discrete states, possession, power flags or inactive players.
	var f := clampf(fraction, 0.0, 1.0)
	if f <= 0.0 or first.size() != second.size() or first.size() < replay_effect_offset(count):
		return first
	if f >= 1.0:
		return second
	if int(first[4]) != int(second[4]):
		return first
	var frame := first.duplicate()
	var a := Vector3(first[0], first[1], first[2])
	var b := Vector3(second[0], second[1], second[2])
	# Kickoff and restart teleports must not create a flying ball or athlete.
	if a.distance_to(b) <= 3.0:
		var at := a.lerp(b, f)
		frame[0] = at.x
		frame[1] = at.y
		frame[2] = at.z
		frame[3] = lerpf(first[3], second[3], f)
	var effects := replay_has_effects(first, count)
	var skills := replay_has_skills(first, count)
	var offset := replay_effect_offset(count)
	if effects and first[offset + 1] == second[offset + 1]:
		for j in range(2, 5):
			frame[offset + j] = lerpf(first[offset + j], second[offset + j], f)
	for k in count:
		var i := REPLAY_HEADER + k * REPLAY_PLAYER_STRIDE
		var e := offset + REPLAY_EFFECT_HEADER + k * REPLAY_EFFECT_STRIDE
		if effects and (first[e] < 0.5 or second[e] < 0.5):
			continue
		var from := Vector2(first[i], first[i + 1])
		var to := Vector2(second[i], second[i + 1])
		if from.distance_to(to) > 2.5:
			continue
		var pos := from.lerp(to, f)
		frame[i] = pos.x
		frame[i + 1] = pos.y
		frame[i + 2] = lerp_angle(first[i + 2], second[i + 2], f)
		frame[i + 5] = lerpf(first[i + 5], second[i + 5], f)
		if first[i + 3] == second[i + 3] and first[i + 4] == second[i + 4]:
			frame[i + 6] = lerpf(first[i + 6], second[i + 6], f)
		if skills:
			var skill := replay_skill_offset(count) + k * REPLAY_SKILL_STRIDE
			if first[skill] > 0.0 and second[skill] > 0.0 and first[skill + 1] == second[skill + 1] and first[skill + 2] == second[skill + 2] and first[skill + 3] == second[skill + 3]:
				frame[skill] = lerpf(first[skill], second[skill], f)
	return frame


func _record() -> void:
	var snap := PackedFloat32Array()
	var effect_offset := replay_effect_offset(players.size())
	var skill_offset := replay_skill_offset(players.size())
	snap.resize(skill_offset + players.size() * REPLAY_SKILL_STRIDE)
	snap[0] = ball.pos.x
	snap[1] = ball.pos.y
	snap[2] = ball.pos.z
	snap[3] = ball.spin
	snap[4] = float(phase)
	snap[effect_offset] = float(phase == C.PH_PLAY and shot_live and ball.owner < 0 and replay_fire_touch == touch_id)
	snap[effect_offset + 1] = float(ball.owner)
	snap[effect_offset + 2] = ball.vel.x
	snap[effect_offset + 3] = ball.vel.y
	snap[effect_offset + 4] = ball.vel.z
	var i := REPLAY_HEADER
	var e := effect_offset + REPLAY_EFFECT_HEADER
	var k := skill_offset
	for sp in players:
		var p := sp as SimPlayer
		snap[i] = p.pos.x
		snap[i + 1] = p.pos.y
		snap[i + 2] = p.facing.angle()
		snap[i + 3] = float(p.state)
		snap[i + 4] = float(p.anim)
		snap[i + 5] = p.vel.length()
		snap[i + 6] = p.state_t
		var winding_fire := p.power_kind == C.POWER_FIRE and p.state == C.ST_KICK and p.kick_t > 0.0 and p.pending_kind == "fire_shot" and ball.owner == p.index
		snap[e] = float(p.active)
		snap[e + 1] = float(street_combat and phase == C.PH_PLAY and (p.power_t > 0.0 or winding_fire))
		snap[e + 2] = float(street_combat and phase == C.PH_PLAY and p.blocking)
		var skill_on := street_combat and phase == C.PH_PLAY and SkillTechnique.sample_valid(p.skill_kind, p.skill_t, p.state, p.active)
		snap[k] = p.skill_t if skill_on else 0.0
		snap[k + 1] = float(p.skill_kind) if skill_on else 0.0
		snap[k + 2] = p.skill_side if skill_on else 0.0
		snap[k + 3] = float(skill_on and p.skill_dribble)
		i += REPLAY_PLAYER_STRIDE
		e += REPLAY_EFFECT_STRIDE
		k += REPLAY_SKILL_STRIDE
	if replay_buf.size() < REPLAY_TICKS:
		replay_buf.append(snap)
	else:
		replay_buf[replay_head] = snap
		replay_head = (replay_head + 1) % REPLAY_TICKS


func replay_frames(seconds_before_now: float) -> Array:
	## Chronological snapshots covering the last `seconds_before_now` seconds.
	var out: Array = []
	var n := replay_buf.size()
	var want := mini(n, int(seconds_before_now * 60.0))
	var start := (replay_head - want + n) % n if n == REPLAY_TICKS else n - want
	for k in want:
		out.append(replay_buf[(start + k) % n])
	return out
