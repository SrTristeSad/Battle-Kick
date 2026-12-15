class_name C
extends RefCounted
## Every tuning number of the match engine lives here.
## World axes: x = pitch length (goal to goal), z = width, y = up.
## Ground positions are Vector2(x, z).

const TICK := 1.0 / 60.0

# Arena (inner faces of the boards)
const HX := 24.0             # 48 x 29 m: room for six a side to spread and pass
const HZ := 14.5
const CORNER_R := 3.5
const GOAL_HW := 2.6
const GOAL_H := 2.3
const GOAL_DEPTH := 1.6
const NET_TOP_DEPTH := 0.6     # roof of the net before it slopes down to the ground
const POST_R := 0.08
const BOX_DEPTH := 7.0      # penalty box depth from the goal line
const BOX_HW := 7.5         # penalty box half width

# Field type is independent of combat rules.
enum { FIELD_COURT, FIELD_STREET }
const FIELD_NAMES := ["Fut Fight", "Gozinho"]
# Legacy saved field IDs (1/2) both migrate to the same street rules.
const FIELD_SANDALS := FIELD_STREET
const FIELD_STONES := 2
enum { SURFACE_ASPHALT, SURFACE_DIRT }
enum { MARKER_SANDAL, MARKER_STONE }
enum { SANDALS_LEFT, STONES_LEFT }

# A neighborhood street, not a full sports court.
const STREET_HX := 14.0
const STREET_HZ := 5.0  # ten metre carriageway, all used for football
const STREET_PLAYERS := 3
const STREET_FORMATION := [["DEF", -0.60, 0.0], ["MID", -0.18, -0.56], ["FWD", 0.40, 0.56]]

static func field_half_length(field: int) -> float:
	return HX if field == FIELD_COURT else STREET_HX


static func field_half_width(field: int) -> float:
	return HZ if field == FIELD_COURT else STREET_HZ

static func normalize_field(field: int) -> int:
	return FIELD_STREET if field == FIELD_STREET or field == FIELD_STONES else FIELD_COURT


static func marker_layout(seed_value: int, orientation: int = -1) -> Array[int]:
	var local_rng := RandomNumberGenerator.new()
	local_rng.seed = seed_value ^ 87421
	var choice := local_rng.randi_range(SANDALS_LEFT, STONES_LEFT) if orientation < 0 else clampi(orientation, SANDALS_LEFT, STONES_LEFT)
	# Each goal has a matched pair. The two ends always use different objects.
	var first := MARKER_SANDAL if choice == SANDALS_LEFT else MARKER_STONE
	var markers: Array[int] = [first, first, 1 - first, 1 - first]
	return markers


const IMPROVISED_GOAL_HW := 0.75
const IMPROVISED_GOAL_H := 0.8
const FIELD_RESTART_DELAY := 0.85
enum { EXIT_NONE, EXIT_SIDE, EXIT_END }
enum { RESTART_NONE, RESTART_SIDE, RESTART_CLEARANCE, RESTART_CORNER }
const STREET_RESTART_INSET := 0.85
const STREET_RESTART_CLEARANCE := 2.0

# Cars can interrupt live matches only on improvised open fields.
const TRAFFIC_MIN_INTERVAL := 28.0
const TRAFFIC_MAX_INTERVAL := 48.0
const TRAFFIC_CLEAR_TIME := 1.25
const TRAFFIC_DRIVE_TIME := 6.0
const TRAFFIC_RETURN_TIME := 1.0
const TRAFFIC_TOTAL_TIME := TRAFFIC_CLEAR_TIME + TRAFFIC_DRIVE_TIME + TRAFFIC_RETURN_TIME
const TRAFFIC_END_X := STREET_HX + 6.5
const TRAFFIC_LANE_OFFSET := 2.5
const TRAFFIC_DOUBLE_CHANCE := 0.45
const TRAFFIC_CLEARANCE := STREET_HZ + 0.8
const TRAFFIC_CLEAR_RADIUS := STREET_HZ + 2.0
const ASPHALT_ROLL_DECEL := 3.5
const DIRT_ROLL_DECEL := 5.6
const ASPHALT_FLOOR_REST := 0.60
const DIRT_FLOOR_REST := 0.42


static func goal_half_width(field: int) -> float:
	return GOAL_HW if field == FIELD_COURT else IMPROVISED_GOAL_HW


static func goal_height(field: int) -> float:
	return GOAL_H if field == FIELD_COURT else IMPROVISED_GOAL_H


