class_name CharacterLib
extends RefCounted
## Loads the CC0 Quaternius character and animation libraries once and prepares
## the body mesh for kit colouring (per-vertex region mask from the bind pose).

const CHAR_PATH := "res://assets/third_party/quaternius/character/Superhero_Male_FullBody.gltf"
const ANIM_PATHS := ["res://assets/third_party/quaternius/anim/UAL1_Standard.glb", "res://assets/third_party/quaternius/anim/UAL2_Standard.glb"]
const CMU_PATH := "res://assets/third_party/cmu/cmu_football.glb"

# Motion-capture segments cut from CMU clips: name -> [source, start s, end s, loop, facing reference time]
# (the actor's facing at the reference time becomes +Z; default = start)
# (source times were measured with tools/blender/analyze_cmu.py; "contact" notes the ball strike)
const CMU_CLIPS := {
	"Kick_Shot": ["10_03", 1.045, 1.75, false],       # contact 1.17 = KICK_WINDUP after start at speed 1.25
	"Kick_Shot2": ["11_01", 3.295, 3.95, false],      # contact 3.42
	"Kick_Pass": ["10_02", 2.795, 3.40, false],       # contact 2.92
	"Kick_Volley": ["10_06", 3.20, 3.95, false],      # contact 3.42
	"Header_Jump": ["105_43", 0.62, 1.55, false],     # peak 1.0
	"Header_RunJump": ["127_21", 0.35, 1.30, false],  # peak 0.75
	"GK_Catch": ["143_20", 0.45, 1.25, false],        # hands up at 0.75
	"GK_Scoop": ["143_22", 2.05, 2.95, false],        # low pick-up at 2.5
	"GK_Throw": ["143_20", 2.90, 3.90, false],        # release about 3.25
	"Stumble": ["22_12", 0.0, 1.10, false],
	"GetUp": ["140_08", 3.10, 5.60, false, 5.60, -1.4],
	"Celebrate_Hop": ["83_61", 1.30, 3.00, false],
	"Celebrate_JumpTurn": ["105_46", 1.20, 2.30, false],
}
const HAIR_PATHS := {
	"parted": "res://assets/third_party/quaternius/character/Hair_SimpleParted.gltf",
	"buzzed": "res://assets/third_party/quaternius/character/Hair_Buzzed.gltf",
	"long": "res://assets/third_party/quaternius/character/Hair_Long.gltf",
	"beard": "res://assets/third_party/quaternius/character/Hair_Beard.gltf",
}

# Kit regions stored in vertex colour red channel (region / 8)
enum { R_SKIN, R_SHIRT, R_SHORTS, R_SOCKS, R_BOOTS, R_GLOVES }

static var _scene: PackedScene
static var _library: AnimationLibrary
static var _body_mesh: ArrayMesh
static var _tailored_meshes := {}
static var _body_recency: Array[String] = []
static var _accessory_meshes := {}
const MAX_BODY_MESHES := 36
const MAX_ACCESSORY_MESHES := 24
const MAX_HAIR_MATERIALS := 48
static var _body_shader: Shader
static var _compact_body_shader: Shader
static var _hair := {}
static var _hair_materials := {}
static var _albedo: Texture2D
static var _normal: Texture2D
static var _rough: Texture2D


static func scene() -> PackedScene:
	if _scene == null:
		_scene = load(CHAR_PATH)
	return _scene


const BAKED_PATH := "res://assets/generated/animations.res"
const USED := ["Idle", "Jog_Fwd", "Sprint", "Jump", "Slide", "Slide_Exit", "Hit_Knockback", "Dance",
	"Kick_Shot", "Kick_Shot2", "Kick_Pass", "Kick_Volley", "Header_Jump", "Header_RunJump",
	"GK_Catch", "GK_Scoop", "GK_Throw", "GetUp", "Stumble", "Celebrate_Hop", "Celebrate_JumpTurn"]


static func library() -> AnimationLibrary:
	## The clips the game uses, baked by tools/bake_anims.gd (cutting the motion capture at
	## start-up took ~8 s on a phone). Falls back to building them from the source files.
	if _library:
		return _library
	if ResourceLoader.exists(BAKED_PATH) and OS.get_environment("OP_REBAKE") == "":
		_library = load(BAKED_PATH)
		if _library:
			return _library
	return build_library()


