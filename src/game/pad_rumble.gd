class_name PadRumble
extends RefCounted
## Dual-motor feedback driven by real match events, never by held buttons.
## Profile components: weak motor, strong motor, seconds, priority.
const PASS := Vector4(0.22, 0.06, 0.055, 1)
const SHOT := Vector4(0.43, 0.56, 0.12, 3)
const FIRE := Vector4(0.80, 0.92, 0.24, 6)
const SKILL := Vector4(0.30, 0.12, 0.075, 2)
const HIT_GIVEN := Vector4(0.52, 0.30, 0.085, 3)
const HIT_TAKEN := Vector4(0.40, 0.76, 0.16, 5)
const BLOCK := Vector4(0.56, 0.18, 0.085, 3)
const DOWN := Vector4(0.70, 0.95, 0.28, 7)
const TACKLE := Vector4(0.40, 0.38, 0.105, 3)
const SAVE := Vector4(0.52, 0.35, 0.16, 4)
const POWER := Vector4(0.62, 0.38, 0.16, 4)
const GOAL := Vector4(0.78, 0.94, 0.45, 8)
const CONCEDE := Vector4(0.12, 0.42, 0.20, 4)
const TEST := Vector4(0.68, 0.82, 0.35, 10)
const DEFAULT_INTENSITY := 0.65
const LEVELS := [0.0, 0.35, DEFAULT_INTENSITY, 1.0]
var _playing := {}
var _start: Callable
var _stop: Callable
var _supported: Callable


func _init(start_backend: Callable = Callable(), stop_backend: Callable = Callable(), supported_backend: Callable = Callable()) -> void:
	_start = start_backend if start_backend.is_valid() else Callable(Input, "start_joy_vibration")
	_stop = stop_backend if stop_backend.is_valid() else Callable(Input, "stop_joy_vibration")
	_supported = supported_backend if supported_backend.is_valid() else Callable(self, "device_supported")


static func joy_id(device: String) -> int:
	if not device.begins_with("joy") or not device.substr(3).is_valid_int():
		return -1
	return maxi(-1, int(device.substr(3)))


static func device_supported(id: int) -> bool:
	return id >= 0 and Input.get_connected_joypads().has(id) and Input.has_joy_vibration(id)


static func scaled_profile(profile: Vector4, intensity: float) -> Vector4:
	var scale := clampf(intensity, 0.0, 1.0)
	var weak := clampf(profile.x * scale, 0.0, 1.0)
	var strong := clampf(profile.y * scale, 0.0, 1.0)
	if weak <= 0.0 and strong <= 0.0:
		return Vector4.ZERO
	# Never pass zero duration: Godot interprets it as indefinite rumble.
	return Vector4(weak, strong, clampf(profile.z, 0.035, 0.5), profile.w)


static func _add(out: Dictionary, human_id: int, devices: Dictionary, profile: Vector4) -> void:
	var id := joy_id(str(devices.get(human_id, "")))
	if id < 0:
		return
	var previous: Vector4 = out.get(id, Vector4.ZERO)
	if profile.w > previous.w or (profile.w == previous.w and profile.y > previous.y):
		out[id] = profile


static func collect(events: Array, initial_owners: Dictionary, devices: Dictionary, human_teams: Dictionary, player_teams: Dictionary = {}) -> Dictionary:
	var result := {}
	var owners := initial_owners.duplicate()
	for event in events:
		var kind: String = event.get("type", "")
		var actor: int = int(event.get("by", -1))
		var human: int = int(owners.get(actor, -1))
		var victim: int = int(owners.get(int(event.get("victim", -1)), -1))
		match kind:
			"switch":
				owners.erase(int(event.get("from", -1)))
				owners[int(event["to"])] = int(event["human"])
			"kick":
				var kick_kind: String = event.get("kind", "")
				if kick_kind == "fire_shot":
					_add(result, human, devices, FIRE)
				elif kick_kind in ["pass", "lob", "throw"]:
					_add(result, human, devices, PASS)
				else:
					var strength := clampf(float(event.get("power", 18.0)) / 30.0, 0.45, 1.0)
					_add(result, human, devices, Vector4(SHOT.x * strength, SHOT.y * strength, SHOT.z, SHOT.w))
			"fire_shot":
				_add(result, human, devices, FIRE)
			"skill":
				_add(result, human, devices, SKILL)
			"combat_hit":
				var blocked: bool = bool(event.get("blocked", false))
				_add(result, human, devices, BLOCK if blocked else HIT_GIVEN)
				_add(result, victim, devices, BLOCK if blocked else HIT_TAKEN)
			"combat_down":
				_add(result, victim, devices, DOWN)
			"tackle", "trip", "shot_block":
				_add(result, human, devices, TACKLE)
			"save":
				var team: int = int(player_teams.get(actor, -1))
				for h in human_teams:
					if int(human_teams[h]) == team:
						_add(result, int(h), devices, SAVE)
			"power_activate":
				_add(result, human, devices, POWER)
			"goal":
				for h in human_teams:
					_add(result, int(h), devices, GOAL if int(human_teams[h]) == int(event["team"]) else CONCEDE)
			"traffic_begin", "fulltime":
				result.clear()
	return result


func dispatch(profiles: Dictionary, intensity: float, now_ms: int = -1) -> void:
	if intensity <= 0.0:
		stop_all()
		return
	var now := Time.get_ticks_msec() if now_ms < 0 else now_ms
	for id in _playing.keys():
		if now >= int(_playing[id]["until"]) or not bool(_supported.call(int(id))):
			_playing.erase(id)
	for device in profiles:
		var id := int(device)
		if not bool(_supported.call(id)):
			continue
		var pulse := scaled_profile(profiles[device], intensity)
		if pulse == Vector4.ZERO:
			continue
		var old: Dictionary = _playing.get(id, {})
		if not old.is_empty() and now < int(old["until"]) and pulse.w <= float(old["priority"]):
			continue
		_start.call(id, pulse.x, pulse.y, pulse.z)
		_playing[id] = {"until": now + ceili(pulse.z * 1000.0), "priority": pulse.w}


func stop_device(id: int) -> void:
	if _playing.has(id):
		_playing.erase(id)
		if bool(_supported.call(id)):
			_stop.call(id)


func stop_all() -> void:
	for id in _playing.keys():
		stop_device(int(id))


static func stop_connected() -> void:
	for id in Input.get_connected_joypads():
		if device_supported(id):
			Input.stop_joy_vibration(id)
