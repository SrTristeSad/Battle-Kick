class_name MatchLayout
extends RefCounted
## Shared layout arithmetic for drawing, hit-testing and the match HUD.
## Coordinates are logical viewport units, inside the existing safe rectangle.

const CLASSIC := "classic"
const COMPACT := "compact"
const HIT_PADDING := 1.12
const ACTIONS := [
	["shoot", "CHUTE", Vector2(-1.35, -1.25), Color("f06a63")],
	["pass", "PASSE", Vector2(-3.55, -0.95), Color("65c68a")],
	["lob", "ALTO", Vector2(-1.15, -3.45), Color("ecc46f")],
	["aerial", "VOLEIO", Vector2(-3.35, -3.2), Color("75b4ee")],
]
const SWITCH_COLOR := Color("d2dbe6")
const ATTACK_COLOR := Color("ee9971")
const BLOCK_COLOR := Color("79cfdf")
const POWER_COLOR := Color("c6a4ef")
const SKILL_COLOR := Color("e3d38d")


static func preset(value: String) -> String:
	return CLASSIC if value == CLASSIC else COMPACT


static func action_radius(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT) -> float:
	var base := 62.0 * clampf(multiplier, 0.65, 1.8) * clampf(minf(area.size.x, area.size.y) / 720.0, 0.75, 1.6)
	if preset(mode) == CLASSIC:
		return maxf(12.0, minf(base, minf(area.size.x * 0.45 / (6.4 if combat else 5.4), area.size.y * 0.48 / (6.4 if combat else 4.6))))
	# Primary buttons have full radius; secondary controls are smaller.
	# Limit the entire group, rather than shrinking individual hit targets.
	return maxf(8.0, minf(base, minf(area.size.x * 0.43 / 6.45, area.size.y * 0.54 / (6.2 if combat else 4.25))))


static func _add_button(result: Array[Dictionary], id: String, label: String, at: Vector2, radius: float, color: Color) -> void:
	result.append({"id": id, "label": label, "at": at, "radius": radius, "color": color})