static func build_library() -> AnimationLibrary:
	_library = AnimationLibrary.new()
	for path in ANIM_PATHS:
		var ps: PackedScene = load(path)
		var inst := ps.instantiate()
		var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
		if ap:
			for name in ap.get_animation_list():
				if _library.has_animation(name):
					continue
				var a := ap.get_animation(name).duplicate() as Animation
				# locomotion and poses loop; one-shots do not
				var loops := ["Idle", "Jog_Fwd", "Sprint", "Walk", "Slide", "Dance", "Yes", "Idle_FoldArms", "Jump", "Swim_Fwd"]
				a.loop_mode = Animation.LOOP_LINEAR if loops.has(name) else Animation.LOOP_NONE
				_library.add_animation(name, a)
		inst.free()
	_add_cmu_clips()
	return _library


static func _add_cmu_clips() -> void:
	var ps: PackedScene = load(CMU_PATH)
	if ps == null:
		return
	var inst := ps.instantiate()
	var ap := _find(inst, "AnimationPlayer") as AnimationPlayer
	var sk := _find(inst, "Skeleton3D") as Skeleton3D
	if sk:
		_cmu_root = sk.get_bone_rest(sk.find_bone("root")).basis.get_rotation_quaternion()
	var by_src := {}
	if ap:
		for name in ap.get_animation_list():
			# actions are named "cmu_<id>"; the first one may keep its file name "<id>-..."
			var id: String = name.trim_prefix("cmu_").get_slice("-", 0)
			by_src[id] = ap.get_animation(name)
	for clip in CMU_CLIPS:
		var d: Array = CMU_CLIPS[clip]
		if by_src.has(d[0]):
			_library.add_animation(clip, _cut(by_src[d[0]], d[1], d[2], d[3], d[4] if d.size() > 4 else d[1], d[5] if d.size() > 5 else 0.0))
	inst.free()


static func _yaw_of(q: Quaternion) -> float:
	var f := Basis(q) * Vector3.BACK
	return atan2(f.x, f.z)


static var _ref_yaw := INF
static var _cmu_root := Quaternion.IDENTITY   # rest rotation of the parent of "pelvis" in the CMU rig


static func _reference_yaw() -> float:
	## Pelvis yaw of the Quaternius idle on the same skeleton = "facing +Z" for our model.
	if _ref_yaw == INF:
		_ref_yaw = 0.0
		var idle: Animation = _library.get_animation("Idle") if _library.has_animation("Idle") else null
		if idle:
			for t in idle.get_track_count():
				if idle.track_get_type(t) == Animation.TYPE_ROTATION_3D and str(idle.track_get_path(t)).ends_with(":pelvis"):
					var our_root := Quaternion.IDENTITY
					var inst := (load(CHAR_PATH) as PackedScene).instantiate()
					var sk := _find(inst, "Skeleton3D") as Skeleton3D
					if sk and sk.find_bone("root") >= 0:
						our_root = sk.get_bone_rest(sk.find_bone("root")).basis.get_rotation_quaternion()
					inst.free()
					_ref_yaw = _yaw_of(our_root * idle.rotation_track_interpolate(t, 0.0))
	return _ref_yaw


static func _cut(src: Animation, t0: float, t1: float, loop: bool, t_face: float, extra_yaw: float = 0.0) -> Animation:
	## Copies [t0, t1] of src into a new clip starting at 0. The CMU actor's facing lives in
	## the pelvis rotation: it is turned so that at t_face he faces like our idle pose. Ground
	## travel is removed (the match engine moves the player); height is kept.
	var a := Animation.new()
	a.length = t1 - t0
	a.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	var unyaw := Quaternion.IDENTITY
	var pelvis_origin := Vector3.ZERO
	for t in src.get_track_count():
		var ps := str(src.track_get_path(t))
		if ps.ends_with(":pelvis") and src.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			var up_local := _cmu_root.inverse() * Vector3.UP
			unyaw = Quaternion(up_local, _reference_yaw() - _yaw_of(_cmu_root * src.rotation_track_interpolate(t, t_face)) + extra_yaw)
		if ps.ends_with(":pelvis") and src.track_get_type(t) == Animation.TYPE_POSITION_3D:
			pelvis_origin = src.position_track_interpolate(t, t_face)
	for t in src.get_track_count():
		var path := src.track_get_path(t)
		var type := src.track_get_type(t)
		var nt := a.add_track(type)
		a.track_set_path(nt, path)
		a.track_set_interpolation_type(nt, src.track_get_interpolation_type(t))
		var bone := str(path).get_slice(":", 1)
		for k in src.track_get_key_count(t):
			var kt := src.track_get_key_time(t, k)
			if kt < t0 - 0.0001 or kt > t1 + 0.0001:
				continue
			var v = src.track_get_key_value(t, k)
			if bone == "root" and type == Animation.TYPE_POSITION_3D:
				v = Vector3(0.0, (v as Vector3).y, 0.0)
			elif bone == "pelvis" and type == Animation.TYPE_POSITION_3D:
				# split into height (along world up, expressed in the parent frame) and ground drift
				var up_l := _cmu_root.inverse() * Vector3.UP
				var rel: Vector3 = (v as Vector3) - pelvis_origin
				var h := rel.dot(up_l)
				var drift: Vector3 = unyaw * (rel - up_l * h)
				v = pelvis_origin.project(up_l) + (pelvis_origin - pelvis_origin.project(up_l)) + up_l * h + drift * 0.3
			elif bone == "pelvis" and type == Animation.TYPE_ROTATION_3D:
				v = (unyaw * (v as Quaternion)).normalized()
			a.track_insert_key(nt, kt - t0, v)
	return a