# Ball
const BALL_R := 0.15
const GRAVITY := 13.0
const BALL_AIR_DRAG := 0.10
const BALL_ROLL_DECEL := 4.2
const BALL_FLOOR_REST := 0.55
const BALL_WALL_REST := 0.72
const BALL_NET_REST := 0.15
const BALL_MAX_SPEED := 34.0

# Players
const PLAYER_R := 0.42
const PLAYER_ACCEL := 30.0
const BASE_SPEED := 4.6
const SPEED_PER_STAT := 0.19      # speed 5 -> 5.6 m/s, 10 -> 6.5, 15 -> 7.5, 20 -> 8.4
const ACCEL_PER_STAT := 0.6
# Human input response: more deliberate stops and sharper cuts without raising top speed.
const CONTROL_BRAKE_MUL := 1.45
const CONTROL_TURN_MUL := 1.30
const CARRY_SPEED_MUL := 0.84     # running with the ball is clearly slower than the pass
const CONTROL_DIST := 0.72
# A small reception margin for an intended human teammate, only after
# ordinary physical interception candidates have been considered.
const CONTROL_PASS_RECEIVE_MARGIN := 0.12
const CONTROL_MAX_Y := 0.9
const DRIBBLE_OFFSET := 0.58
const COURT_DRIBBLE_RUN := 0.75
const COURT_DRIBBLE_LATERAL := 0.065
const CONTROL_BALL_MAX_REACH := 0.92
const CONTROL_BALL_LEAD := 0.8
const CONTROL_BALL_CORRECTION := 0.55
# Street footwork is tuned independently of the six-a-side court.
const STREET_DRIBBLE_CLOSE := 0.47
const STREET_DRIBBLE_RUN := 0.69
const STREET_DRIBBLE_LATERAL := 0.095
const STREET_SHIELD_OFFSET := 0.48
const STREET_SHIELD_THREAT := 2.2
const STREET_SHIELD_STEAL_MUL := 0.35
const STREET_BODY_STEAL_MUL := 0.62
const STREET_PASS_MIN := 7.0
const STREET_PASS_MAX := 18.0
const STREET_PASS_DISTANCE := 1.05
const TOUCH_COOLDOWN := 0.28
const STEAL_RATE := 2.4           # per second at equal tackle/control
const STEAL_DIST := 0.95
const SLIDE_SPEED := 10.5
const SLIDE_TIME := 0.5
const SLIDE_RECOVER := 0.45
const SLIDE_REACH := 0.75
const DOWN_TIME := 1.3
const BICYCLE_LANDING_TIME := 0.45
# Visual subtypes recorded in the existing state/anim replay fields.
const DOWN_BICYCLE := 1
const STAGGER_EMPOWERED := 1
const BUFFER_TIME := 0.42
const AERIAL_REACH := 1.45
const AERIAL_MIN_Y := 0.45
const AERIAL_MAX_Y := 2.7
const HEADER_MIN_Y := 1.45
const AERIAL_TIME := 0.6

# Street combat (only active in street mode)
# Original directional skill burst. Resistance is shared with combat so the
# player cannot spam dribbles, attacks and guard at full effectiveness.
const SKILL_COST := 9.0
const SKILL_TIME := 0.25
const SKILL_COOLDOWN := 0.85
const SKILL_SPEED_MUL := 1.35
const STREET_SKILL_SPEED_MUL := 1.20
const SKILL_STEAL_MUL := 0.40
const COMBAT_MAX := 100.0
const COMBAT_HIT := 34.0
const COMBAT_BLOCK_MUL := 0.25
const COMBAT_COST := 12.0
const COMBAT_REGEN := 15.0
const COMBAT_REGEN_DELAY := 1.1
const COMBAT_REACH := 1.65
const COMBAT_COOLDOWN := 0.65
const COMBAT_GRACE := 0.85
const COMBAT_KNOCKBACK := 3.0
# Short reactions leave a recovery window instead of allowing continuous stun.
const COMBAT_STAGGER_TIME := 0.20
const COMBAT_STRONG_STAGGER_TIME := 0.28
const COMBAT_HIT_GRACE := 0.38
const COMBAT_STAGGER_PUSH := 1.4

