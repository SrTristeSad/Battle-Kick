class_name IndividualTactics
extends RefCounted
## Soft positional instructions for the five outfield lineup slots.
## Urgent ball reception, marking, press/cover and human commands keep priority.

enum { NORMAL, HOLD, ADVANCE, WIDE }
const NAMES := ["Equilibrado", "Ficar atrás", "Apoiar ataque", "Abrir pelas alas"]
const SLOT_COUNT := 5


static func defaults() -> Array:
	return [NORMAL, NORMAL, NORMAL, NORMAL, NORMAL]


static func valid(value: Variant) -> bool:
	if not value is Array or value.size() != SLOT_COUNT:
		return false
	for entry in value:
		if not (entry is int or entry is float) or not is_finite(float(entry)) or float(entry) < 0.0 or float(entry) >= float(NAMES.size()) or floorf(float(entry)) != float(entry):
			return false
	return true


static func normalized(value: Variant) -> Array:
	if not valid(value):
		return defaults()
	var result := []
	for entry in value:
		result.append(int(entry))
	return result


static func attack_depth(order: int) -> float:
	match order:
		HOLD: return -0.11
		ADVANCE: return 0.10
		_: return 0.0


static func defensive_depth(order: int) -> float:
	return -0.06 if order == HOLD else 0.0


static func attacking_width(order: int, width: float, slot: int) -> float:
	if order != WIDE:
		return 0.0
	# Central slots choose a stable side; avoid oscillating between wings.
	var direction := signf(width) if absf(width) > 0.01 else (-1.0 if slot % 2 == 1 else 1.0)
	return direction * 2.1


static func outlet_bias(order: int, ahead: bool, lateral: float, lane: float, clearance: float) -> float:
	# Do not reward a crowded/blocked lane; the holding preference can
	# discourage a risky forward run even if no other outlet is available.
	if order == HOLD and ahead:
		return -1.8
	if lane < 1.0 or clearance < 1.1:
		return 0.0
	match order:
		HOLD: return 0.65
		ADVANCE: return 1.1 if ahead else -0.55
		WIDE: return minf(absf(lateral), 8.0) * 0.16
		_: return 0.0
