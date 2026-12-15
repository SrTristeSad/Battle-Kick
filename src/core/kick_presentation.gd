class_name KickPresentation
extends RefCounted
## Presentation helpers; no change to shot speed, aim, friction or attributes.

const CONTACT_EPSILON := 0.000001
const VISUAL_BALL_RADIUS := C.BALL_R * 1.18
const MAX_CONTINUOUS_DISTANCE := 3.0
const AIR_SPIN_FACTOR := 0.30
# Animation subtypes only; the existing replay anim field carries them.
enum { STYLE_PASS, STYLE_SHOT, STYLE_LOB, STYLE_CROSS, STYLE_PLACED, STYLE_FIRE, STYLE_FLICK, STYLE_FIRST_SHOT, STYLE_KEEPER_THROW }


static func kick_style(kind: String, crossed: bool = false, placed: bool = false, immediate: bool = false, held: bool = false) -> int:
	if held:
		return STYLE_KEEPER_THROW
	match kind:
		"lob": return STYLE_CROSS if crossed else STYLE_LOB
		"fire_shot": return STYLE_FIRE
		"shot":
			if immediate:
				return STYLE_FIRST_SHOT
			return STYLE_PLACED if placed else STYLE_SHOT
		"aerial": return STYLE_SHOT
		"flick": return STYLE_FLICK
	return STYLE_PASS


static func clip_for_style(style: int, preferred_shot: String) -> String:
	match style:
		STYLE_SHOT, STYLE_FIRE, STYLE_FIRST_SHOT:
			return preferred_shot
		STYLE_CROSS:
			return "Kick_Shot2" if preferred_shot == "Kick_Shot" else "Kick_Shot"
		STYLE_KEEPER_THROW:
			return "GK_Throw"
	return "Kick_Pass"


# Upper-body adjustments preserve the measured leg/ball contact in the
# existing clips. X = pitch, Y = arm spread, Z = shoulder rotation.
static func style_pose(style: int) -> Vector3:
	match style:
		STYLE_LOB: return Vector3(-0.16, 0.28, 0.0)
		STYLE_CROSS: return Vector3(-0.09, 0.38, 0.12)
		STYLE_PLACED: return Vector3(0.07, 0.12, 0.0)
		STYLE_FIRE: return Vector3(0.20, 0.35, 0.18)
		STYLE_FLICK: return Vector3(-0.12, 0.16, 0.0)
		STYLE_FIRST_SHOT: return Vector3(0.12, 0.25, 0.0)
	return Vector3.ZERO


static func style_weight(remaining: float) -> float:
	if remaining > C.KICK_RECOVERY_TIME:
		return 1.0 - smoothstep(0.0, C.KICK_WINDUP, remaining - C.KICK_RECOVERY_TIME)
	return smoothstep(0.0, C.KICK_RECOVERY_TIME, maxf(remaining, 0.0))


static func windup_finished(remaining: float) -> bool:
	return remaining <= CONTACT_EPSILON


static func feedback_strength(field: int, speed: float) -> float:
	var lo := C.SHOT_MIN if field == C.FIELD_COURT else C.STREET_SHOT_MIN
	var hi := C.SHOT_MAX if field == C.FIELD_COURT else C.STREET_SHOT_MAX
	return clampf((speed - lo) / maxf(hi - lo, 0.01), 0.0, 1.0)


static func impact_position(event: Dictionary, fallback: Vector3) -> Vector3:
	var at: Variant = event.get("position", fallback)
	return at if at is Vector3 and at.is_finite() else fallback


static func impact_velocity(event: Dictionary, fallback: Vector3) -> Vector3:
	var velocity: Variant = event.get("velocity", fallback)
	return velocity if velocity is Vector3 and velocity.is_finite() else fallback


static func state_time(previous: Vector4, state: int, current: float, fraction: float) -> float:
	if int(previous.w) != state:
		return current
	# A ball is already travelling during the release tick. Sample contact,
	# not a backswing interpolated from the preceding wind-up frame.
	if state == C.ST_KICK and previous.z > C.KICK_RECOVERY_TIME + CONTACT_EPSILON and current <= C.KICK_RECOVERY_TIME:
		return current
	return lerpf(previous.z, current, clampf(fraction, 0.0, 1.0))


static func ball_rotation(from: Vector3, to: Vector3, dt: float, held: bool = false) -> Quaternion:
	if dt <= 0.0 or held:
		return Quaternion.IDENTITY
	var delta := to - from
	if not delta.is_finite() or delta.length() > MAX_CONTINUOUS_DISTANCE:
		return Quaternion.IDENTITY
	var horizontal := Vector3(delta.x, 0.0, delta.z)
	var distance := horizontal.length()
	if distance < 0.00001:
		return Quaternion.IDENTITY
	var axis := Vector3.UP.cross(horizontal / distance).normalized()
	var airborne := maxf(from.y, to.y) > C.BALL_R + 0.045
	var factor := AIR_SPIN_FACTOR if airborne else 1.0
	return Quaternion(axis, distance / VISUAL_BALL_RADIUS * factor)


# Live presentation cuts immediately to a restart/teleport, just as replay
# sampling avoids blending discontinuous positions. Physics is untouched.
static func live_ball_position(previous: Vector3, current: Vector3, fraction: float, continuous: bool) -> Vector3:
	if not continuous or previous.distance_to(current) > MAX_CONTINUOUS_DISTANCE:
		return current
	return previous.lerp(current, clampf(fraction, 0.0, 1.0))


static func player_blend(previous: Vector2, current: Vector2, fraction: float, continuous: bool) -> float:
	return clampf(fraction, 0.0, 1.0) if continuous and previous.distance_to(current) <= 2.5 else 1.0