# Supernatural abilities (per-player, independent of resistance).
enum { POWER_STRENGTH, POWER_SPEED, POWER_FIRE }
const POWER_NAMES := ["SUPERFORÇA", "SUPERVELOCIDADE", "CHUTE DE FOGO"]
const POWER_MAX := 100.0
const POWER_START := 50.0
const POWER_COST := 40.0
const POWER_CD := 8.0
const POWER_STRENGTH_TIME := 4.0
const POWER_SPEED_TIME := 3.0
const POWER_DAMAGE_MUL := 1.7
const POWER_SPEED_MUL := 1.5
const POWER_FIRE_SPEED := 33.0
const STREET_POWER_DAMAGE_MUL := 1.35
const STREET_POWER_SPEED_MUL := 1.25
const STREET_POWER_FIRE_SPEED := 25.0
const STREET_POWER_STRENGTH_TIME := 3.0
const STREET_POWER_SPEED_TIME := 2.0
const STREET_SHOT_MIN := 14.0
const STREET_SHOT_MAX := 21.0
const POWER_PASS_GAIN := 12.0
const POWER_TACKLE_GAIN := 15.0
const POWER_SAVE_GAIN := 20.0

# Street AI: tactical distances and risk limits.
const AI_COMBAT_MIN_RESISTANCE := 28.0
const AI_COMBAT_GUARD_RESISTANCE := 65.0
const AI_COMBAT_ATTACK_DIST := 1.5
const AI_SPEED_CHASE_MIN := 4.0
const AI_SPEED_CHASE_MAX := 13.0
const AI_FIRE_SHOT_RANGE := 19.0

# Kicks
const SHOT_MIN := 19.0
const SHOT_MAX := 30.0
const SHOT_CHARGE_TIME := 0.5
const PASS_MIN := 11.0
const PASS_MAX := 24.0
const CONTROL_PASS_LEAD_TIME := 1.15
const CONTROL_PASS_LEAD_COURT := 3.5
const CONTROL_PASS_LEAD_STREET := 2.2
const LOB_SPEED_H := 13.0
const LOB_ARRIVE_Y := 0.9      # a lob drops to chest height at the receiver
const CHEST_MAX_Y := 1.55      # the intended receiver can control a dropping ball up to here
const KICK_WINDUP := 0.1       # backswing before the foot meets the ball
const KICK_RECOVERY_TIME := 0.22 # follow-through before returning to locomotion

# Keeper
const GK_LINE_OFFSET := 0.7
const GK_REACH := 0.85
const GK_DIVE_REACH := 1.9
const GK_HOLD_TIME := 0.9
const GK_DIVE_TIME := 0.8
const GK_RECOVER_TIME := 0.40

# Match flow
const KICKOFF_DELAY := 1.2
const GOAL_PAUSE := 3.0
# Celebration animation subtypes; the original 0–2 choices are unchanged.
const CELEBRATE_SUPPORT := 3
const CELEBRATE_DISAPPOINT := 4
const CELEBRATE_OWN_GOAL := 5
const CELEBRATE_FIST := 6
const CELEBRATE_ARMS := 7
const REPLAY_SECONDS := 5.0
const SETPIECE_DELAY := 1.6
const PENALTY_SPOT := 4.2
const WALL_DIST := 4.0

# Player states
enum { ST_RUN, ST_SLIDE, ST_RECOVER, ST_DOWN, ST_AERIAL, ST_DIVE, ST_KICK, ST_CELEBRATE, ST_HOLD, ST_STAGGER }

# Actions (buttons)
enum { ACT_NONE, ACT_PASS, ACT_SHOOT, ACT_LOB, ACT_AERIAL }

# Phases
enum { PH_KICKOFF, PH_PLAY, PH_GOAL, PH_FULLTIME, PH_SETPIECE, PH_TRAFFIC }

const STAT_KEYS := ["spd", "sht", "pas", "tkl", "kep"]
const STAT_NAMES := {"spd": "Velocidade", "sht": "Chute", "pas": "Passe", "tkl": "Desarme", "kep": "Defesa"}
const STAT_SHORT := {"spd": "VEL", "sht": "CHU", "pas": "PAS", "tkl": "DES", "kep": "GOL"}
const RESULT_NAMES := {"goals": "GOLS", "assists": "ASSISTÊNCIAS", "tackles": "DESARMES", "saves": "DEFESAS"}


static func role_name(role: String) -> String:
	match role:
		"GK": return "GOL"
		"DEF": return "ZAG"
		"MID": return "MEI"
		"FWD": return "ATA"
	return role
const STAT_MAX := 20
const STAT_MIN := 1


static func stat01(v: int) -> float:
	return clampf((float(v) - 1.0) / 19.0, 0.0, 1.0)


static func v3(p: Vector2, y: float = 0.0) -> Vector3:
	return Vector3(p.x, y, p.y)


static func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
