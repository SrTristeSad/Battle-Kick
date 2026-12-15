class_name PlayerView
extends Node3D
## A footballer: CC0 Quaternius rigged character in kit colours, skeletal animations
## (locomotion, slide, falls, celebrations) plus procedural overlays for football moves.

var model: Node3D
var skel: Skeleton3D
var anim: AnimationPlayer
var overlay: PoseOverlay
var ring: MeshInstance3D
var team_ring: MeshInstance3D
var tag: Label3D
var marker: MeshInstance3D
var team_marker := false        # small kit-coloured marker over every player
var team_color := Color.WHITE
var number_label: Label3D
var cur := ""
var b := {}                    # bone name -> index
var arm_side := {}             # bone name -> +1/-1 (which side of the body, model x)
var ov_w := 0.0
var last_state := -1
var last_anim := -1
var oneshot := ""
var oneshot_t := 0.0
var oneshot_min := 0.0
var tilt := 0.0                 # sideways body tilt (keeper dive), reset every frame
var combat_swing_t := 0.0
var combat_contact := false
var combat_blocking := false
var combat_guard_recoil := 0.0
const GUARD_RECOIL_TIME := 0.18
var street_style := -1
var outfit := Looks.OUTFIT_LEGACY
var body_shape := 1
var face_shape := 1
var hair_cut := 0
var kit_materials: Array[ShaderMaterial] = []
var ability_glowing := false
var skill_visual := 0.0
var feint_side := 1.0
var feint_dribble := false
var feint_kind := SkillTechnique.LEGACY
const RECEIVE_FOOT_TIME := 0.24
const RECEIVE_CHEST_TIME := 0.32
var receive_t := 0.0
var receive_duration := RECEIVE_FOOT_TIME
var receive_chest := false
var receive_side := 1.0
var receive_strength := 0.0
var _controller_key := -999
var _controller_tint := Color.TRANSPARENT
var _controller_markers := false
var ability_fx: AbilityFx
const COMBAT_SWING_TIME := 0.32

var catch_low := false          # set by the match view before a keeper catch

# Native ground speeds of the source animations (m/s), used to match feet to motion
const JOG_SPEED := 3.3
const SPRINT_SPEED := 6.0
# Contact offsets relative to the trimmed CMU clips in CharacterLib.CMU_CLIPS.
const KICK_CONTACT := {"Kick_Pass": 0.125, "Kick_Shot": 0.125, "Kick_Shot2": 0.125, "GK_Throw": 0.35}
const KICK_CLIP_RATE := 1.25
var shot_clip := "Kick_Shot"
var visual_number := 0
var locomotion_clip := "Idle"
var compact_animation := false
var idle_animation_elapsed := 0.0
var idle_sample_ready := false
var locomotion_speed := 1.0
var stride_speed := -1.0
var ground_lift := 0.0
var rig_to_model := Transform3D.IDENTITY
var sole_indices: Array[int] = []
var sole_reference := INF
var marker_clock := 0.0
const IDLE_SAMPLE_INTERVAL := 1.0 / 30.0


func build(kit1: Color, kit2: Color, pd: PlayerData, gk_kit: Color = Color(0, 0, 0, 0), style_index: int = -1, outfit_index: int = Looks.OUTFIT_LEGACY) -> void:
	var game := get_node_or_null("/root/Game") if is_inside_tree() else null
	var low_detail: bool = game != null and game.low_graphics()
	# Street athletes use the lighter, matte body material even on PC.
	# Preserve skeleton, shape, hair and all action animation sampling.
	var compact_body: bool = low_detail or style_index >= 0
	compact_animation = compact_body
	var is_gk := gk_kit.a > 0.0
	street_style = -1 if is_gk else style_index
	outfit = outfit_index
	body_shape = clampi(pd.body_shape, 0, Looks.BODY_NAMES.size() - 1)
	face_shape = clampi(pd.face_shape, 0, Looks.FACE_NAMES.size() - 1)
	hair_cut = clampi(pd.hair, 0, Looks.HAIR_NAMES.size() - 1)
	var shirt := gk_kit if is_gk else kit1
	var shorts := Color("1f2937") if is_gk else kit2
	var socks := shorts if is_gk else kit1
	team_color = shirt
	var skin: Color = Looks.SKIN[clampi(pd.skin, 0, Looks.SKIN.size() - 1)]
	var hair_c: Color = Looks.HAIR_COLOR[clampi(pd.hair_color, 0, Looks.HAIR_COLOR.size() - 1)]
	model = CharacterLib.scene().instantiate()
	add_child(model)
	skel = CharacterLib._find(model, "Skeleton3D") as Skeleton3D
	for c in skel.get_children():
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			if mi.name.begins_with("SuperHero"):
				mi.mesh = CharacterLib.body_mesh(mi.mesh, street_style, is_gk, outfit, body_shape, face_shape)
				var kit := CharacterLib.body_material(shirt, shorts, socks, skin, is_gk, street_style, Looks.power_color(street_style), compact_body, outfit, Looks.footwear(outfit, pd.number, shirt))
				mi.material_override = kit
				kit_materials.append(kit)
			elif mi.name.begins_with("Eyebrows"):
				_tint(mi, hair_c)
	var style := Looks.hair_source(hair_cut)
	if style != "":
		_attach_hair(style, hair_c, hair_cut)
	if pd.beard > 0:
		_attach_hair("beard", hair_c)
	if low_detail:
		disable_character_shadow_casters(model)
	anim = AnimationPlayer.new()
	model.add_child(anim)
	anim.root_node = NodePath("..")
	# Advance only from pose(), using the presentation clock (including pause
	# and slow-motion replay), rather than a second independent wall clock.
	anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	anim.add_animation_library("", CharacterLib.library())
	visual_number = pd.number
	shot_clip = "Kick_Shot" if pd.number % 2 == 0 else "Kick_Shot2"
	overlay = PoseOverlay.new()
	skel.add_child(overlay)
	for n in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "Head", "thigh_l", "thigh_r", "calf_l", "calf_r", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"]:
		b[n] = skel.find_bone(n)
	b["hand_l"] = skel.find_bone("hand_l")
	b["hand_r"] = skel.find_bone("hand_r")
	# The original rig includes ankle, toe and toe-tip joints.
	rig_to_model = FootPresentation.relative_to(skel, model)
	for n: String in ["foot_l", "foot_r", "ball_l", "ball_r", "ball_leaf_l", "ball_leaf_r"]:
		b[n] = skel.find_bone(n)
		if n.begins_with("ball_") and int(b[n]) >= 0:
			sole_indices.append(int(b[n]))
	sole_reference = _sole_height(true)
	for n in ["upperarm_l", "upperarm_r", "thigh_l", "thigh_r"]:
		var gp := skel.get_bone_global_rest(b[n]).origin
		arm_side[n] = 1.0 if gp.x >= 0.0 else -1.0
	_play("Idle", 0.0)
	if is_inside_tree():
		anim.advance(0.0)
	number_label = Label3D.new()
	number_label.text = str(pd.number)
	number_label.font_size = 64
	number_label.pixel_size = 0.0028
	number_label.modulate = Color("f4f3e9") if shirt.get_luminance() < 0.50 else Color("172633")
	number_label.outline_size = 3
	number_label.outline_modulate = shirt.darkened(0.55) if shirt.get_luminance() < 0.50 else shirt.lightened(0.28)
	add_child(number_label)
	if low_detail:
		add_child(_blob_shadow())
	ring = MeshInstance3D.new()
	ring.mesh = Looks.torus(0.66, 0.78, 32, 6)
	ring.scale = Vector3(1, 0.08, 1)
	ring.position.y = 0.02
	ring.visible = false
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ring)
	team_ring = MeshInstance3D.new()
	team_ring.mesh = Looks.torus(0.47, 0.61, 24, 5)
	team_ring.scale = Vector3(1, 0.12, 1)
	team_ring.position.y = 0.026
	team_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	team_ring.hide()
	add_child(team_ring)
	marker = MeshInstance3D.new()
	marker.mesh = Looks.cone(0.24, 0.0, 0.42, 3)
	marker.position = Vector3(0, 2.2, 0)
	marker.visible = false
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(marker)
	tag = Label3D.new()
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 64
	tag.pixel_size = 0.006
	tag.outline_size = 8
	tag.position = Vector3(0, 2.72, 0)
	tag.no_depth_test = true
	tag.visible = false
	add_child(tag)