static func hair_scene(key: String) -> PackedScene:
	if not _hair.has(key):
		_hair[key] = load(HAIR_PATHS[key])
	return _hair[key]


static func hair_material(source: BaseMaterial3D, color: Color) -> BaseMaterial3D:
	# These materials have no animated parameters and are read-only in play.
	# Keep the original texture and other imported properties intact.
	var key := "%d_%s" % [source.get_instance_id(), color.to_html()]
	if not _hair_materials.has(key):
		var material := source.duplicate() as BaseMaterial3D
		material.albedo_color = color.lerp(color.lightened(0.22), 0.45)
		material.roughness = 0.76
		Looks.remember_resource(_hair_materials, key, material, MAX_HAIR_MATERIALS)
	var cached := _hair_materials[key] as BaseMaterial3D
	Looks.remember_resource(_hair_materials, key, cached, MAX_HAIR_MATERIALS)
	return cached


static func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


static func region_of(v: Vector3) -> int:
	## Bind pose (T-pose, metres, y up, arms along x).
	var ax := absf(v.x)
	if v.y < 0.085:
		return R_BOOTS
	if v.y < 0.46:
		return R_SOCKS
	if v.y < 0.66:
		return R_SKIN
	if v.y < 0.98 and ax < 0.3:
		return R_SHORTS
	if v.y < 1.5 and ax < 0.47:
		return R_SHIRT
	if ax > 0.72 and v.y > 1.2 and v.y < 1.6:
		return R_GLOVES
	return R_SKIN


static func jaw_vertex(v: Vector3, face: int) -> Vector3:
	var amount := float(clampi(face, 0, 2) - 1)
	if is_zero_approx(amount):
		return v
	# Only the lower face: the separate eyes/eyebrows start above 1.683 m.
	# Blend out at the neck and cheekbones; apply this to beard geometry too.
	var mask := smoothstep(1.545, 1.585, v.y) * (1.0 - smoothstep(1.635, 1.674, v.y))
	mask *= 1.0 - smoothstep(0.095, 0.13, absf(v.x))
	return Vector3(v.x * (1.0 + amount * 0.105 * mask), v.y, v.z)


static func physique_vertex(v: Vector3, body: int, face: int) -> Vector3:
	var result := jaw_vertex(v, face)
	var amount := float(clampi(body, 0, 2) - 1)
	if is_zero_approx(amount):
		return result
	# Local width/depth changes only. No rescaling of the skeleton, feet,
	# hands, limb length or head height, and no change to gameplay reach.
	var torso := smoothstep(0.90, 1.04, v.y) * (1.0 - smoothstep(1.40, 1.53, v.y))
	torso *= 1.0 - smoothstep(0.27, 0.43, absf(v.x))
	var waist := smoothstep(0.98, 1.07, v.y) * (1.0 - smoothstep(1.16, 1.29, v.y))
	waist *= 1.0 - smoothstep(0.24, 0.35, absf(v.x))
	result.x *= 1.0 + amount * (0.12 * torso + 0.04 * waist)
	result.z *= 1.0 + amount * (0.16 * torso + 0.04 * waist)
	return result


static func hair_vertex(v: Vector3, cut: int) -> Vector3:
	# Hairline and scalp seam stay fixed. Shape just the top of the existing
	# parted hair, not the head, skin or skeleton.
	var mask := smoothstep(1.795, 1.832, v.y)
	var delta := 0.028 if cut == 4 else (-0.014 if cut == 5 else 0.0)
	return Vector3(v.x, v.y + delta * mask, v.z)


