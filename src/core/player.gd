class_name SimPlayer
extends RefCounted
## One footballer on the pitch: kinematics, state machine, buffered input.

var index: int = 0            # global index in MatchSim.players
var team: int = 0             # 0 or 1
var slot: int = 0             # 0 = keeper, 1..5 formation slot
var role: String = "MID"
var data: PlayerData

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var facing := Vector2.RIGHT
var state: int = C.ST_RUN
var state_t: float = 0.0       # time left in the current timed state
var anim: int = 0              # sub-animation id (aerial kind, celebration kind, dive side)
var touch_cd: float = 0.0      # cannot touch the ball while > 0 (just kicked it)
var human: int = -1            # human controller id, -1 = AI
var slide_done: bool = false    # slide already hit something
var steal_guard: float = 0.0    # fresh owner cannot be robbed while > 0
var active: bool = true        # false = not on the pitch (practice mode)

# Street combat: resistance doubles as the attack resource.
var resistance := C.COMBAT_MAX
var combat_cd := 0.0
var combat_regen_t := 0.0
var combat_guard_t := 0.0
var blocking := false
var skill_t := 0.0
var skill_cd := 0.0
var skill_dir := Vector2.ZERO
var skill_kind := SkillTechnique.LEGACY
var skill_origin := Vector2.RIGHT
var skill_side := 1.0
var skill_dribble := false
var control_move := Vector2.ZERO
var dribble_phase := 0.0
var pressure_bias := Vector2.ZERO # ordinary controlled footwork, metres
var power_kind := C.POWER_STRENGTH
var power_energy := C.POWER_START
var power_cd := 0.0
var power_t := 0.0
var street_power_scale := false


func power_tick(dt: float) -> void:
	power_cd = maxf(0.0, power_cd - dt)
	power_t = maxf(0.0, power_t - dt)


func gain_power(amount: float) -> void:
	power_energy = clampf(power_energy + amount, 0.0, C.POWER_MAX)


func combat_tick(dt: float) -> void:
	if skill_t > 0.0:
		skill_t = maxf(0.0, skill_t - dt)
		if skill_t <= 0.0:
			cancel_skill()
	skill_cd = maxf(0.0, skill_cd - dt)
	combat_cd = maxf(0.0, combat_cd - dt)
	combat_regen_t = maxf(0.0, combat_regen_t - dt)
	if state != C.ST_DOWN:
		combat_guard_t = maxf(0.0, combat_guard_t - dt)
	if combat_regen_t <= 0.0 and state == C.ST_RUN and not blocking and skill_t <= 0.0:
		resistance = minf(C.COMBAT_MAX, resistance + C.COMBAT_REGEN * dt)
	if state != C.ST_RUN:
		blocking = false


func combat_protected() -> bool:
	return not active or state == C.ST_DOWN or combat_guard_t > 0.0 or (is_gk() and state == C.ST_HOLD)


# Buffered action (press before the ball arrives = first-time action)
var buf_action: int = C.ACT_NONE
var buf_t: float = 0.0
var buf_dir := Vector2.ZERO
var buf_touch := -1 # human intent belongs to this ball contact, not a later rebound
var buf_possession := false # queued carrier action, not a first-time contact

# Shot charge (human hold)
var charge_t: float = -1.0

# AI memory
var think_t: float = 0.0
var ai_run_dir := Vector2.ZERO # cached dribble decision between reaction ticks
var ai_attack_target := -1
var ai_attack_seen_tick := -1
var ai_attack_last_tick := -2
var ai_guard_until_tick := -1
var ai_guard_next_tick := -1
var ai_target := Vector2.ZERO
var ai_intent: int = 0

# Kick wind-up: the ball leaves the foot when kick_t runs out
var kick_t: float = 0.0
var pending_v := Vector3.ZERO
var pending_kind := ""

# Keeper
var gk_hold_t: float = 0.0
var gk_tried_shot: int = -1
var gk_read_touch: int = -1      # touch the read error below belongs to
var gk_read_tick: int = -1
var gk_manual_buffer := 0.0
var gk_manual_side := 0
var gk_dive_touch: int = -1
var gk_read_err: float = 0.0     # how far off the keeper reads the shot (metres along the line)


func cancel_skill() -> void:
	skill_t = 0.0
	skill_kind = SkillTechnique.LEGACY
	skill_origin = Vector2.RIGHT
	skill_side = 1.0
	skill_dribble = false


