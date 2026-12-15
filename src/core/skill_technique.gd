class_name SkillTechnique
extends RefCounted
## Directional variants of the existing skill button, not separate powers.
## All variants retain the original cost, cooldown and maximum burst speed.
enum { LEGACY, BURST, CUT, TURN, STEP_OVER }
const NAMES := ["Finta", "Arrancada", "Corte lateral", "Giro de retorno", "Pedalada"]


static func choose(facing: Vector2, input: Vector2, has_ball: bool, human: bool) -> int:
	if not human:
		return LEGACY
	if not has_ball:
		return BURST
	if input.length() <= 0.2:
		return STEP_OVER
	var alignment := facing.normalized().dot(input.normalized())
	if alignment <= -0.55:
		return TURN
	if alignment < 0.65:
		return CUT
	return BURST


static func name_for(kind: int) -> String:
	return str(NAMES[clampi(kind, LEGACY, STEP_OVER)])


static func side_for(facing: Vector2, direction: Vector2, slot: int) -> float:
	# Keep the sign convention of the original rig and receive events.
	var side := facing.orthogonal().dot(direction)
	return signf(side) if absf(side) > 0.05 else (1.0 if slot % 2 == 0 else -1.0)


static func progress(remaining: float) -> float:
	return 1.0 - clampf(remaining / C.SKILL_TIME, 0.0, 1.0)


static func speed_factor(kind: int, remaining: float) -> float:
	var phase := smoothstep(0.0, 0.72, progress(remaining))
	match kind:
		CUT:
			return lerpf(0.85, 1.0, phase)
		TURN:
			return lerpf(0.70, 1.0, phase)
		STEP_OVER:
			return lerpf(0.50, 1.0, phase)
	return 1.0


static func target(p: SimPlayer) -> Vector2:
	var phase := progress(p.skill_t)
	var direction := p.skill_dir.normalized()
	var forward := direction * 0.43
	var wave := sin(PI * phase)
	match p.skill_kind:
		CUT:
			forward += direction.orthogonal() * (0.12 * p.skill_side * wave)
		TURN:
			var origin := p.skill_origin.normalized()
			var angle := origin.angle_to(direction)
			if absf(absf(angle) - PI) <= 0.0001:
				angle = p.skill_side * PI
			forward = origin.rotated(angle * smoothstep(0.0, 1.0, phase)) * 0.43
		STEP_OVER:
			forward = direction * lerpf(0.34, 0.43, phase)
			forward += direction.orthogonal() * (0.12 * p.skill_side * sin(TAU * phase))
	return p.pos + forward


static func sample_valid(kind: int, remaining: float, state: int, active: bool) -> bool:
	return active and state == C.ST_RUN and remaining > 0.0 and kind >= LEGACY and kind <= STEP_OVER
