class_name CommentaryDirector
extends RefCounted
## Presentation-only scheduler. Own RNG, no dependence on MatchSim RNG.
## One active voice and one bounded pending line; no old play-by-play backlog.

var field := C.FIELD_COURT
var enabled := true
var density := "normal"
var commentator_enabled := true
var now := 0.0
var active: Dictionary = {}
var pending: Dictionary = {}
var _active_until := 0.0
var _last_end := -999.0
var _pending_until := 0.0
var _last_category := {}
var _last_variant := {}
var _rng := RandomNumberGenerator.new()
var _passing_team := -1
var _passing_count := 0
var _last_shot_team := -1
var _last_shot_at := -999.0
var _rebound_team := -1
var _rebound_until := -999.0
var _last_shot_touch := -1
var _rebound_touch := -1
var _last_pass_at := -999.0

const SHOT_CALLS := ["shot", "placed_shot", "first_shot", "fire", "aerial_shot", "header", "volley", "bicycle", "rebound"]
const SHOT_RESULTS := ["post", "save", "parry", "shot_block"]
const GOAL_CALLS := ["goal", "equalizer", "own_goal", "late_lead", "golden_goal"]
const STOP_EVENTS := ["goal", "fulltime", "foul", "traffic_begin", "traffic_end", "street_restart", "overtime"]


static func freshness(category: String, priority: int) -> float:
	if category in GOAL_CALLS or category == "fulltime":
		return 4.0
	if category in SHOT_CALLS or category in SHOT_RESULTS:
		return 1.0
	if category in ["traffic_begin", "traffic_end", "foul", "penalty", "yellow_card", "red_card", "restart", "overtime", "cross"]:
		return 1.4
	return 1.8 if priority < 80 else 2.0


static func supersedes(next: String, previous: String) -> bool:
	return (next in SHOT_RESULTS and previous in SHOT_CALLS) or (next == "traffic_end" and previous == "traffic_begin") or (next == "rebound" and previous in SHOT_RESULTS)


static func invalidated_by(event: Dictionary, category: String) -> bool:
	if category.is_empty():
		return false
	var kind := str(event.get("type", ""))
	if kind in STOP_EVENTS:
		# A new stoppage or restart cannot retain a description from
		# the previous play. Fulltime and goals are never stale here.
		return category != "fulltime"
	if kind == "whistle":
		return category not in GOAL_CALLS and category not in ["fulltime", "start", "overtime", "penalty", "foul", "red_card", "yellow_card", "restart"]
	if kind in ["save", "shot_block", "post", "catch", "deflect", "tackle", "control", "ball_out", "wall"]:
		return category in SHOT_CALLS or category in ["cross", "lob"]
	return false


func _can_interrupt(category: String, priority: int) -> bool:
	return not active.is_empty() and (supersedes(category, str(active["category"])) or (priority >= 80 and priority > int(active["priority"])))


func configure(which: int, seed_value: int, frequency: String = "normal", commentator: bool = true) -> void:
	field = which
	density = frequency if frequency in ["low", "normal", "high"] else "normal"
	commentator_enabled = commentator
	_rng.seed = seed_value ^ 31897


func _gap() -> float:
	match density:
		"low": return 2.5
		"high": return 0.35
	return 1.15


func _cooldown_scale() -> float:
	match density:
		"low": return 1.8
		"high": return 0.7
	return 1.0


func _eligible(category: String) -> bool:
	if not enabled or not CommentaryCatalog.BANK.has(category):
		return false
	var entry: Dictionary = CommentaryCatalog.BANK[category]
	if not commentator_enabled and entry["role"] == "comentarista":
		return false
	if density == "low" and int(entry["priority"]) < 30:
		return false
	if CommentaryCatalog.lines(field, category).is_empty():
		return false
	var cooldown := float(entry["cooldown"]) * _cooldown_scale()
	if cooldown > 0.0 and now - float(_last_category.get(category, -999.0)) < cooldown:
		return false
	return true


func offer(category: String) -> void:
	if not _eligible(category):
		return
	var entry: Dictionary = CommentaryCatalog.BANK[category]
	var priority := int(entry["priority"])
	if not pending.is_empty() and int(pending["priority"]) >= priority and not supersedes(category, str(pending["category"])):
		return
	# A real outcome can interrupt a higher-priority launch call.
	if not active.is_empty() and int(active["priority"]) >= 80 and priority < 80 and not _can_interrupt(category, priority):
		return
	if not active.is_empty() and active["category"] == category and priority < 95:
		return
	var choices := CommentaryCatalog.lines(field, category)
	var pick := _rng.randi_range(0, choices.size() - 1)
	var last: String = _last_variant.get(category, "")
	if choices.size() > 1 and choices[pick]["id"] == last:
		pick = (pick + 1) % choices.size()
	pending = choices[pick]
	_pending_until = now + freshness(category, priority)


func _clear_rebound() -> void:
	_last_shot_team = -1
	_last_shot_at = -999.0
	_rebound_team = -1
	_rebound_until = -999.0
	_last_shot_touch = -1
	_rebound_touch = -1


