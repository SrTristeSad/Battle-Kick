class_name TackleContact
extends RefCounted
## Contact between a moving slide foot and moving targets within one tick.
## No additional reach, invulnerability or guaranteed automatic steal.

const FOOT_OFFSET := 0.50
const BODY_REACH := 0.75
const MAX_BALL_HEIGHT := 0.60
const SAME_CONTACT := 0.08
const MAX_CONTINUOUS_DISTANCE := 2.5


static func first_contact(foot_before: Vector2, foot_after: Vector2, target_before: Vector2, target_after: Vector2, radius: float) -> float:
	# Solve the relative motion segment against a circle. Returning the
	# entry fraction (not closest distance) distinguishes ball-first from
	# body-first when both contacts occur within the same physics tick.
	var delta := foot_before - target_before
	var relative := (foot_after - foot_before) - (target_after - target_before)
	var c := delta.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var a := relative.length_squared()
	if a < 0.0000001:
		return -1.0
	var b := delta.dot(relative)
	if b >= 0.0:
		return -1.0
	var discriminant := b * b - a * c
	if discriminant < 0.0:
		return -1.0
	var entry := (-b - sqrt(discriminant)) / a
	return entry if entry >= 0.0 and entry <= 1.0 else -1.0


static func continuous(previous: Vector2, current: Vector2) -> Vector2:
	return previous if previous.distance_to(current) <= MAX_CONTINUOUS_DISTANCE else current


static func ball_first(ball_time: float, body_time: float, body_is_owner: bool) -> bool:
	if ball_time < 0.0:
		return false
	if body_time < 0.0:
		return true
	return ball_time <= body_time + (SAME_CONTACT if body_is_owner else 0.0)


static func behind(offender: SimPlayer, victim: SimPlayer) -> bool:
	return (victim.pos - offender.pos).dot(victim.facing) > 0.2 and offender.facing.dot(victim.facing) > 0.4


static func access(challenger: SimPlayer, at: Vector2) -> float:
	# Soft modifiers only. A player facing away can still reach a ball,
	# but a nearby exposed foot is the more credible opportunity.
	var delta := at - challenger.pos
	var distance := delta.length()
	if distance > C.STEAL_DIST:
		return 0.0
	var alignment := challenger.facing.dot(delta / distance) if distance > 0.001 else 1.0
	var facing := lerpf(0.65, 1.0, smoothstep(-0.35, 0.65, alignment))
	var near := lerpf(1.0, 0.82, smoothstep(0.40, C.STEAL_DIST, distance))
	return facing * near