static func accessory_mesh(src: ArrayMesh, face: int, cut: int = -1) -> ArrayMesh:
	if face == 1 and cut != 4 and cut != 5:
		return src
	var key := "%d_%d_%d" % [src.get_instance_id(), face, cut]
	if _accessory_meshes.has(key):
		var cached := _accessory_meshes[key] as ArrayMesh
		Looks.remember_resource(_accessory_meshes, key, cached, MAX_ACCESSORY_MESHES)
		return cached
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var shaped := vertices.duplicate()
		for i in vertices.size():
			shaped[i] = jaw_vertex(vertices[i], face) if cut < 0 else hair_vertex(vertices[i], cut)
		arr[Mesh.ARRAY_VERTEX] = shaped
		var flags := src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arr, [], {}, flags)
		out.surface_set_material(s, src.surface_get_material(s))
	Looks.remember_resource(_accessory_meshes, key, out, MAX_ACCESSORY_MESHES)
	return out


static func _remember_body(key: String, mesh: ArrayMesh) -> void:
	_body_recency.erase(key)
	_body_recency.append(key)
	_tailored_meshes[key] = mesh
	while _body_recency.size() > MAX_BODY_MESHES:
		_tailored_meshes.erase(_body_recency.pop_front())


static func tailored_vertex(v: Vector3, normal: Vector3, style: int, goalkeeper: bool, outfit: int = Looks.OUTFIT_LEGACY) -> Vector3:
	# Tailor the existing skinned geometry instead of placing rigid objects
	# over animated limbs. The original bones and weights are untouched.
	var ax := absf(v.x)
	var street := style >= 0 and not goalkeeper
	var shirt_amount := 0.038 if street else 0.026
	if goalkeeper:
		shirt_amount = 0.030
	elif outfit == Looks.OUTFIT_STREET_TEE:
		shirt_amount = 0.044
	elif outfit == Looks.OUTFIT_STREET_TANK:
		shirt_amount = 0.011
	elif outfit == Looks.OUTFIT_STREET_LOOSE:
		shirt_amount = 0.055
	elif outfit == Looks.OUTFIT_COURT_PANEL:
		shirt_amount = 0.028
	# Loose jersey, smoothly blended at the collar, sleeves and waist.
	var torso := smoothstep(0.96, 1.04, v.y) * (1.0 - smoothstep(1.43, 1.50, v.y))
	torso *= 1.0 - smoothstep(0.39, 0.47, ax)
	# The speed outfit is more fitted; the other two have roomier shorts.
	var shorts_end := 0.60 if street and style != 1 else 0.66
	if outfit == Looks.OUTFIT_STREET_LOOSE:
		shorts_end = 0.53
	elif outfit == Looks.OUTFIT_STREET_TANK:
		shorts_end = 0.70
	elif outfit == Looks.OUTFIT_STREET_TEE:
		shorts_end = 0.60
	var leg := smoothstep(shorts_end, shorts_end + 0.055, v.y) * (1.0 - smoothstep(0.91, 0.99, v.y))
	leg *= 1.0 - smoothstep(0.28, 0.34, ax)
	var leg_amount := 0.039 if street and style != 1 else 0.025
	if outfit == Looks.OUTFIT_STREET_LOOSE:
		leg_amount = 0.050
	elif outfit == Looks.OUTFIT_STREET_TANK:
		leg_amount = 0.012
	# Slightly thicker sneakers, without modifying the ground-contact height.
	var shoe := (1.0 - smoothstep(0.06, 0.11, v.y)) * smoothstep(-0.006, 0.025, v.y)
	var sleeve_end := 0.47
	if outfit == Looks.OUTFIT_STREET_TEE:
		sleeve_end = 0.51
	elif outfit == Looks.OUTFIT_STREET_LOOSE:
		sleeve_end = 0.56
	elif goalkeeper:
		sleeve_end = 0.715
	var sleeve := smoothstep(0.32, 0.40, ax) * (1.0 - smoothstep(sleeve_end - 0.025, sleeve_end + 0.008, ax))
	sleeve *= smoothstep(1.18, 1.25, v.y) * (1.0 - smoothstep(1.49, 1.55, v.y))
	var sleeve_amount := 0.018 if outfit != Looks.OUTFIT_STREET_TANK else 0.0
	if outfit == Looks.OUTFIT_STREET_TEE:
		sleeve_amount = 0.028
	elif outfit == Looks.OUTFIT_STREET_LOOSE:
		sleeve_amount = 0.040
	elif outfit == Looks.OUTFIT_COURT_PANEL or outfit == Looks.OUTFIT_KEEPER:
		sleeve_amount = 0.022
	var result := v + normal * (torso * shirt_amount + leg * leg_amount + sleeve * sleeve_amount)
	var sneaker := 1.35 if Looks.is_street_outfit(outfit) else 1.0
	result.x += normal.x * shoe * 0.013 * sneaker
	result.z += normal.z * shoe * 0.018 * sneaker
	return result


