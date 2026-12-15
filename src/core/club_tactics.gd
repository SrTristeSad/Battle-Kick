class_name ClubTactics
extends RefCounted
## Fixed club identity, independent of formation, roster, division or RNG.
## Modest positional and decision biases only; the physical simulation and
## difficulty limits remain unchanged. Balanced is exactly the legacy policy.

enum { BALANCED, HIGH_PRESS, POSSESSION, COUNTER }
const NAMES := ["Equilibrado", "Pressão alta", "Posse de bola", "Contra-ataque"]
const DESCRIPTIONS := [
	"Alterna apoio ofensivo e proteção defensiva.",
	"Adianta a linha defensiva e aproxima a cobertura da pressão.",
	"Oferece apoios curtos e prioriza passes seguros.",
	"Protege o centro e busca opções profundas após recuperar a bola."
]


static func valid_style(value: Variant) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= 0.0 and float(value) < float(NAMES.size()) and floorf(float(value)) == float(value)


static func normalized_style(value: Variant) -> int:
	return int(value) if valid_style(value) else BALANCED


static func for_club(id: int) -> int:
	return posmod(id, NAMES.size())


static func adaptive_style(base_style: int, margin: int, remaining: float, duration: float, overtime: bool = false) -> int:
	# Keep the club identity until there is a meaningful score/time reason
	# to react. No random rolls or artificial attribute adjustments.
	var base_id := normalized_style(base_style)
	if overtime or not is_finite(duration) or not is_finite(remaining) or duration <= 0.0 or margin == 0:
		return base_id
	var fraction := clampf(remaining / duration, 0.0, 1.0)
	if margin < 0 and (fraction <= 1.0 / 3.0 or (margin <= -2 and fraction <= 0.5)):
		return HIGH_PRESS
	if margin > 0 and fraction <= 0.25:
		return COUNTER
	return base_id


static func title(style: int) -> String:
	return NAMES[clampi(style, 0, NAMES.size() - 1)]


static func description(style: int) -> String:
	return DESCRIPTIONS[clampi(style, 0, DESCRIPTIONS.size() - 1)]


static func defensive_depth(style: int) -> float:
	match style:
		HIGH_PRESS: return 0.10
		COUNTER: return -0.10
		_: return 0.0


static func defensive_width(style: int) -> float:
	return 0.82 if style == COUNTER else 1.0


static func cover_distance(style: int) -> float:
	match style:
		HIGH_PRESS: return 3.8
		COUNTER: return 6.0
		_: return 5.0


static func attack_depth(style: int, role: String, transition: bool) -> float:
	if style == HIGH_PRESS:
		return 0.04 if role != "FWD" else 0.0
	if style == POSSESSION and role == "FWD":
		return -0.06
	if style == COUNTER and transition and role != "DEF":
		return 0.08
	return 0.0


static func outlet_depths(style: int, ahead: bool, transition: bool) -> Array:
	if style == POSSESSION:
		return [3.5, 5.0] if ahead else [-3.0, -4.5]
	if style == COUNTER and transition and ahead:
		return [6.0, 9.0]
	return [4.0, 7.0] if ahead else [-3.0, -6.0]


static func outlet_distance(style: int, transition: bool) -> float:
	if style == POSSESSION:
		return 5.5
	if style == COUNTER and transition:
		return 9.0
	return 7.0


static func pass_adjustment(style: int, gain: float, distance: float, lane: float, space: float, transition: bool) -> float:
	# Never turn a blocked or crowded lane into an attractive option.
	if lane < 1.0 or space < 1.1:
		return 0.0
	if style == POSSESSION:
		return clampf(10.0 - distance, -8.0, 7.0) * 0.15 + minf(lane, 4.0) * 0.14
	if style == COUNTER and transition:
		return clampf(gain, -6.0, 12.0) * 0.15
	return 0.0


static func recycle_possession(style: int, distance: float, lane: float, space: float, pressure: float, return_pass: bool) -> bool:
	# Safe short outlets, not unconditional back-and-forth passing.
	return style == POSSESSION and not return_pass and distance <= 9.0 and lane >= 1.7 and space >= 1.8 and pressure < 5.0
