class_name MatchIntroPlan
extends RefCounted
## Presentation-only timing and positions. No simulation ticks or RNG.

const REGULAR_SECONDS := 4.4
const FEATURED_SECONDS := 5.4
const OVERVIEW_SECONDS := 0.65
const ENTRY_START := 0.40
const ENTRY_END_MARGIN := 0.45


static func enabled(sim: MatchSim, settings: Dictionary, config: Dictionary = {}) -> bool:
	return bool(config.get("intro", settings.get("match_intro", true))) and not sim.practice and not sim.humans.is_empty()


static func feature(config: Dictionary) -> String:
	if bool(config.get("career_final", false)):
		return "GRANDE FINAL"
	if bool(config.get("career_rivalry", false)):
		return "DUELO DE RIVAIS"
	if bool(config.get("needs_winner", false)):
		return "MATA-MATA"
	return "PARTIDA"


static func duration(config: Dictionary) -> float:
	return REGULAR_SECONDS if feature(config) == "PARTIDA" else FEATURED_SECONDS


static func shot_team(elapsed: float, seconds: float) -> int:
	if elapsed < OVERVIEW_SECONDS:
		return -1
	return 0 if elapsed < (seconds + OVERVIEW_SECONDS) * 0.5 else 1


static func entry_offset(final_position: Vector2, attack_direction: float, half_length: float) -> Vector2:
	# Enter from one's own half, using a short common translation instead
	# of inventing a tunnel or moving actors across the opposing lineup.
	var available := half_length - C.PLAYER_R - 0.12 + final_position.x * attack_direction
	return Vector2(-attack_direction * clampf(available, 0.0, 3.6), 0.0)


static func entry_sample(final_position: Vector2, offset: Vector2, elapsed: float, seconds: float) -> Vector3:
	var travel := maxf(0.1, seconds - ENTRY_END_MARGIN - ENTRY_START)
	var t := clampf((elapsed - ENTRY_START) / travel, 0.0, 1.0)
	var weight := smoothstep(0.0, 1.0, t)
	var pos := final_position + offset * (1.0 - weight)
	var speed := offset.length() * 6.0 * t * (1.0 - t) / travel
	# x/y are pitch coordinates, z is instantaneous animation speed.
	return Vector3(pos.x, pos.y, speed)