func _tint(mi: MeshInstance3D, c: Color) -> void:
	for s in mi.mesh.get_surface_count():
		var m := mi.get_active_material(s)
		if m is BaseMaterial3D:
			mi.set_surface_override_material(s, CharacterLib.hair_material(m as BaseMaterial3D, c))


func _attach_hair(key: String, c: Color, cut: int = -1) -> void:
	var inst := CharacterLib.hair_scene(key).instantiate()
	var meshes: Array = []
	_collect(inst, meshes)
	for m in meshes:
		var mi := m as MeshInstance3D
		var skin_res := mi.skin
		# The accessory is no longer owned by its temporary imported scene.
		mi.owner = null
		mi.get_parent().remove_child(mi)
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		mi.skin = skin_res
		if mi.mesh is ArrayMesh:
			mi.mesh = CharacterLib.accessory_mesh(mi.mesh, face_shape if key == "beard" else 1, cut)
		_tint(mi, c)
	inst.free()


static func disable_character_shadow_casters(root: Node) -> void:
	# The compact arena uses a contact blob, so the imported skinned body,
	# brows, hair and beard do not need to be registered as shadow casters.
	if root is MeshInstance3D:
		(root as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in root.get_children():
		disable_character_shadow_casters(child)


func _collect(n: Node, out: Array) -> void:
	if n is MeshInstance3D:
		out.append(n)
	for ch in n.get_children():
		_collect(ch, out)


func _play(name: String, blend: float = 0.18) -> void:
	if name == cur or not anim.has_animation(name):
		return
	cur = name
	anim.play(name, blend)


func set_controller(human_slot: int) -> void:
	## Ground rings keep team identity readable from high cameras.
	var tint := team_color
	if tint.get_luminance() < 0.25:
		tint = tint.lerp(Color.WHITE, 0.40)
	if last_state in [C.ST_DOWN, C.ST_STAGGER, C.ST_RECOVER]:
		tint = tint.lerp(Color("777777"), 0.7)
	# Looks already caches the materials; also avoid redundant resource writes.
	if _controller_key == human_slot and _controller_tint == tint and _controller_markers == team_marker:
		return
	_controller_key = human_slot
	_controller_tint = tint
	_controller_markers = team_marker
	team_ring.visible = team_marker or human_slot >= 0
	team_ring.material_override = Looks.unshaded(tint)
	if human_slot < 0:
		ring.visible = false
		tag.visible = false
		marker.visible = false
		return
	marker.scale = Vector3.ONE * 0.75
	var c: Color = Looks.HUMAN_COLORS[human_slot % 4]
	ring.visible = true
	ring.material_override = Looks.unshaded(Color.WHITE)
	marker.visible = true
	marker.material_override = _marker_mat(c)
	tag.visible = true
	tag.text = "P%d" % (human_slot + 1)
	tag.modulate = c
	tag.outline_modulate = Color(0, 0, 0, 0.8)


func build_power_fx(kind: int, compact: bool, quality: int = MatchFx.FULL) -> void:
	ability_fx = AbilityFx.new()
	add_child(ability_fx)
	ability_fx.build(kind, compact, quality)


func set_power_visual(active: bool, speed: float = 0.0, dt: float = 0.0) -> void:
	if ability_fx != null:
		ability_fx.present(active, speed, dt)
	# Never leave a live-match glow visible during a replay or traffic break.
	var enabled := active and street_style >= 0
	if enabled == ability_glowing:
		return
	ability_glowing = enabled
	for mat in kit_materials:
		mat.set_shader_parameter("ability_active", 1.0 if enabled else 0.0)


func begin_guard_recoil() -> void:
	combat_guard_recoil = GUARD_RECOIL_TIME


func begin_combat_swing(contact: bool = false) -> void:
	combat_swing_t = COMBAT_SWING_TIME
	combat_contact = contact
	receive_t = 0.0


static func reaction_side(value: float, fallback: float = 1.0) -> float:
	return signf(value) if absf(value) > 0.05 else fallback


static func reception_profile(height: float, speed: float, side: float, fallback: float = 1.0, chest_override: int = -1) -> Dictionary:
	# Actual simulation contact wins over the old visual height heuristic.
	var chest := height > 0.85 if chest_override < 0 else chest_override != 0
	return {"chest": chest, "duration": RECEIVE_CHEST_TIME if chest else RECEIVE_FOOT_TIME,
		"strength": clampf(speed / 14.0, 0.35, 1.0), "side": reaction_side(side, fallback)}


static func receive_pose_amount(remaining: float, duration: float, strength: float, speed: float, chest: bool) -> float:
	var left := clampf(remaining / maxf(duration, 0.001), 0.0, 1.0)
	# At a run the locomotion cycle must remain dominant. Keep a clear
	# upper-body cushion but avoid freezing the receiving leg mid-stride.
	var cadence := lerpf(1.0, 0.80 if chest else 0.55, smoothstep(2.0, 5.5, speed))
	return clampf(strength, 0.0, 1.0) * smoothstep(0.0, 0.85, left) * cadence


static func strike_amount(remaining: float, contact: bool) -> float:
	var left := clampf(remaining / COMBAT_SWING_TIME, 0.0, 1.0)
	# Successful hits reach contact at the actual damage event. Misses keep a
	# visible anticipatory swing, without changing simulation or cooldowns.
	return smoothstep(0.0, 0.78, left) if contact else sin((1.0 - left) * PI)


func begin_receive(height: float, speed: float, side: float, chest_override: int = -1) -> void:
	var profile := reception_profile(height, speed, side, -1.0 if shot_clip == "Kick_Shot2" else 1.0, chest_override)
	receive_chest = profile["chest"]
	receive_duration = profile["duration"]
	receive_t = receive_duration
	receive_side = profile["side"]
	receive_strength = profile["strength"]


func begin_feint(side: float, dribble: bool, kind: int = SkillTechnique.LEGACY) -> void:
	feint_side = reaction_side(side, -1.0 if shot_clip == "Kick_Shot2" else 1.0)
	feint_dribble = dribble
	feint_kind = clampi(kind, SkillTechnique.LEGACY, SkillTechnique.STEP_OVER)
	receive_t = 0.0


func set_feint_sample(remaining: float, kind: int, side: float, dribble: bool) -> void:
	if remaining > 0.0:
		if skill_visual <= 0.0 or kind != feint_kind:
			begin_feint(side, dribble, kind)
		else:
			feint_side = reaction_side(side)
			feint_dribble = dribble
		skill_visual = clampf(remaining, 0.0, C.SKILL_TIME)
	else:
		skill_visual = 0.0
		feint_kind = SkillTechnique.LEGACY
		feint_dribble = false


const FALL_TIME := 0.45
const RUN_PITCH_MAX := 0.12
const RUN_DRIFT_MAX := 0.06
var run_lean := 0.0
var run_pitch := 0.0
var run_drift := 0.0
var previous_speed := 0.0
var previous_facing := 0.0
var facing_sample_valid := false


func clear_transient_pose() -> void:
	run_lean = 0.0
	run_pitch = 0.0
	run_drift = 0.0
	stride_speed = -1.0
	ground_lift = 0.0
	previous_speed = 0.0
	facing_sample_valid = false
	receive_t = 0.0
	skill_visual = 0.0
	feint_kind = SkillTechnique.LEGACY
	feint_dribble = false
	feint_side = 1.0
	combat_swing_t = 0.0
	combat_contact = false
	combat_guard_recoil = 0.0
	combat_blocking = false


func reset_presentation() -> void:
	# A replay starts at another point in time. Never inherit a celebration,
	# kick, guard or blend from the live frame that was just on screen.
	clear_transient_pose()
	set_power_visual(false)
	ov_w = 0.0
	tilt = 0.0
	oneshot = ""
	oneshot_t = 0.0
	oneshot_min = 0.0
	last_state = -1
	last_anim = -1
	cur = ""
	locomotion_clip = "Idle"
	idle_animation_elapsed = 0.0
	idle_sample_ready = false
	locomotion_speed = 1.0
	marker_clock = 0.0
	if overlay != null:
		overlay.set_rot([], 0.0)
	if anim != null:
		anim.stop()
		anim.speed_scale = 1.0
		_play("Idle", 0.0)


# Throttle only quiet idle clips on the compact graphics profile. Preserve
# elapsed animation time and never defer a new action, replay cut or blend.
func animation_delta(dt: float, quiet_idle: bool) -> float:
	if not compact_animation or not quiet_idle:
		idle_animation_elapsed = 0.0
		idle_sample_ready = false
		return maxf(dt, 0.0)
	if not idle_sample_ready:
		idle_sample_ready = true
		return maxf(dt, 0.0)
	if dt <= 0.0:
		return -1.0
	idle_animation_elapsed += dt
	if idle_animation_elapsed + 0.000001 < IDLE_SAMPLE_INTERVAL:
		return -1.0
	var elapsed := idle_animation_elapsed
	idle_animation_elapsed = 0.0
	return elapsed


# Timed contacts use the same remaining time in live play and replays.
# Keeper dives, kicks and aerials keep their existing specialized samples.
static func contact_clip(state: int, anim_id: int, remaining: float) -> String:
	match state:
		C.ST_SLIDE:
			return "Slide"
		C.ST_RECOVER:
			return "Slide_Exit" if anim_id == 0 else ""
		C.ST_STAGGER:
			return "Stumble"
		C.ST_DOWN:
			return "GetUp" if anim_id == C.DOWN_BICYCLE or remaining <= C.DOWN_TIME - FALL_TIME else "Hit_Knockback"
	return ""


static func contact_clip_time(state: int, anim_id: int, remaining: float, duration: float) -> float:
	var length := maxf(0.0, duration)
	var left := maxf(0.0, remaining)
	var time := 0.0
	match state:
		C.ST_SLIDE:
			time = (1.0 - clampf(left / C.SLIDE_TIME, 0.0, 1.0)) * length
		C.ST_RECOVER:
			time = (1.0 - clampf(left / C.SLIDE_RECOVER, 0.0, 1.0)) * length
		C.ST_STAGGER:
			var span := C.COMBAT_STRONG_STAGGER_TIME if anim_id == C.STAGGER_EMPOWERED else C.COMBAT_STAGGER_TIME
			time = clampf(span - left, 0.0, span) * 2.4
		C.ST_DOWN:
			if anim_id == C.DOWN_BICYCLE:
				var progress := 1.0 - clampf(left / C.BICYCLE_LANDING_TIME, 0.0, 1.0)
				time = lerpf(0.55, 1.0, progress) * length
			elif left > C.DOWN_TIME - FALL_TIME:
				time = (1.0 - clampf((left - (C.DOWN_TIME - FALL_TIME)) / FALL_TIME, 0.0, 1.0)) * length
			else:
				time = (1.0 - clampf(left / (C.DOWN_TIME - FALL_TIME), 0.0, 1.0)) * length
	# Slide is a looping source clip. Sampling exactly at its end would
	# wrap to the opening frame on some mixers, so keep the last pose.
	return clampf(time, 0.0, maxf(0.0, length - 0.0001))


func _sample_contact(clip: String, state: int, anim_id: int, remaining: float) -> void:
	if not anim.has_animation(clip):
		return
	var changed := cur != clip or oneshot != clip
	if changed:
		_shot(clip, 0.0, 99.0)
		anim.advance(0.0)
	anim.speed_scale = 0.0
	var sample := contact_clip_time(state, anim_id, remaining, anim.current_animation_length)
	if changed or not is_equal_approx(anim.current_animation_position, sample):
		anim.seek(sample, true)


static func motion_continuous(travel: Vector2, speed: float, dt: float) -> bool:
	return dt > 0.0 and travel.is_finite() and travel.length() <= maxf(0.9, maxf(speed, 0.0) * dt * 2.5 + 0.20)


# The small balance rotations follow actual presentation samples, not
# an extra steering command. X is acceleration/braking, Y is side drift.
static func motion_targets(previous: float, speed: float, travel: Vector2, facing: float, dt: float) -> Vector2:
	if not motion_continuous(travel, speed, dt):
		return Vector2.ZERO
	var accel := (maxf(speed, 0.0) - maxf(previous, 0.0)) / dt
	var pitch := clampf(accel * 0.008, -RUN_PITCH_MAX, RUN_PITCH_MAX)
	var drift := 0.0
	if travel.length_squared() > 0.000001:
		var forward := Vector2.from_angle(facing)
		# Godot's orthogonal() points clockwise in XY. Positive model
		# Z roll here must bank towards positive field Y for facing +X.
		var lateral := travel.normalized().dot(Vector2(-forward.y, forward.x))
		drift = lateral * RUN_DRIFT_MAX * smoothstep(0.5, 3.0, speed)
	return Vector2(pitch, drift)


func update_body_motion(travel: Vector2, facing: float, speed: float, dt: float, enabled: bool, changed: bool) -> void:
	# On state boundaries and teleports do not differentiate across clips.
	if not enabled or changed or not facing_sample_valid or (dt > 0.0 and not motion_continuous(travel, speed, dt)):
		run_pitch = 0.0
		run_drift = 0.0
		run_lean = 0.0
	elif dt > 0.0:
		var balance := motion_targets(previous_speed, speed, travel, facing, dt)
		run_pitch = move_toward(run_pitch, balance.x, dt * 1.8)
		run_drift = move_toward(run_drift, balance.y, dt * 1.5)
		var lean := DribbleControl.lean_target(previous_facing, facing, speed, dt)
		run_lean = move_toward(run_lean, lean, dt * 1.8)
	# A frozen presentation cannot accumulate acceleration or rotation.
	if dt > 0.0 or changed or not facing_sample_valid:
		previous_speed = speed
		previous_facing = facing
	facing_sample_valid = enabled


## Applies a pose. state/anim/state_t come from SimPlayer (or a replay snapshot).
## Motion-capture one-shots are started on state changes; locomotion loops fill the rest.
func pose(pos: Vector2, facing_angle: float, state: int, anim_id: int, speed: float, state_t: float, dt: float, contact_ball: Vector3 = Vector3.INF) -> void:
	var next_position := Vector3(pos.x, 0, pos.y)
	var moved := not position.is_equal_approx(next_position)
	var travel := Vector2(next_position.x - position.x, next_position.z - position.z)
	position = next_position
	var f := Vector2.from_angle(facing_angle)
	var yaw := atan2(f.x, f.y)
	var X := Vector3.RIGHT
	var rots: Array = []
	var want_w := 0.0
	var y_off := 0.0
	var changed := state != last_state or anim_id != last_anim
	var previous_clip := cur
	var timed_clip := contact_clip(state, anim_id, state_t)
	if changed or state != C.ST_RUN or (dt > 0.0 and not motion_continuous(travel, speed, dt)):
		stride_speed = -1.0
		ground_lift = 0.0
	if changed:
		# Do not carry a guard, reception or stagger overlay across a
		# contact pose boundary (including a direct cut into a replay).
		if state in [C.ST_KICK, C.ST_CELEBRATE] or timed_clip != "" or contact_clip(last_state, last_anim, state_t) != "":
			ov_w = 0.0
			overlay.set_rot([], 0.0)
		if state == C.ST_RUN and last_state in [C.ST_DIVE, C.ST_HOLD, C.ST_AERIAL, C.ST_CELEBRATE, C.ST_DOWN, C.ST_STAGGER, C.ST_KICK, C.ST_SLIDE, C.ST_RECOVER]:
			# leaving a held pose: never stay frozen on it (e.g. a keeper mid-dive when a goal goes in)
			oneshot = ""
			cur = ""
			anim.speed_scale = 1.0
		_enter(state, anim_id, last_state)
		last_state = state
		last_anim = anim_id
	oneshot_t += maxf(dt, 0.0)
	if timed_clip != "":
		_sample_contact(timed_clip, state, anim_id, state_t)
	match state:
		C.ST_DIVE:
			# side dive: the arms-up frame of the catch clip, whole body tipped onto its side
			# around the feet and lifted, so the limbs keep a natural mocap shape
			var side := 1.0 if anim_id > 0 else -1.0
			var p3 := 1.0 - clampf(state_t / C.GK_DIVE_TIME, 0.0, 1.0)
			var lay := smoothstep(0.0, 0.35, p3)
			if cur != "Idle":
				_play("Idle", 0.08)
			anim.speed_scale = 0.0
			var land := smoothstep(0.62, 0.95, p3)
			tilt = keeper_dive_roll(side, facing_angle) * lay * lerpf(1.35, 1.5, land)
			y_off = sin(minf(p3 * 1.3, 1.0) * PI) * 0.45 + lay * lerpf(0.35, 0.14, land)
			var reach := smoothstep(0.0, 0.25, p3)
			rots = [[b["upperarm_l"], Vector3.BACK, -2.6 * reach], [b["upperarm_r"], Vector3.BACK, 2.6 * reach],
				[b["lowerarm_l"], Vector3.BACK, -0.2 * reach], [b["lowerarm_r"], Vector3.BACK, 0.2 * reach],
				[b["thigh_l"], Vector3.BACK, 0.12 * reach], [b["thigh_r"], Vector3.BACK, -0.12 * reach]]
			want_w = 1.0
		C.ST_AERIAL:
			var aerial_phase := AerialPlay.pose_progress(state_t)
			var extension := sin(aerial_phase * PI)
			if anim_id == MatchSim.AER_BICYCLE:
				y_off = extension * 0.55
				rots = [[b["pelvis"], X, -1.75 * sin(minf(aerial_phase * 1.25, 1.0) * PI * 0.5)],
					[b["thigh_r"], X, -lerpf(0.3, 1.6, minf(aerial_phase * 2.0, 1.0))],
					[b["thigh_l"], X, 0.40 * extension],
					[b["calf_l"], X, 0.38 * extension],
					[b["spine_03"], X, -0.12 * extension]]
				want_w = 1.0
			elif anim_id == MatchSim.AER_HEADER:
				rots = [[b["neck_01"], X, 0.5 * extension - 0.35 * maxf(0.0, aerial_phase - 0.5)],
					[b["spine_03"], X, 0.16 * extension],
					[b["upperarm_r"], Vector3.BACK, float(arm_side["upperarm_r"]) * 0.25 * extension],
					[b["upperarm_l"], Vector3.BACK, float(arm_side["upperarm_l"]) * 0.25 * extension]]
				want_w = 1.0
			else:
				# Retain the existing volley clip and add a small balancing
				# upper-body pose based on the recorded state timer.
				rots = [[b["spine_02"], X, -0.12 * extension],
					[b["upperarm_r"], Vector3.BACK, float(arm_side["upperarm_r"]) * 0.32 * extension],
					[b["upperarm_l"], Vector3.BACK, float(arm_side["upperarm_l"]) * 0.32 * extension]]
				want_w = 1.0
		C.ST_KICK:
			# Clip time is derived from the same wind-up timer that releases the ball.
			if KICK_CONTACT.has(oneshot):
				anim.seek(kick_clip_time(oneshot, state_t, anim.current_animation_length), true)
		C.ST_RECOVER:
			if anim_id != 0:
				# Deterministic rise from the landing pose, including replays.
				if cur != "Idle":
					_play("Idle", 0.0)
				anim.speed_scale = 0.0
				var grounded := keeper_recovery_weight(state_t)
				tilt = keeper_dive_roll(float(anim_id), facing_angle) * 1.5 * grounded
				y_off = 0.14 * grounded
				rots = [[b["upperarm_l"], Vector3.BACK, -2.6 * grounded], [b["upperarm_r"], Vector3.BACK, 2.6 * grounded],
					[b["lowerarm_l"], Vector3.BACK, -0.2 * grounded], [b["lowerarm_r"], Vector3.BACK, 0.2 * grounded],
					[b["thigh_l"], Vector3.BACK, 0.12 * grounded], [b["thigh_r"], Vector3.BACK, -0.12 * grounded]]
				want_w = 1.0
		C.ST_RUN, C.ST_HOLD:
			if oneshot == "" or (oneshot_t > oneshot_min and speed > 2.5) or not anim.is_playing():
				oneshot = ""
				if state != C.ST_HOLD:
					var continuous := not changed and motion_continuous(travel, speed, dt)
					var target_speed := FootPresentation.cadence_target(speed, travel, dt, continuous)
					stride_speed = FootPresentation.smooth_cadence(stride_speed, target_speed, dt, changed or (dt > 0.0 and not continuous))
					_locomotion(stride_speed, dt)
		C.ST_CELEBRATE:
			if not MatchCelebration.leader_style(anim_id) or MatchCelebration.procedural_leader(anim_id):
				# Reuse the locomotion rig when joining the celebration; the
				# reaction overlay below fades in as the athlete slows.
				oneshot = ""
				_locomotion(speed, dt)
		C.ST_STAGGER:
			# A short, non-falling recoil on the original motion-capture skeleton.
			var span := C.COMBAT_STRONG_STAGGER_TIME if anim_id == C.STAGGER_EMPOWERED else C.COMBAT_STAGGER_TIME
			var recoil := smoothstep(0.0, 1.0, clampf(state_t / span, 0.0, 1.0))
			ov_w = 1.0
			rots = [[b["spine_02"], X, -0.24 * recoil], [b["spine_03"], X, -0.20 * recoil], [b["neck_01"], X, 0.18 * recoil]]
			want_w = 1.0
	# Every other animation advances with exactly the supplied presentation dt.
	# Timed kicks were already sampled above; advancing again would lead the ball.
	var sampled := true
	if timed_clip == "" and (state != C.ST_KICK or not KICK_CONTACT.has(oneshot)):
		var quiet := not changed and previous_clip == "Idle" and cur == "Idle" and state == C.ST_RUN and speed <= 0.35 and oneshot == "" and receive_t <= 0.0 and skill_visual <= 0.0 and combat_swing_t <= 0.0 and not combat_blocking and ov_w <= 0.001
		var step := animation_delta(dt, quiet)
		sampled = step >= 0.0
		if sampled:
			anim.advance(step)
	else:
		idle_sample_ready = false
		idle_animation_elapsed = 0.0
	# Procedural boxing overlay; uses the same rig as the football animations.
	if state == C.ST_CELEBRATE and (not MatchCelebration.leader_style(anim_id) or MatchCelebration.procedural_leader(anim_id)):
		var strength := MatchCelebration.reaction_strength(state_t)
		var right: float = arm_side["upperarm_r"]
		var left: float = arm_side["upperarm_l"]
		if anim_id == C.CELEBRATE_SUPPORT:
			# Arms lift as teammates reach their celebration positions.
			strength *= 1.0 - smoothstep(0.5, 3.0, speed)
			var arms := MatchCelebration.support_arms(visual_number, state_t)
			rots = [[b["upperarm_r"], Vector3.BACK, right * arms.x * strength],
				[b["upperarm_l"], Vector3.BACK, left * arms.y * strength],
				[b["lowerarm_r"], Vector3.RIGHT, -0.35 * strength],
				[b["lowerarm_l"], Vector3.RIGHT, -0.35 * strength],
				[b["spine_03"], Vector3.RIGHT, -0.08 * strength]]
		elif MatchCelebration.procedural_leader(anim_id):
			var arms := MatchCelebration.leader_arms(anim_id, visual_number, state_t)
			rots = [[b["upperarm_r"], Vector3.BACK, right * arms.x * strength],
				[b["upperarm_l"], Vector3.BACK, left * arms.y * strength]]
			if anim_id == C.CELEBRATE_FIST:
				var dominant := "r" if visual_number % 2 == 0 else "l"
				rots.append([b["lowerarm_" + dominant], X, -1.15 * strength])
				rots.append([b["spine_03"], X, -0.09 * strength])
			else:
				rots.append([b["lowerarm_r"], X, -0.12 * strength])
				rots.append([b["lowerarm_l"], X, -0.12 * strength])
				rots.append([b["spine_03"], X, -0.13 * strength])
		else:
			# Bowed head and shoulders for conceding players. An own-goal
			# author additionally brings one arm toward the forehead.
			rots = [[b["spine_02"], Vector3.RIGHT, 0.16 * strength],
				[b["spine_03"], Vector3.RIGHT, 0.14 * strength],
				[b["neck_01"], Vector3.RIGHT, 0.27 * strength]]
			if anim_id == C.CELEBRATE_OWN_GOAL:
				rots.append([b["upperarm_r"], Vector3.BACK, right * 0.85 * strength])
				rots.append([b["upperarm_r"], Vector3.UP, -right * 0.55 * strength])
				rots.append([b["lowerarm_r"], Vector3.RIGHT, -0.85 * strength])
		want_w = 1.0
	elif state == C.ST_RUN and (combat_swing_t > 0.0 or combat_blocking):
		var strike := strike_amount(combat_swing_t, combat_contact) if combat_swing_t > 0.0 else 0.0
		# Bring both arms down from the T pose and forward into a guard.
		var right: float = arm_side["upperarm_r"]
		var left: float = arm_side["upperarm_l"]
		rots = [[b["upperarm_r"], Vector3.BACK, -right * 1.0],
			[b["upperarm_l"], Vector3.BACK, -left * 1.0],
			[b["upperarm_r"], Vector3.UP, -right * (0.40 + 0.95 * strike)],
			[b["upperarm_l"], Vector3.UP, -left * 0.45],
			[b["lowerarm_r"], Vector3.RIGHT, -0.65 * (1.0 - strike)],
			[b["lowerarm_l"], Vector3.RIGHT, -0.95],
			[b["spine_03"], Vector3.UP, -right * strike * 0.32],
			[b["spine_02"], Vector3.RIGHT, 0.12 * strike],
			[b["pelvis"], Vector3.UP, -right * strike * 0.11]]
		if combat_blocking and combat_guard_recoil > 0.0:
			var recoil := combat_guard_recoil / GUARD_RECOIL_TIME
			rots.append([b["spine_03"], X, -0.24 * recoil])
		want_w = 1.0
		if combat_contact and combat_swing_t >= COMBAT_SWING_TIME - 0.06:
			ov_w = maxf(ov_w, 0.85)
	elif state == C.ST_RUN and skill_visual > 0.0:
		var timing := feint_timing(feint_kind, skill_visual)
		var bend := timing.x
		var side := feint_side
		var leg: String = "r" if side > 0.0 else "l"
		# Distinguish a ball cut from an off-ball burst, with a planted step,
		# counter-rotation of the upper body and balancing arms.
		rots = [[b["pelvis"], Vector3.BACK, -0.12 * side * bend],
			[b["spine_02"], X, 0.20 * bend],
			[b["spine_03"], Vector3.BACK, -0.22 * side * bend],
			[b["spine_03"], Vector3.UP, 0.14 * side * bend],
			[b["upperarm_l"], Vector3.BACK, -0.23 * bend],
			[b["upperarm_r"], Vector3.BACK, 0.23 * bend]]
		match feint_kind:
			SkillTechnique.BURST:
				rots.append([b["spine_02"], X, 0.18 * bend])
				rots.append([b["pelvis"], X, 0.10 * bend])
			SkillTechnique.CUT:
				rots.append([b["pelvis"], Vector3.UP, -0.24 * side * bend])
				rots.append([b["thigh_" + leg], Vector3.BACK, -0.16 * side * bend])
			SkillTechnique.TURN:
				rots.append([b["spine_03"], Vector3.UP, -0.42 * side * bend])
				rots.append([b["pelvis"], Vector3.UP, 0.22 * side * bend])
				rots.append([b["thigh_" + leg], X, 0.18 * bend])
			SkillTechnique.STEP_OVER:
				var alternate := timing.y * side
				rots.append([b["thigh_r"], X, -0.38 * maxf(0.0, alternate)])
				rots.append([b["thigh_l"], X, -0.38 * maxf(0.0, -alternate)])
				rots.append([b["calf_r"], X, 0.32 * maxf(0.0, alternate)])
				rots.append([b["calf_l"], X, 0.32 * maxf(0.0, -alternate)])
				rots.append([b["pelvis"], Vector3.BACK, 0.13 * alternate])
		if feint_dribble and feint_kind != SkillTechnique.STEP_OVER:
			rots.append([b["thigh_" + leg], X, -0.32 * bend])
			rots.append([b["calf_" + leg], X, 0.24 * bend])
		want_w = 0.9
	elif state == C.ST_RUN and receive_t > 0.0:
		var amount := receive_pose_amount(receive_t, receive_duration, receive_strength, speed, receive_chest)
		var side := receive_side
		if receive_chest:
			rots = [[b["spine_02"], X, -0.28 * amount],
				[b["spine_03"], X, -0.20 * amount],
				[b["upperarm_l"], Vector3.BACK, -0.28 * amount],
				[b["upperarm_r"], Vector3.BACK, 0.28 * amount],
				[b["neck_01"], X, 0.12 * amount]]
		else:
			var leg: String = "r" if side > 0.0 else "l"
			rots = [[b["spine_02"], X, 0.12 * amount],
				[b["spine_03"], Vector3.BACK, -0.12 * side * amount],
				[b["thigh_" + leg], X, -0.30 * amount],
				[b["calf_" + leg], X, 0.24 * amount]]
		want_w = 1.0
	# Only the current carrier receives the small ankle orientation.
	# Prioritize real reception, guarding, feints and contact animations.
	var ordinary_feet := state == C.ST_RUN and oneshot == "" and not combat_blocking and combat_swing_t <= 0.0 and skill_visual <= 0.0 and receive_t <= 0.0 and want_w == 0.0
	if ordinary_feet and contact_ball.is_finite() and contact_ball.y <= FootPresentation.MAX_TOUCH_HEIGHT:
		var local_ball := Vector3(contact_ball.x - pos.x, contact_ball.y, contact_ball.z - pos.y).rotated(Vector3.UP, -yaw)
		var touch := _ankle_touch(local_ball)
		if not touch.is_empty():
			rots = touch
			want_w = 1.0
	if state != C.ST_RUN:
		receive_t = 0.0
		# No leftover trap or feint can distort the measured kick contact.
		if state == C.ST_KICK:
			var profile := KickPresentation.style_pose(anim_id)
			var amount := KickPresentation.style_weight(state_t)
			if profile.is_zero_approx() or amount <= 0.001:
				ov_w = 0.0
				overlay.set_rot([], 0.0)
			else:
				var side := 1.0 if shot_clip == "Kick_Shot" else -1.0
				rots = [[b["spine_03"], X, profile.x * amount],
					[b["upperarm_r"], Vector3.BACK, float(arm_side["upperarm_r"]) * profile.y * amount],
					[b["upperarm_l"], Vector3.BACK, float(arm_side["upperarm_l"]) * profile.y * amount],
					[b["spine_03"], Vector3.UP, profile.z * side * amount]]
				want_w = 1.0
				ov_w = 1.0
	else:
		receive_t = maxf(0.0, receive_t - maxf(dt, 0.0))
	combat_guard_recoil = maxf(0.0, combat_guard_recoil - dt) if state == C.ST_RUN and combat_blocking else 0.0
	if state != C.ST_RUN:
		combat_swing_t = 0.0
	else:
		combat_swing_t = maxf(0.0, combat_swing_t - dt)
	if combat_swing_t <= 0.0:
		combat_contact = false
	var turned := absf(angle_difference(rotation.y, yaw)) > 0.0001
	rotation.y = yaw
	if dt > 0.0:
		ov_w = move_toward(ov_w, want_w, dt * 10.0)
	if ov_w <= 0.001 and want_w == 0.0:
		overlay.set_rot([], 0.0)
	else:
		overlay.set_rot(rots if not rots.is_empty() else overlay.rotations, ov_w)
	# Keep the rig's stride while adding bounded balance during actual
	# accelerations, decelerations and lateral cuts.
	var balance_enabled := state == C.ST_RUN and oneshot == "" and not combat_blocking and combat_swing_t <= 0.0 and skill_visual <= 0.0
	update_body_motion(travel, facing_angle, speed, dt, balance_enabled, changed)
	if balance_enabled:
		tilt += clampf(run_lean + run_drift, -0.18, 0.18)
	model.rotation.x = run_pitch
	model.rotation.z = tilt
	tilt = 0.0
	# A small upward correction uses the existing toe joints, not an
	# extra physics body or an enforced ground contact on airborne moves.
	if not ordinary_feet:
		ground_lift = 0.0
	elif dt > 0.0 and sampled:
		ground_lift = FootPresentation.support_step(ground_lift, FootPresentation.support_target(sole_reference, _sole_height(false)), dt)
	model.position.y = y_off + ground_lift
	if sampled or moved or turned or changed:
		_place_number()
	if ring.visible:
		ring.rotation.y += dt * 2.0
	marker_clock += maxf(dt, 0.0)
	if marker.visible:
		marker.position.y = (2.2 if marker.scale.x > 0.9 else 2.1) + (sin(marker_clock * 5.0) * 0.06 if marker.scale.x > 0.9 else 0.0)
		marker.rotation.y += dt * 2.5
		tag.position.y = marker.position.y + 0.45


# Distinct preparation and exit envelopes, sampled directly from the
# recorded skill timer. Step-over alternates the lead leg with handedness.
static func feint_timing(kind: int, remaining: float) -> Vector2:
	var progress := SkillTechnique.progress(remaining)
	var peak := 0.5
	match kind:
		SkillTechnique.BURST: peak = 0.30
		SkillTechnique.CUT: peak = 0.40
		SkillTechnique.TURN: peak = 0.55
	var bend := smoothstep(0.0, peak, progress) * (1.0 - smoothstep(peak, 1.0, progress))
	var alternate := sin(TAU * progress) if kind == SkillTechnique.STEP_OVER else 0.0
	return Vector2(bend, alternate)


static func kick_clip_time(clip: String, state_t: float, duration: float) -> float:
	# At the recovery boundary the source clip reaches the measured strike.
	# First-time kicks start at that boundary and skip the backswing.
	var contact := float(KICK_CONTACT.get(clip, 0.125))
	var remaining := maxf(state_t, 0.0)
	var t := contact
	if remaining > C.KICK_RECOVERY_TIME:
		var windup_left := clampf(remaining - C.KICK_RECOVERY_TIME, 0.0, C.KICK_WINDUP)
		t = maxf(0.0, contact - windup_left * KICK_CLIP_RATE)
	else:
		t += (C.KICK_RECOVERY_TIME - remaining) * KICK_CLIP_RATE
	return clampf(t, 0.0, maxf(duration, 0.0))


static func choose_locomotion(speed: float, previous: String) -> String:
	# Hysteresis stops rapid idle/jog or jog/sprint toggling near the threshold.
	if speed <= (0.60 if previous == "Idle" else 0.35):
		return "Idle"
	if speed >= (4.05 if previous == "Sprint" else 4.55):
		return "Sprint"
	return "Jog_Fwd"


static func locomotion_rate(speed: float, clip: String) -> float:
	match clip:
		"Jog_Fwd":
			return clampf(speed / JOG_SPEED, 0.18, 1.55)
		"Sprint":
			return clampf(speed / SPRINT_SPEED, 0.65, 1.55)
	return 1.0


static func smooth_locomotion_rate(previous: float, target: float, dt: float, changed: bool) -> float:
	# A clip change starts at its native target cadence; within a clip,
	# ease minor speed fluctuations instead of visibly jerking the feet.
	if changed or dt <= 0.0:
		return target
	return lerpf(previous, target, 1.0 - exp(-maxf(dt, 0.0) * 18.0))


func _locomotion(speed: float, dt: float = 0.0) -> void:
	locomotion_clip = choose_locomotion(speed, locomotion_clip)
	var changed := cur != locomotion_clip
	var matched := -1.0
	if changed and FootPresentation.running_clip(cur) and FootPresentation.running_clip(locomotion_clip) and anim.has_animation(cur) and anim.has_animation(locomotion_clip):
		var source := anim.get_animation(cur)
		var destination := anim.get_animation(locomotion_clip)
		var phase := anim.current_animation_position / maxf(source.length, 0.001)
		matched = FootPresentation.match_phase(source, destination, phase) * destination.length
	_play(locomotion_clip, 0.18)
	if matched >= 0.0:
		anim.advance(0.0)
		anim.seek(matched, true)
	locomotion_speed = smooth_locomotion_rate(locomotion_speed, locomotion_rate(speed, locomotion_clip), dt, changed)
	anim.speed_scale = locomotion_speed


func _sole_height(rest: bool) -> float:
	var lowest := INF
	for index in sole_indices:
		var bone := skel.get_bone_global_rest(index) if rest else skel.get_bone_global_pose(index)
		var point := model.basis * (rig_to_model * bone.origin)
		lowest = minf(lowest, point.y)
	return lowest


func _ankle_touch(ball: Vector3) -> Array:
	if not ball.is_finite() or Vector2(ball.x, ball.z).length_squared() > 1.44:
		return []
	var best := Vector2.ZERO
	var best_ankle := -1
	for side: String in ["l", "r"]:
		var ankle_id := int(b.get("foot_" + side, -1))
		var toe_id := int(b.get("ball_" + side, -1))
		if ankle_id < 0 or toe_id < 0:
			continue
		var ankle := rig_to_model * skel.get_bone_global_pose(ankle_id).origin
		var toe := rig_to_model * skel.get_bone_global_pose(toe_id).origin
		var profile := FootPresentation.touch_profile(ankle, toe, ball)
		if profile.y > best.y:
			best = profile
			best_ankle = ankle_id
	if best_ankle < 0 or absf(best.x) < 0.001:
		return []
	return [[best_ankle, Vector3.UP, best.x]]


func _shot(clip: String, blend: float, min_t: float, spd: float = 1.0) -> void:
	if not anim.has_animation(clip):
		return
	cur = ""
	_play(clip, blend)
	anim.speed_scale = spd
	oneshot = clip
	oneshot_t = 0.0
	oneshot_min = min_t


func _enter(state: int, anim_id: int, prev: int) -> void:
	match state:
		C.ST_KICK:
			var style := KickPresentation.STYLE_KEEPER_THROW if prev == C.ST_HOLD else anim_id
			_shot(KickPresentation.clip_for_style(style, shot_clip), 0.0, 99.0)
			anim.advance(0.0)
		C.ST_RECOVER:
			if anim_id != 0:
				oneshot = "GK_Recover"
				oneshot_t = 0.0
				oneshot_min = 99.0
		# Slide, ordinary recovery, knockdown and stagger are sampled by
		# their recorded timer rather than started as independent one-shots.
		C.ST_AERIAL:
			match anim_id:
				MatchSim.AER_HEADER:
					_shot("Header_Jump", 0.08, 99.0, 1.4)
				MatchSim.AER_BICYCLE:
					_shot("Jump", 0.08, 99.0, 1.0)
				_:
					_shot("Kick_Volley", 0.08, 99.0, 1.3)
		C.ST_DIVE:
			oneshot = "GK_Dive"
			oneshot_t = 0.0
			oneshot_min = 99.0
		C.ST_HOLD:
			_shot("GK_Scoop" if catch_low else "GK_Catch", 0.1, 99.0, 1.2)
		C.ST_CELEBRATE:
			if anim_id in [0, 1, 2]:
				_shot(["Celebrate_Hop", "Celebrate_JumpTurn", "Dance"][clampi(anim_id, 0, 2)], 0.2, 99.0, 1.0)
			else:
				oneshot = ""
				_play("Idle", 0.12)
				anim.speed_scale = 1.0


static func keeper_dive_roll(side: float, facing_angle: float) -> float:
	# Model positive Z roll tips toward local -X; its world Z component
	# changes sign with the attacking direction. Use the current snapshot.
	return signf(side) * (1.0 if cos(facing_angle) >= 0.0 else -1.0)


static func keeper_recovery_weight(remaining: float) -> float:
	return smoothstep(0.0, 1.0, clampf(remaining / C.GK_RECOVER_TIME, 0.0, 1.0))


func _place_number() -> void:
	var bi: int = b["spine_03"]
	if bi < 0:
		return
	var gp := skel.global_transform * skel.get_bone_global_pose(bi).origin
	var back := -global_basis.z
	var shirt_depth := (0.195 if outfit == Looks.OUTFIT_STREET_LOOSE else 0.17) + float(body_shape - 1) * 0.022
	number_label.global_position = gp + back * shirt_depth + Vector3(0, 0.02, 0)
	number_label.global_rotation = Vector3(0, rotation.y + PI, 0)


static var _marker_cache := {}


static func _marker_mat(c: Color) -> StandardMaterial3D:
	if not _marker_cache.has(c):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.no_depth_test = true
		m.render_priority = 10
		_marker_cache[c] = m
	return _marker_cache[c]


func hands_pos() -> Vector3:
	var hl: int = b["hand_l"]
	var hr: int = b["hand_r"]
	var a := skel.global_transform * skel.get_bone_global_pose(hl).origin
	var c := skel.global_transform * skel.get_bone_global_pose(hr).origin
	return (a + c) * 0.5 + global_basis.z * 0.1


func freeze_clip(clip: String, t01: float) -> void:
	## Debug: shows one frame of a clip (used by the clip contact sheet).
	_shot(clip, 0.0, 99.0, 1.0)
	anim.advance(0.0)
	anim.seek(anim.current_animation_length * t01, true)
	anim.speed_scale = 0.0


static var _blob_mat: StandardMaterial3D


static func _blob_shadow() -> MeshInstance3D:
	## Soft dark disc under the player when real shadows are off (phone graphics).
	if _blob_mat == null:
		var g := Gradient.new()
		g.set_color(0, Color(0, 0, 0, 0.55))
		g.set_color(1, Color(0, 0, 0, 0.0))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_blob_mat = StandardMaterial3D.new()
		_blob_mat.albedo_texture = tex
		_blob_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_blob_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var m := MeshInstance3D.new()
	m.mesh = Looks.plane(Vector2(1.1, 1.1))
	m.material_override = _blob_mat
	m.position.y = 0.012
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m