func clear_footwork() -> void:
	control_move = Vector2.ZERO
	dribble_phase = 0.0
	pressure_bias = Vector2.ZERO


func clear_combat_read() -> void:
	ai_attack_target = -1
	ai_attack_seen_tick = -1
	ai_attack_last_tick = -2
	ai_guard_until_tick = -1
	ai_guard_next_tick = -1


func max_speed() -> float:
	var base := C.BASE_SPEED + float(data.stat("spd")) * C.SPEED_PER_STAT
	return base * (C.STREET_POWER_SPEED_MUL if street_power_scale else C.POWER_SPEED_MUL) if power_kind == C.POWER_SPEED and power_t > 0.0 else base


func strength_multiplier() -> float:
	return C.STREET_POWER_DAMAGE_MUL if street_power_scale else C.POWER_DAMAGE_MUL


func accel() -> float:
	## Quick players also get going quicker: 24 m/s² (speed 1) .. 36 m/s² (speed 20).
	return C.PLAYER_ACCEL + (float(data.stat("spd")) - 10.0) * C.ACCEL_PER_STAT


func is_gk() -> bool:
	return slot == 0


func can_act() -> bool:
	return active and (state == C.ST_RUN or state == C.ST_HOLD)


func can_touch() -> bool:
	return active and touch_cd <= 0.0 and (state == C.ST_RUN or state == C.ST_HOLD or state == C.ST_SLIDE or state == C.ST_DIVE)


func set_state(s: int, t: float, sub: int = 0) -> void:
	if s != C.ST_RUN:
		cancel_skill()
		clear_footwork()
	if s != C.ST_KICK:
		kick_t = 0.0
	state = s
	state_t = t
	anim = sub


func stagger_from_hit(direction: Vector2, empowered: bool) -> bool:
	# Do not replace aerial, slide, dive or knockdown animation states.
	if state not in [C.ST_RUN, C.ST_KICK]:
		return false
	set_state(C.ST_STAGGER, C.COMBAT_STRONG_STAGGER_TIME if empowered else C.COMBAT_STAGGER_TIME, C.STAGGER_EMPOWERED if empowered else 0)
	blocking = false
	charge_t = -1.0
	clear_buffer()
	pending_kind = ""
	pending_v = Vector3.ZERO
	combat_guard_t = maxf(combat_guard_t, C.COMBAT_HIT_GRACE)
	vel = direction.normalized() * C.COMBAT_STAGGER_PUSH
	return true


func knock_down() -> void:
	power_t = 0.0
	combat_guard_t = C.COMBAT_GRACE
	blocking = false
	set_state(C.ST_DOWN, C.DOWN_TIME)
	pending_kind = ""
	pending_v = Vector3.ZERO
	vel *= 0.3
	clear_buffer()
	charge_t = -1.0


func clear_buffer() -> void:
	gk_manual_buffer = 0.0
	gk_manual_side = 0
	buf_action = C.ACT_NONE
	buf_t = 0.0
	buf_dir = Vector2.ZERO
	buf_touch = -1
	buf_possession = false


func buffer(action: int, dir: Vector2, contact: int = -1, possession: bool = false) -> void:
	buf_action = action
	buf_t = C.BUFFER_TIME
	buf_dir = dir
	buf_touch = contact
	buf_possession = possession


func buffer_valid(contact: int, owner: int) -> bool:
	if buf_action == C.ACT_NONE or buf_t <= 0.0:
		return false
	# Unbound AI / legacy buffers retain their original rules.
	if buf_touch < 0:
		return true
	return buf_touch == contact and (owner == index if buf_possession else owner < 0)


func steer(desired: Vector2, dt: float, speed_mul: float = 1.0, response_mul: float = 1.0) -> void:
	## Accelerates toward desired velocity (desired is a velocity, not a direction).
	var maxv := max_speed() * speed_mul
	if desired.length() > maxv:
		desired = desired.normalized() * maxv
	var dv := desired - vel
	var step := accel() * maxf(dt, 0.0) * response_mul
	if dv.length() > step:
		dv = dv.normalized() * step
	vel += dv


func steer_controlled(desired: Vector2, dt: float) -> void:
	# Keep AI and special movement tuning unchanged.
	steer(desired, dt, 1.0, DribbleControl.steering_response(vel, desired))


func update_facing(dt: float) -> void:
	if vel.length() > 0.4:
		var target := vel.normalized()
		var a := facing.angle_to(target)
		var turn := 14.0 * dt
		facing = facing.rotated(clampf(a, -turn, turn)).normalized()