static func body_mesh(src: ArrayMesh, style: int = -1, goalkeeper: bool = false, outfit: int = Looks.OUTFIT_LEGACY, body: int = 1, face: int = 1) -> ArrayMesh:
	# Explicit outfits determine their own cut; power colours only affect
	# the material. Each imported source/fit has a single shared mesh.
	var geometry_style := style if outfit == Looks.OUTFIT_LEGACY else (0 if Looks.is_street_outfit(outfit) else -1)
	body = clampi(body, 0, 2)
	face = clampi(face, 0, 2)
	var key := "%d_%d_%d_%d_%d_%d" % [src.get_instance_id(), geometry_style, int(goalkeeper), outfit, body, face]
	if _tailored_meshes.has(key):
		var cached := _tailored_meshes[key] as ArrayMesh
		_remember_body(key, cached)
		return cached
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arr := src.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var fitted := verts.duplicate()
		var cols := PackedColorArray()
		cols.resize(verts.size())
		# The shader still sees the original bind coordinates, so patterns and
		# cuffs stay attached to the skinned fabric through every animation.
		var uv2 := PackedVector2Array()
		uv2.resize(verts.size())
		for i in verts.size():
			var v := verts[i]
			cols[i] = Color(float(region_of(v)) / 8.0, clampf(v.z / 0.4 + 0.5, 0.0, 1.0), clampf(v.x / 2.0 + 0.5, 0.0, 1.0), 1.0)
			uv2[i] = Vector2(v.y, absf(v.x))
			if normals.size() == verts.size():
				fitted[i] = physique_vertex(tailored_vertex(v, normals[i], geometry_style, goalkeeper, outfit), body, face)
			else:
				fitted[i] = physique_vertex(v, body, face)
		arr[Mesh.ARRAY_VERTEX] = fitted
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		var flags := src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		var m := src.surface_get_material(s)
		if m is BaseMaterial3D:
			_albedo = (m as BaseMaterial3D).albedo_texture
			_normal = (m as BaseMaterial3D).normal_texture
			_rough = (m as BaseMaterial3D).roughness_texture
	_remember_body(key, out)
	if style < 0 and not goalkeeper and body == 1 and face == 1:
		_body_mesh = out
	return out


# Compile the compact variant without normal/roughness texture reads or
# anisotropic filtering. Keep the same bind-space clothing masks and colors.
static func compact_body_shader_source(source: String) -> String:
	var result := source.replace("filter_linear_mipmap_anisotropic", "filter_linear_mipmap")
	result = result.replace("uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap;\n", "")
	result = result.replace("uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap;\n", "")
	result = result.replace("uniform bool low_detail = false;\n", "")
	result = result.replace("\tif (!low_detail) {\n\t\trough = texture(rough_tex, UV).r;\n\t\tnm = texture(normal_tex, UV).rgb;\n\t\tweave = 0.97 + 0.03 * hash(floor(UV * 360.0));\n\t}\n", "")
	result = result.replace("\t\t\tif (!low_detail) {\n\t\t\t\trough = texture(rough_tex, UV).r;\n\t\t\t\tnm = texture(normal_tex, UV).rgb;\n\t\t\t}\n", "")
	result = result.replace("\tNORMAL_MAP = nm;\n", "")
	return result