func _rebound_category(event: Dictionary) -> String:
	var kind := str(event.get("type", ""))
	var team := int(event.get("team", -1))
	if kind in ["goal", "fulltime", "whistle", "foul", "traffic_begin", "street_restart", "catch", "tackle", "deflect", "overtime"]:
		_clear_rebound()
		return ""
	if kind == "control":
		if team != _rebound_team:
			_clear_rebound()
		return ""
	if kind == "shot_block" or (kind == "save" and not bool(event.get("catch", true))):
		var attack := int(event.get("attacking_team", -1))
		_clear_rebound()
		if attack in [0, 1]:
			_rebound_team = attack
			_rebound_until = now + 3.0
			_rebound_touch = int(event.get("touch_id", -1))
		return ""
	if kind == "save":
		_clear_rebound()
		return ""
	if kind == "post":
		var contact := int(event.get("touch_id", -1))
		var same := _last_shot_touch < 0 or contact < 0 or contact == _last_shot_touch
		if same and _last_shot_team in [0, 1] and now - _last_shot_at <= 3.0:
			_rebound_team = _last_shot_team
			_rebound_until = now + 3.0
			_rebound_touch = contact
			_last_shot_team = -1
		elif not same:
			_clear_rebound()
		return ""
	var kick_kind := str(event.get("kind", "")) if kind == "kick" else ""
	var aerial_shot := kind == "aerial" and bool(event.get("shot", false))
	if kick_kind in ["shot", "fire_shot"] or aerial_shot:
		var prior := int(event.get("prior_touch", -1))
		var same := prior < 0 or _rebound_touch < 0 or prior == _rebound_touch
		var rebound := same and team in [0, 1] and team == _rebound_team and now <= _rebound_until
		_clear_rebound()
		_last_shot_team = team
		_last_shot_at = now
		_last_shot_touch = int(event.get("touch_id", -1))
		# The power-shot call keeps its own distinct presentation.
		if rebound and kick_kind != "fire_shot":
			return "rebound"
	elif kick_kind != "" and kick_kind != "aerial":
		_clear_rebound()
	elif kind == "aerial" and not aerial_shot:
		_clear_rebound()
	return ""


func _context_category(event: Dictionary, score: Array) -> String:
	var kind := str(event.get("type", ""))
	var rebound := _rebound_category(event)
	if kind in ["goal", "fulltime", "whistle", "foul", "traffic_begin", "street_restart", "tackle", "deflect", "shot_block", "catch", "save", "post", "aerial", "overtime"] or (kind == "kick" and str(event.get("kind", "")) not in ["pass", "lob"]):
		_passing_team = -1
		_passing_count = 0
	if kind == "control" and int(event.get("team", -1)) != _passing_team:
		_passing_team = -1
		_passing_count = 0
	if kind == "receive":
		var team := int(event.get("completed_pass_team", -1))
		if team < 0 or team > 1:
			_passing_team = -1
			_passing_count = 0
		else:
			if team != _passing_team or now - _last_pass_at > 8.0:
				_passing_team = team
				_passing_count = 0
			_last_pass_at = now
			_passing_count += 1
			if _passing_count == 3:
				return "pass_chain"
	if rebound != "":
		return rebound
	if kind == "kick" and bool(event.get("counter", false)) and str(event.get("kind", "")) in ["pass", "lob"] and int(event.get("style", -1)) != KickPresentation.STYLE_CROSS:
		return "counterattack"
	return CommentaryCatalog.category_for(event, field, score)


func offer_events(events: Array, score: Array) -> void:
	# A kick + fire event or catch + save in the same physics tick is one call.
	var best := ""
	var priority := -1
	for event in events:
		# Remove descriptions that haven't started yet before selecting
		# the best live call. A same-tick shot and save is a save call.
		if not pending.is_empty() and invalidated_by(event, str(pending["category"])):
			discard_pending()
		if invalidated_by(event, best):
			best = ""
			priority = -1
		var kind := str(event.get("type", ""))
		if not active.is_empty():
			var spoken := str(active["category"])
			# Stoppages clear ordinary live play even if their new line
			# is filtered out. Preserve goal/fulltime calls on whistles.
			if kind == "traffic_end" and spoken == "traffic_begin" or (kind in STOP_EVENTS and int(active["priority"]) < 80):
				active = {}
				_active_until = now
				_last_end = now - _gap()
		var category := _context_category(event, score)
		if category == "" or not _eligible(category):
			continue
		var value := int(CommentaryCatalog.BANK[category]["priority"])
		if value > priority or supersedes(category, best):
			best = category
			priority = value
	if best != "":
		offer(best)


func advance(dt: float) -> Dictionary:
	now += maxf(dt, 0.0)
	if not enabled:
		clear()
		return {}
	if not active.is_empty() and now >= _active_until:
		active = {}
		_last_end = now
	if not pending.is_empty() and now > _pending_until:
		pending = {}
	if pending.is_empty():
		return {}
	var priority := int(pending["priority"])
	var interrupts := _can_interrupt(str(pending["category"]), priority)
	if not active.is_empty() and not interrupts:
		return {}
	if active.is_empty() and priority < 80 and str(pending["category"]) not in SHOT_RESULTS and now - _last_end < _gap():
		return {}
	active = pending
	pending = {}
	var category: String = active["category"]
	_last_category[category] = now
	_last_variant[category] = active["id"]
	_active_until = now + float(active["duration"])
	return active


func set_active_duration(seconds: float) -> void:
	if not active.is_empty():
		_active_until = now + clampf(seconds, 0.15, 30.0)


func discard_pending() -> void:
	pending = {}


func clear() -> void:
	_clear_rebound()
	_passing_team = -1
	_passing_count = 0
	_last_pass_at = -999.0
	active = {}
	pending = {}
	_active_until = now
	_pending_until = now
	_last_end = now - _gap()
