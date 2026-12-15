class_name MatchLayout
extends RefCounted
## Shared layout arithmetic for drawing, hit-testing and the match HUD.
## Coordinates are logical viewport units, inside the existing safe rectangle.

const CLASSIC := "classic"
const COMPACT := "compact"
const HIT_PADDING := 1.12
const CUSTOM_ACTIONS := ["shoot", "pass", "lob", "aerial", "switch", "attack", "block", "power", "skill"]
const OFFSET_LIMIT := 8.0
const SIZE_MIN := 0.75
const SIZE_MAX := 1.40
const OPACITY_MIN := 0.30
const OPACITY_MAX := 0.85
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


static func _default_buttons(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT) -> Array[Dictionary]:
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


# JSON-safe offsets in units of the fitted primary radius, relative to the
# preset's original anchors. No absolute screen pixels are persisted.
static func sanitize_profile(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary:
		return clean
	for id: String in CUSTOM_ACTIONS:
		var value: Variant = raw.get(id)
		if not value is Array or value.size() != 2:
			continue
		if not (value[0] is float or value[0] is int) or not (value[1] is float or value[1] is int):
			continue
		var x := float(value[0])
		var y := float(value[1])
		if not is_finite(x) or not is_finite(y) or absf(x) > OFFSET_LIMIT or absf(y) > OFFSET_LIMIT:
			continue
		if absf(x) > 0.0001 or absf(y) > 0.0001:
			clean[id] = [x, y]
	return clean


static func sanitize_offsets(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary:
		return clean
	for mode: String in [COMPACT, CLASSIC]:
		var profile := sanitize_profile(raw.get(mode))
		if not profile.is_empty():
			clean[mode] = profile
	return clean


static func offsets_for(settings: Dictionary, mode: String) -> Dictionary:
	var profiles := sanitize_offsets(settings.get("touch_button_offsets", {}))
	return profiles.get(preset(mode), {})


# Separate style preferences preserve legacy position arrays unchanged.
static func sanitize_styles(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary:
		return clean
	for id: String in CUSTOM_ACTIONS:
		var value: Variant = raw.get(id)
		if not value is Dictionary:
			continue
		var style := {}
		for key: String in ["scale", "opacity"]:
			var amount: Variant = value.get(key)
			if not (amount is int or amount is float) or not is_finite(float(amount)):
				continue
			var number := float(amount)
			if key == "scale" and number >= SIZE_MIN and number <= SIZE_MAX and not is_equal_approx(number, 1.0):
				style[key] = number
			elif key == "opacity" and number >= OPACITY_MIN and number <= OPACITY_MAX:
				style[key] = number
		if not style.is_empty():
			clean[id] = style
	return clean


static func sanitize_style_profiles(raw: Variant) -> Dictionary:
	var clean := {}
	if not raw is Dictionary:
		return clean
	for mode: String in [COMPACT, CLASSIC]:
		var profile := sanitize_styles(raw.get(mode))
		if not profile.is_empty():
			clean[mode] = profile
	return clean


static func styles_for(settings: Dictionary, mode: String) -> Dictionary:
	var profiles := sanitize_style_profiles(settings.get("touch_button_styles", {}))
	return profiles.get(preset(mode), {})


static func button_opacity(region: Dictionary, global_opacity: float) -> float:
	return clampf(float(region.get("opacity", global_opacity)), OPACITY_MIN, OPACITY_MAX)


static func _apply_opacity(regions: Array[Dictionary], styles: Dictionary) -> Array[Dictionary]:
	for region in regions:
		var style: Dictionary = styles.get(region["id"], {})
		if style.has("opacity"):
			region["opacity"] = style["opacity"]
	return regions


static func _custom_positions(area: Rect2, multiplier: float, combat: bool, mode: String, offsets: Dictionary, styles: Dictionary = {}) -> Array[Dictionary]:
	var result := _default_buttons(area, multiplier, combat, mode)
	var r := action_radius(area, multiplier, combat, mode)
	var altered := {}
	for region in result:
		var id: String = region["id"]
		var style: Dictionary = styles.get(id, {})
		if not offsets.has(id) and not style.has("scale"):
			continue
		altered[id] = true
		var at: Vector2 = region["at"]
		if offsets.has(id):
			var v: Array = offsets[id]
			at += Vector2(float(v[0]), float(v[1])) * r
		region["radius"] = float(region["radius"]) * float(style.get("scale", 1.0))
		var hit := float(region["radius"]) * HIT_PADDING
		# Keep custom controls in the lower-right action zone. The upper
		# HUD, pause button, and left movement area remain reserved.
		var allowed := Rect2(Vector2(area.get_center().x, area.position.y + area.size.y * 0.38),
			Vector2(area.size.x * 0.5, area.size.y * 0.62))
		if not allowed.encloses(Rect2(at - Vector2.ONE * hit, Vector2.ONE * hit * 2.0)):
			return []
		region["at"] = at
	for i in result.size():
		for j in range(i + 1, result.size()):
			var first: Dictionary = result[i]
			var second: Dictionary = result[j]
			# Do not reject the unchanged legacy presets, whose padded hit
			# circles may slightly intersect; every moved control is checked.
			if not altered.has(first["id"]) and not altered.has(second["id"]):
				continue
			var a: Vector2 = first["at"]
			var b: Vector2 = second["at"]
			var required := (float(first["radius"]) + float(second["radius"])) * HIT_PADDING
			if a.distance_to(b) + 0.001 < required:
				return []
	return _apply_opacity(result, styles)


static func custom_fits(area: Rect2, multiplier: float, combat: bool, mode: String, offsets: Dictionary, styles: Dictionary = {}) -> bool:
	return not _custom_positions(area, multiplier, combat, mode, sanitize_profile(offsets), sanitize_styles(styles)).is_empty()


static func buttons(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT, offsets: Dictionary = {}, styles: Dictionary = {}) -> Array[Dictionary]:
	var clean := sanitize_profile(offsets)
	var appearance := sanitize_styles(styles)
	if clean.is_empty() and appearance.is_empty():
		return _default_buttons(area, multiplier, combat, mode)
	var candidate := _custom_positions(area, multiplier, combat, mode, clean, appearance)
	# Fall back as a whole for geometry; opacity is independent of hit areas.
	return candidate if not candidate.is_empty() else _apply_opacity(_default_buttons(area, multiplier, combat, mode), appearance)


static func move_button(area: Rect2, multiplier: float, combat: bool, mode: String, offsets: Dictionary, id: String, at: Vector2, styles: Dictionary = {}) -> Dictionary:
	if not CUSTOM_ACTIONS.has(id) or not at.is_finite():
		return {"ok": false, "offsets": offsets}
	var candidate := sanitize_profile(offsets)
	var r := action_radius(area, multiplier, combat, mode)
	for region in _default_buttons(area, multiplier, combat, mode):
		if region["id"] != id:
			continue
		var original: Vector2 = region["at"]
		var delta := (at - original) / r
		if absf(delta.x) > OFFSET_LIMIT or absf(delta.y) > OFFSET_LIMIT:
			return {"ok": false, "offsets": offsets}
		if delta.length() < 0.0001:
			candidate.erase(id)
		else:
			candidate[id] = [delta.x, delta.y]
		if custom_fits(area, multiplier, combat, mode, candidate, styles):
			return {"ok": true, "offsets": candidate}
		break
	return {"ok": false, "offsets": offsets}


static func resize_button(area: Rect2, multiplier: float, combat: bool, mode: String, offsets: Dictionary, styles: Dictionary, id: String, factor: float) -> Dictionary:
	if not CUSTOM_ACTIONS.has(id) or not is_finite(factor) or factor < SIZE_MIN or factor > SIZE_MAX:
		return {"ok": false, "styles": styles}
	var candidate := sanitize_styles(styles)
	var style: Dictionary = candidate.get(id, {})
	if is_equal_approx(factor, 1.0):
		style.erase("scale")
	else:
		style["scale"] = factor
	if style.is_empty():
		candidate.erase(id)
	else:
		candidate[id] = style
	if not custom_fits(area, multiplier, combat, mode, offsets, candidate):
		return {"ok": false, "styles": styles}
	return {"ok": true, "styles": candidate}


static func stick_radius(area: Rect2, multiplier: float) -> float:
	return maxf(8.0, minf(90.0 * clampf(multiplier, 0.65, 1.8), minf(area.size.y * 0.18, area.size.x * 0.125)))


static func stick_home(area: Rect2, multiplier: float) -> Vector2:
	var sr := stick_radius(area, multiplier)
	return Vector2(area.position.x + sr * 1.45, area.end.y - sr * 1.45)


static func bottom_lane(area: Rect2, multiplier: float, combat: bool, mode: String = COMPACT, offsets: Dictionary = {}, styles: Dictionary = {}) -> Rect2:
	# Reserve the visible resting stick and the inflated hit areas of all
	# right-hand actions. The radar and lower captions share this free lane.
	var left := stick_home(area, multiplier).x + stick_radius(area, multiplier) + 12.0
	var right := area.end.x
	for region in buttons(area, multiplier, combat, mode, offsets, styles):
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