static func body_material(shirt: Color, shorts: Color, socks: Color, skin: Color, gloves: bool, street_style: int = -1, accent: Color = Color.WHITE, low_detail: bool = false, outfit: int = Looks.OUTFIT_LEGACY, shoes: Color = Color("252a32")) -> ShaderMaterial:
	if _body_shader == null:
		_body_shader = Shader.new()
		_body_shader.code = """
shader_type spatial;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic;
uniform sampler2D rough_tex : hint_roughness_r, filter_linear_mipmap;
uniform vec3 skin_tone : source_color = vec3(0.8, 0.62, 0.5);
uniform vec3 shirt : source_color = vec3(0.8, 0.1, 0.1);
uniform vec3 shorts : source_color = vec3(1.0);
uniform vec3 socks : source_color = vec3(0.8, 0.1, 0.1);
uniform float gloves = 0.0;
uniform int street_style = -1;
uniform int outfit = -1;
uniform vec3 shoe_tone : source_color = vec3(0.15, 0.16, 0.19);
uniform vec3 ability_accent : source_color = vec3(1.0);
uniform float ability_active = 0.0;
uniform bool low_detail = false;
varying vec2 bind;
varying vec2 bind_signed;
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void vertex() { bind = UV2; bind_signed = vec2((COLOR.b - 0.5) * 2.0, (COLOR.g - 0.5) * 0.4); }
int region_of(float y, float ax) {
	if (y < 0.085) return 4;
	if (y < 0.46) return 3;
	if (y < 0.66) return 0;
	if (y < 0.98 && ax < 0.3) return 2;
	if (y < 1.5 && ax < 0.47) return 1;
	if (ax > 0.72 && y > 1.2 && y < 1.6) return 5;
	return 0;
}
void fragment() {
	int region = region_of(bind.x, bind.y);
	float y = bind.x;
	float ax = bind.y;
	float sx = bind_signed.x;
	bool casual = outfit >= 3;
	// Refine the original region boundaries for each cut. All coordinates
	// remain in bind space, so the sleeves and hems follow the skinning.
	if (casual) {
		float hem_y = outfit == 5 ? 0.53 : (outfit == 4 ? 0.70 : 0.60);
		if ((region == 0 || region == 2) && y > 0.46 && y < 0.98 && ax < 0.30) {
			region = y >= hem_y ? 2 : 0;
		}
		if (y > 1.20 && y < 1.53 && ax > 0.35 && ax < 0.71) {
			float sleeve_edge = outfit == 4 ? 0.405 : (outfit == 5 ? 0.56 : 0.51);
			region = ax < sleeve_edge ? 1 : 0;
		}
	} else if (outfit == 2 && y > 1.18 && y < 1.56 && ax > 0.40 && ax < 0.715) {
		region = 1;
	}
	vec3 tex = texture(albedo_tex, UV).rgb;
	float lum = dot(tex, vec3(0.299, 0.587, 0.114));
	float shade = clamp(lum / 0.28, 0.6, 1.35);
	// A softer skin finish avoids the exaggerated superhero texture contrast.
	if (street_style >= 0) { shade = mix(1.0, shade, 0.42); }
	vec3 c = skin_tone * shade;
	float accent_mask = 0.0;
	float rough = 0.82;
	vec3 nm = vec3(0.5, 0.5, 1.0);
	float weave = 1.0;
	if (!low_detail) {
		rough = texture(rough_tex, UV).r;
		nm = texture(normal_tex, UV).rgb;
		weave = 0.97 + 0.03 * hash(floor(UV * 360.0));
	}
	if (region == 1) { c = shirt * weave; rough = 0.82; nm = vec3(0.5, 0.5, 1.0); }
	else if (region == 2) { c = shorts * weave; rough = 0.8; nm = vec3(0.5, 0.5, 1.0); }
	else if (region == 3) { c = socks * weave; rough = 0.85; nm = mix(nm, vec3(0.5, 0.5, 1.0), 0.7); }
	else if (region == 4) { c = vec3(0.04); rough = 0.35; nm = vec3(0.5, 0.5, 1.0); }
	else if (region == 5 && gloves > 0.5) { c = vec3(0.92); rough = 0.7; }
	if (street_style >= 0 && gloves < 0.5) {
		// All variants keep the original skinning, mesh, texture and team shirt.
		// Short socks vary with the outfit; the old style remains supported.
		float sock_limit = outfit == 4 ? 0.135 : (outfit == 5 ? 0.23 : 0.19);
		if (region == 3 && y > sock_limit) {
			c = skin_tone * shade;
			if (!low_detail) {
				rough = texture(rough_tex, UV).r;
				nm = texture(normal_tex, UV).rgb;
			}
		} else if (region == 4) {
			c = mix(casual ? shoe_tone : vec3(0.055), ability_accent, step(0.038, y) * (casual ? 0.16 : 0.75));
			accent_mask = step(0.038, y);
			rough = 0.65;
		} else if (outfit < 0 && region == 0 && y > 0.57 && y < 0.66 && ax < 0.30) {
			c = shorts * weave;
			rough = 0.8;
			nm = vec3(0.5, 0.5, 1.0);
		}
		// Different jersey trim patterns (strength / speed / fire).
		if (region == 1 && outfit < 0) {
			float stripe = 0.0;
			if (street_style == 0) {
				stripe = step(0.31, ax) * step(ax, 0.39);
			} else if (street_style == 1) {
				float diagonal = abs(y - (1.10 + ax * 0.62));
				stripe = 1.0 - smoothstep(0.022, 0.038, diagonal);
			} else {
				stripe = max(step(0.99, y) * step(y, 1.05), step(1.38, y) * step(y, 1.43));
			}
			c = mix(c, mix(shirt, ability_accent, 0.72) * weave, stripe * 0.88);
			accent_mask = max(accent_mask, stripe);
		}
		// Wraps / wristbands follow the skinned arms rather than a rigid attachment.
		if (y > 1.18 && y < 1.59 && ax > 0.66 && ax < 0.725) {
			c = mix(vec3(0.12), ability_accent, casual ? 0.28 : 0.84) * weave;
			rough = 0.85;
			nm = vec3(0.5, 0.5, 1.0);
			accent_mask = 1.0;
		}
	}
	// Tailored, original sportswear. Detail follows the bind coordinates
	// instead of a screen-space texture or a rigid attachment.
	float front = smoothstep(0.015, 0.06, bind_signed.y);
	if (region == 1 && !casual) {
		// Contrast panels, collar, cuffs and stitched hem.
		float collar_y = 1.475 - 0.032 * (1.0 - smoothstep(0.0, 0.115, ax)) * front;
		float collar = (1.0 - smoothstep(0.012, 0.025, abs(y - collar_y))) * (1.0 - smoothstep(0.105, 0.15, ax));
		float cuff = smoothstep(0.405, 0.425, ax) * (1.0 - smoothstep(0.455, 0.47, ax));
		float hem = smoothstep(0.98, 0.992, y) * (1.0 - smoothstep(1.015, 1.025, y));
		float side_panel = smoothstep(0.215, 0.265, ax) * (1.0 - smoothstep(1.28, 1.39, y));
		c = mix(c, shirt * 0.68, side_panel * 0.70);
		vec3 trim = mix(shorts, shirt * 0.35, 0.15);
		c = mix(c, trim, max(collar, max(cuff, hem)) * 0.93);
		if (street_style < 0) {
			float shoulder = smoothstep(1.395, 1.42, y) * smoothstep(0.15, 0.21, ax);
			c = mix(c, mix(shirt, shorts, 0.5), shoulder * 0.7);
		}
		if (outfit == 1) {
			float panel = smoothstep(0.12, 0.15, ax) * (1.0 - smoothstep(0.22, 0.25, ax));
			c = mix(c, mix(shirt, shorts, 0.58), panel * 0.80);
		} else if (outfit == 2) {
			float elbow = smoothstep(0.48, 0.51, ax) * (1.0 - smoothstep(0.65, 0.69, ax));
			c = mix(c, shirt * 0.45, elbow * 0.74);
		}
		// Small original club patch; the other side has a geometric mark.
		vec2 chest = vec2((sx - 0.105) / 0.038, (y - 1.345) / 0.045);
		float patch = (1.0 - smoothstep(0.88, 1.0, length(chest))) * front;
		float patch_inner = (1.0 - smoothstep(0.58, 0.72, length(chest))) * front;
		c = mix(c, vec3(0.91, 0.90, 0.84), patch);
		c = mix(c, mix(shirt * 0.65, shorts, 0.35), patch_inner);
		float brand_mark = (1.0 - smoothstep(0.012, 0.018, abs(sx + 0.108))) *
			(1.0 - smoothstep(0.026, 0.034, abs(y - 1.345))) * front;
		c = mix(c, vec3(0.93, 0.93, 0.88), brand_mark * 0.8);
	}
	if (region == 1 && casual) {
		// Casual shirt graphics: no club badges, no uniform-looking crests.
		// Keep the dominant shirt colour readable for both teams.
		vec3 trim = mix(shirt * 0.42, shorts, 0.30);
		float collar_y = 1.465 - 0.038 * (1.0 - smoothstep(0.0, 0.12, ax)) * front;
		float collar = (1.0 - smoothstep(0.010, 0.022, abs(y - collar_y))) * (1.0 - smoothstep(0.12, 0.16, ax));
		float sleeve_edge = outfit == 4 ? 0.405 : (outfit == 5 ? 0.56 : 0.51);
		float cuff = smoothstep(sleeve_edge - 0.024, sleeve_edge - 0.013, ax) * (1.0 - smoothstep(sleeve_edge - 0.004, sleeve_edge, ax));
		float hem = (1.0 - smoothstep(0.006, 0.014, abs(y - 0.995))) * (1.0 - smoothstep(0.28, 0.35, ax));
		c = mix(c, trim, max(collar, max(cuff, hem)) * 0.80);
		if (outfit == 3) {
			float band = smoothstep(1.24, 1.25, y) * (1.0 - smoothstep(1.27, 1.28, y));
			c = mix(c, mix(shirt, shorts, 0.25), band * front * 0.50);
		} else if (outfit == 4) {
			float arm_trim = smoothstep(0.26, 0.30, ax) * smoothstep(1.26, 1.36, y);
			c = mix(c, trim, arm_trim * 0.65);
		} else {
			float pocket = (1.0 - smoothstep(0.035, 0.045, abs(sx - 0.14))) * (1.0 - smoothstep(0.035, 0.048, abs(y - 1.29))) * front;
			c = mix(c, shirt * 0.76, pocket * 0.80);
		}
		// Broad, inexpensive fabric shading, independent of superhero muscle maps.
		float drape = 0.5 + 0.5 * cos(sx * 42.0 + y * 5.0);
		float fold = (1.0 - smoothstep(1.04, 1.28, y)) * smoothstep(0.02, 0.10, ax);
		c *= 1.0 - drape * fold * 0.10;
		float seam = max(collar, cuff);
		accent_mask = max(accent_mask, seam * 0.8);
		c = mix(c, ability_accent, seam * ability_active * 0.28);
	}
	if (region == 2 || (outfit < 0 && street_style >= 0 && region == 0 && y > 0.60 && y < 0.66 && ax < 0.30)) {
		float stripe = smoothstep(0.242, 0.255, ax) * (1.0 - smoothstep(0.282, 0.30, ax));
		c = mix(c, mix(shirt, vec3(0.94), 0.18), stripe * (casual ? 0.35 : 0.9));
		if (casual) {
			float short_hem = outfit == 5 ? 0.545 : (outfit == 4 ? 0.715 : 0.615);
			float waistband = smoothstep(0.945, 0.955, y) * (1.0 - smoothstep(0.972, 0.98, y));
			c = mix(c, shorts * 0.67, waistband * 0.8);
			float edge = 1.0 - smoothstep(0.01, 0.02, abs(y - short_hem));
			c = mix(c, shorts * 0.66, edge * 0.65);
		}
	}
	float sock_edge = outfit == 4 ? 0.135 : (outfit == 5 ? 0.23 : 0.19);
	if (region == 3 && (street_style < 0 || y < sock_edge)) {
		float sock_top = 0.44;
		if (street_style >= 0) { sock_top = sock_edge - 0.014; }
		float stripe = 1.0 - smoothstep(0.012, 0.019, abs(y - sock_top));
		c = mix(c, shorts, stripe * 0.9);
	}
	if (region == 4) {
		if (outfit >= 0 && !casual) {
			c = shoe_tone;
		}
		float sole = 1.0 - smoothstep(0.018, 0.032, y);
		vec3 sole_color = casual ? vec3(0.82, 0.81, 0.76) : vec3(0.20, 0.22, 0.25);
		c = mix(c, outfit < 0 ? vec3(0.78, 0.80, 0.78) : sole_color, sole);
		float lace_zone = smoothstep(0.035, 0.045, y) * (1.0 - smoothstep(0.075, 0.085, y));
		float lace = 1.0 - smoothstep(0.16, 0.29, abs(fract(bind_signed.y * 57.0) - 0.5));
		c = mix(c, vec3(0.70, 0.73, 0.73), lace_zone * lace * 0.48);
	}
	ALBEDO = c;
	EMISSION = ability_accent * accent_mask * ability_active * 0.72;
	ROUGHNESS = rough;
	NORMAL_MAP = nm;
	SPECULAR = street_style >= 0 ? 0.16 : 0.28;
}
"""
	if low_detail and _compact_body_shader == null:
		_compact_body_shader = Shader.new()
		_compact_body_shader.code = compact_body_shader_source(_body_shader.code)
	var m := ShaderMaterial.new()
	m.shader = _compact_body_shader if low_detail else _body_shader
	m.set_shader_parameter("albedo_tex", _albedo)
	if not low_detail:
		m.set_shader_parameter("normal_tex", _normal)
		m.set_shader_parameter("rough_tex", _rough)
		m.set_shader_parameter("low_detail", false)
	m.set_shader_parameter("skin_tone", skin)
	m.set_shader_parameter("shirt", shirt)
	m.set_shader_parameter("shorts", shorts)
	m.set_shader_parameter("socks", socks)
	m.set_shader_parameter("gloves", 1.0 if gloves else 0.0)
	m.set_shader_parameter("street_style", street_style if not gloves else -1)
	m.set_shader_parameter("outfit", outfit)
	m.set_shader_parameter("shoe_tone", shoes)
	m.set_shader_parameter("ability_accent", accent)
	m.set_shader_parameter("ability_active", 0.0)
	return m