static func buttons(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var r := action_radius(area, multiplier, combat, mode)
	var end := area.end
	if preset(mode) == CLASSIC:
		for action in ACTIONS:
			var offset: Vector2 = action[2]
			_add_button(result, action[0], action[1], end + offset * r + Vector2(0, -r * 0.15), r, action[3])
		_add_button(result, "switch", "TROCAR", end + Vector2(-5.6, -1.0) * r, r * 0.62, SWITCH_COLOR)
		_add_button(result, "pause", "II", Vector2(area.get_center().x, area.position.y + r * 0.75), r * 0.62, SWITCH_COLOR)
		if combat:
			_add_button(result, "attack", "GOLPE", end + Vector2(-5.6, -2.8) * r, r * 0.62, ATTACK_COLOR)
			_add_button(result, "block", "DEFESA", end + Vector2(-5.6, -4.4) * r, r * 0.62, BLOCK_COLOR)
			_add_button(result, "power", "PODER", end + Vector2(-3.35, -5.55) * r, r * 0.62, POWER_COLOR)
			_add_button(result, "skill", "FINTA", end + Vector2(-1.15, -5.55) * r, r * 0.62, SKILL_COLOR)
		return result
	var offsets := [Vector2(-1.18, -1.18), Vector2(-3.38, -1.18), Vector2(-1.18, -3.28), Vector2(-3.38, -3.28)]
	for i in ACTIONS.size():
		var action: Array = ACTIONS[i]
		_add_button(result, action[0], action[1], end + offsets[i] * r, r if i < 2 else r * 0.80, action[3])
	_add_button(result, "switch", "TROCAR", end + Vector2(-5.48, -1.18) * r, r * 0.72, SWITCH_COLOR)
	_add_button(result, "pause", "II", Vector2(area.get_center().x, area.position.y + r * 0.83), r * 0.70, SWITCH_COLOR)
	if combat:
		_add_button(result, "attack", "GOLPE", end + Vector2(-5.48, -3.28) * r, r * 0.76, ATTACK_COLOR)
		_add_button(result, "block", "DEFESA", end + Vector2(-5.48, -5.28) * r, r * 0.76, BLOCK_COLOR)
		_add_button(result, "power", "PODER", end + Vector2(-3.38, -5.28) * r, r * 0.78, POWER_COLOR)
		_add_button(result, "skill", "FINTA", end + Vector2(-1.18, -5.28) * r, r * 0.78, SKILL_COLOR)
	return result


static func stick_radius(area: Rect2, multiplier: float) -> float:
	return maxf(8.0, minf(90.0 * clampf(multiplier, 0.65, 1.8), minf(area.size.y * 0.18, area.size.x * 0.125)))


static func stick_home(area: Rect2, multiplier: float) -> Vector2:
	var sr := stick_radius(area, multiplier)
	return Vector2(area.position.x + sr * 1.45, area.end.y - sr * 1.45)


static func bottom_lane(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT) -> Rect2:
	# Reserve the visible resting stick and the inflated hit areas of all
	# right-hand actions. The radar and lower captions share this free lane.
	var left := stick_home(area, multiplier).x + stick_radius(area, multiplier) + 12.0
	var right := area.end.x
	for region in buttons(area, multiplier, combat, mode):
		if region["id"] == "pause":
			continue
		var at: Vector2 = region["at"]
		right = minf(right, at.x - float(region["radius"]) * HIT_PADDING - 12.0)
	left = clampf(left, area.position.x, area.end.x)
	right = clampf(right, left, area.end.x)
	return Rect2(Vector2(left, area.position.y), Vector2(right - left, area.size.y))


static func radar_size(lane: Rect2, preferred: Vector2) -> Vector2:
	var width := minf(preferred.x, lane.size.x)
	return Vector2(maxf(1.0, width), maxf(40.0, preferred.y * width / preferred.x))


static func hit_action(area: Rect2, regions: Array[Dictionary], pos: Vector2) -> String:
	if not area.has_point(pos):
		return ""
	var best := ""
	var nearest := INF
	for region in regions:
		var at: Vector2 = region["at"]
		var distance := at.distance_to(pos)
		if distance <= float(region["radius"]) * HIT_PADDING and distance < nearest:
			best = str(region["id"])
			nearest = distance
	return best


static func floating_visual_origin(area: Rect2, multiplier: float, origin: Vector2) -> Vector2:
	# Clamp only the visual base. The analog vector remains the one calculated
	# from the real finger and floating origin, even during an extreme drag.
	var sr := stick_radius(area, multiplier)
	var minimum := area.position + Vector2.ONE * sr
	var maximum := Vector2(area.get_center().x - sr, area.end.y - sr)
	return origin.clamp(minimum, maximum.max(minimum))


static func notice_rect(area: Rect2, header_bottom: float, preferred_width: float, height: float, gap: float = 8.0) -> Rect2:
	var width := minf(preferred_width, area.size.x * 0.84)
	var h := minf(height, area.size.y)
	var y := clampf(header_bottom + gap, area.position.y, area.end.y - h)
	return Rect2(Vector2(area.get_center().x - width * 0.5, y), Vector2(width, h))


static func caption_rect(area: Rect2, lane: Rect2, radar_height: float, touch_active: bool, fallback_top: float = -1.0) -> Rect2:
	if touch_active and lane.size.x < 310.0:
		# Keep the upper subtitle below actual HUD cards and event messages.
		var top := fallback_top if fallback_top >= 0.0 else area.position.y + 140.0
		return notice_rect(area, top, 620.0, 56.0, 0.0)
	var width := minf(620.0, minf(area.size.x * 0.56, lane.size.x))
	var y := maxf(area.position.y, area.end.y - maxf(0.0, radar_height) - 68.0)
	return Rect2(Vector2(lane.get_center().x - width * 0.5, y), Vector2(width, minf(58.0, area.size.y)))
