class_name ArenaView
extends Node3D
## Indoor arena: turf pitch (shader), LED boards and glass, goals with nets,
## concrete stands with a crowd, roof light banks, lighting and post-processing.

var crowd_mat: ShaderMaterial
var near_stand: Node3D        # stand between the side cameras and the pitch
var excitement := 0.0
var crowd_reactions := Vector3.ZERO # home, away, neutral
var crowd_time := 0.0
var crowd_paused := false
var crowd_traffic := false
var detailed_crowd := false
var nets: Array = []
var _net_t := {}
const NET_SETTLE_TIME := 3.0

const BOARD_H := 1.0
const GLASS_H := 1.6
const LINE_PX_PER_M := 20.0
const MAX_LINE_TEXTURES := 4
static var _line_textures := {}


var _low := false     # phone graphics profile
var street := false
var field_type := C.FIELD_COURT
var hx := C.HX
var hz := C.HZ
var surface_type := C.SURFACE_ASPHALT
var marker_types: Array[int] = []
var goal_markers: Array[Node3D] = []
var neighborhood_near: Node3D
var neighborhood_models: Array[Node3D] = []
var district_house_count := 0
var district_batches: Array[MultiMeshInstance3D] = []
var district_roads: MultiMeshInstance3D
const DISTRICT_HALF_LENGTH := 45.0
const DISTRICT_CROSS_X := 22.5
const DISTRICT_ROAD_WIDTH := 5.8
const DISTRICT_REAR_STREETS := [24.0, 40.0]
const DISTRICT_HOUSE_ROWS := [32.0, 49.0]
const DISTRICT_FRONT_X := [-39.5, -31.0, -12.75, -4.25, 4.25, 12.75, 31.0, 39.5]
static var _street_surface_textures := {}
static var _street_surface_shader: Shader
var fence_mat: ShaderMaterial
var city_mat: ShaderMaterial
var surface_detail: Node3D
var court_trim: Node3D
var street_identity: Node3D
var court_identity: Node3D
var street_painted_surfaces := 0
var court_spectators := 0
var street_spectators := 0
var front_wall_sections: Array[MeshInstance3D] = []
const COURT_BLUE := Color("368998")
const COURT_ZONE := Color("285c76")
const COURT_EDGE := Color("e2ad58")
const MURAL_PATH := "res://assets/art/fut_fight_mural.svg"
const FRONT_WALL_H := 0.20
const STREET_FENCE_HEIGHT := 2.6


func build(home: TeamData, away: TeamData, street_court: bool = false, field: int = C.FIELD_COURT, surface: int = -1, markers: Array[int] = []) -> void:
	field_type = C.normalize_field(field)
	hx = C.field_half_length(field_type)
	hz = C.field_half_width(field_type)
	surface_type = (C.SURFACE_DIRT if field == C.FIELD_STONES else C.SURFACE_ASPHALT) if surface < 0 else clampi(surface, C.SURFACE_ASPHALT, C.SURFACE_DIRT)
	marker_types = markers.duplicate() if markers.size() == 4 else C.marker_layout(42)
	street = street_court or field_type != C.FIELD_COURT
	var game := get_node_or_null("/root/Game") if is_inside_tree() else null
	_low = game != null and game.low_graphics()
	if street:
		near_stand = Node3D.new()
		near_stand.name = "NearFence"
		add_child(near_stand)
	_pitch()
	if field_type == C.FIELD_COURT:
		_boards()
		_goal(1.0)
		_goal(-1.0)
		if street:
			_build_court_trim()
	else:
		_improvised_goals()
	if field_type == C.FIELD_STREET:
		if surface_type == C.SURFACE_DIRT:
			_dirt_surroundings()
		else:
			_open_street_surroundings()
		_build_neighborhood()
		_build_street_detail()
		_build_street_identity()
		# The neighborhood is intentionally unpopulated. Keep the actual six
		# footballers, but no generic standing spectators or their animation.
	elif street:
		_street_surroundings()
		_build_court_identity(home, away, not (game and game.dbg("no_crowd")))
	else:
		if not (game and game.dbg("no_crowd")):
			_stands(home, away)
		else:
			near_stand = Node3D.new()
			add_child(near_stand)
		_roof()
	_lights()


func set_personal_camera_scenery(inside: bool) -> void:
	# Side cameras still remove foreground scenery. A lens constrained
	# inside the clear corridor can see the opposite side naturally.
	if near_stand != null:
		near_stand.visible = inside and field_type == C.FIELD_COURT
	if neighborhood_near != null:
		neighborhood_near.visible = inside and field_type == C.FIELD_STREET


func _process(dt: float) -> void:
	if not _net_t.is_empty():
		for n in nets:
			var id := (n as MeshInstance3D).get_instance_id()
			if not _net_t.has(id):
				continue
			var elapsed: float = float(_net_t[id]) + dt
			var mat := (n as MeshInstance3D).material_override as ShaderMaterial
			if elapsed >= NET_SETTLE_TIME:
				mat.set_shader_parameter("hit_t", NET_SETTLE_TIME)
				mat.set_shader_parameter("hit_amp", 0.0)
				_net_t.erase(id)
			else:
				_net_t[id] = elapsed
				mat.set_shader_parameter("hit_t", elapsed)
	if crowd_paused:
		return
	if excitement > 0.0:
		excitement = maxf(0.0, excitement - dt * 0.35)
		if crowd_mat:
			crowd_mat.set_shader_parameter("excite", excitement)
	if detailed_crowd and crowd_mat != null:
		crowd_time = fmod(crowd_time + maxf(dt, 0.0), 3600.0)
		crowd_mat.set_shader_parameter("crowd_time", crowd_time)
		var before := crowd_reactions
		var decay := dt * 0.35
		crowd_reactions = Vector3(maxf(0.0, before.x - decay), maxf(0.0, before.y - decay), maxf(0.0, before.z - decay))
		if before != crowd_reactions:
			crowd_mat.set_shader_parameter("team_excite", crowd_reactions)


func cheer(amount: float = 1.0, team: int = -1) -> void:
	var value := clampf(amount, 0.0, 1.0)
	excitement = maxf(excitement, value)
	if team == 0:
		crowd_reactions.x = maxf(crowd_reactions.x, value)
		crowd_reactions.y = minf(crowd_reactions.y, 0.16)
	elif team == 1:
		crowd_reactions.y = maxf(crowd_reactions.y, value)
		crowd_reactions.x = minf(crowd_reactions.x, 0.16)
	else:
		crowd_reactions.x = maxf(crowd_reactions.x, value)
		crowd_reactions.y = maxf(crowd_reactions.y, value)
	crowd_reactions.z = maxf(crowd_reactions.z, value * 0.65)
	if crowd_mat != null:
		crowd_mat.set_shader_parameter("excite", excitement)
		if detailed_crowd:
			crowd_mat.set_shader_parameter("team_excite", crowd_reactions)


func set_crowd_context(frozen: bool, traffic: bool) -> void:
	crowd_paused = frozen
	if traffic != crowd_traffic:
		crowd_traffic = traffic
		if detailed_crowd and crowd_mat != null:
			crowd_mat.set_shader_parameter("traffic", 1.0 if traffic else 0.0)


func _prepare_detailed_crowd() -> void:
	if crowd_mat == null:
		crowd_mat = SpectatorBatch.material()
		detailed_crowd = true


func _build_street_spectators(home: TeamData, away: TeamData) -> void:
	var entries := SpectatorBatch.street_entries(home, away, hz, _low, surface_type)
	_prepare_detailed_crowd()
	var audience := SpectatorBatch.attach(street_identity, "NeighborhoodSpectators", entries, true, _low, crowd_mat)
	if audience != null:
		street_spectators = audience.multimesh.instance_count


# ------------------------------------------------------------------ pitch

func _line_texture() -> ImageTexture:
	# Surface paint is immutable and depends only on field dimensions/rules.
	# Asphalt and dirt of the same size reuse their chalk markings.
	var key := Vector3(float(field_type), hx, hz)
	if not _line_textures.has(key):
		Looks.remember_resource(_line_textures, key, _build_line_texture(), MAX_LINE_TEXTURES)
	var cached := _line_textures[key] as ImageTexture
	Looks.remember_resource(_line_textures, key, cached, MAX_LINE_TEXTURES)
	return cached


func _build_line_texture() -> ImageTexture:
	## White line markings on transparent, sampled by the turf shader.
	var w := int(hx * 2.0 * LINE_PX_PER_M)
	var h := int(hz * 2.0 * LINE_PX_PER_M)
	var img := Image.create(w, h, false, Image.FORMAT_LA8)
	img.fill(Color(0, 0, 0, 0))
	var line := Color(1, 1, 1, 1)
	var lw := 3
	if field_type != C.FIELD_COURT:
		# The curbs define sidelines; only small chalk goal marks remain.
		var gw := int(C.goal_half_width(field_type) * LINE_PX_PER_M)
		for sx in [0, w - 3]:
			img.fill_rect(Rect2i(sx, h / 2 - gw, 3, gw * 2), line)
		img.generate_mipmaps()
		return ImageTexture.create_from_image(img)
	# Boundary follows the rounded physics perimeter instead of square corners.
	var corner := roundi(C.CORNER_R * LINE_PX_PER_M)
	img.fill_rect(Rect2i(corner, 0, w - corner * 2, lw), line)
	img.fill_rect(Rect2i(corner, h - lw, w - corner * 2, lw), line)
	img.fill_rect(Rect2i(0, corner, lw, h - corner * 2), line)
	img.fill_rect(Rect2i(w - lw, corner, lw, h - corner * 2), line)
	for sx in [0, 1]:
		for sy in [0, 1]:
			var cx := corner if sx == 0 else w - corner - 1
			var cy := corner if sy == 0 else h - corner - 1
			for ox in range(-corner, corner + 1):
				if (sx == 0 and ox > 0) or (sx == 1 and ox < 0):
					continue
				for oy in range(-corner, corner + 1):
					if (sy == 0 and oy > 0) or (sy == 1 and oy < 0):
						continue
					var d := Vector2(ox, oy).length()
					if d >= corner - lw and d <= corner:
						img.set_pixel(clampi(cx + ox, 0, w - 1), clampi(cy + oy, 0, h - 1), line)
	img.fill_rect(Rect2i(w / 2 - 1, 0, lw, h), line)
	_circle(img, Vector2(w / 2.0, h / 2.0), 3.0 * LINE_PX_PER_M, lw, line)
	_disc(img, Vector2(w / 2.0, h / 2.0), 3, line)
	for side in [0, 1]:
		var bw := int(C.BOX_DEPTH * LINE_PX_PER_M)
		var bx := 0 if side == 0 else w - bw
		var by := int((hz - C.BOX_HW) * LINE_PX_PER_M)
		var bh := int(C.BOX_HW * 2.0 * LINE_PX_PER_M)
		_rect_outline(img, Rect2i(bx, by, bw, bh), lw, line)
		var sx := int((C.BOX_DEPTH - 1.8) * LINE_PX_PER_M)
		_disc(img, Vector2(sx if side == 0 else w - sx, h / 2.0), 3, line)
		var gx := 0 if side == 0 else w - lw
		img.fill_rect(Rect2i(gx, int((hz - C.GOAL_HW) * LINE_PX_PER_M), lw, int(C.GOAL_HW * 2.0 * LINE_PX_PER_M)), line)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


# Bake two reusable, seamless detail textures once. The street shader
# samples the surface and the existing goal chalk, instead of evaluating
# several procedural noise functions per visible fragment every frame.
static func street_surface_color(surface: int) -> Color:
	return Color("a47d54") if surface == C.SURFACE_DIRT else Color("777c7e")


static func street_surface_texture(surface: int) -> ImageTexture:
	var key := clampi(surface, C.SURFACE_ASPHALT, C.SURFACE_DIRT)
	if _street_surface_textures.has(key):
		return _street_surface_textures[key] as ImageTexture
	var img := Image.create(128, 128, false, Image.FORMAT_RGB8)
	var base := street_surface_color(key)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1843 + key
	for y in 128:
		for x in 128:
			# Integer-frequency periodic variation, fine grain and no seams.
			var broad := sin(TAU * float(x) / 64.0) * cos(TAU * float(y) / 64.0) * 0.045
			var grain := rng.randf_range(-0.038, 0.038)
			var k := 1.0 + broad + grain
			img.set_pixel(x, y, Color(base.r * k, base.g * k, base.b * k))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_street_surface_textures[key] = tex
	return tex


func _street_pitch() -> void:
	if _street_surface_shader == null:
		_street_surface_shader = Shader.new()
		_street_surface_shader.code = """
shader_type spatial;
uniform sampler2D ground_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D lines : filter_linear_mipmap, repeat_disable;
uniform vec2 field_size = vec2(28.0, 10.0);
varying vec2 world_xz;
void vertex() { world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz; }
void fragment() {
	vec3 base = texture(ground_tex, world_xz * 0.45).rgb;
	vec2 uv = world_xz / field_size + vec2(0.5);
	float inside = step(abs(world_xz.x), field_size.x * 0.5 + 0.05) * step(abs(world_xz.y), field_size.y * 0.5 + 0.05);
	float chalk = texture(lines, clamp(uv, vec2(0.001), vec2(0.999))).a * inside;
	ALBEDO = mix(base, vec3(0.86, 0.88, 0.84), chalk * 0.92);
	ROUGHNESS = 0.95;
	SPECULAR = 0.12;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _street_surface_shader
	material.set_shader_parameter("ground_tex", street_surface_texture(surface_type))
	material.set_shader_parameter("lines", _line_texture())
	material.set_shader_parameter("field_size", Vector2(hx * 2.0, hz * 2.0))
	var road := PlaneMesh.new()
	road.size = Vector2(DISTRICT_HALF_LENGTH * 2.0, hz * 2.0 + 0.18)
	var view := MeshInstance3D.new()
	view.name = "CourtSurface"
	view.mesh = road
	view.material_override = material
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(view)
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(160, 120)
	var floor_view := MeshInstance3D.new()
	floor_view.mesh = floor_mesh
	floor_view.position.y = -0.025
	floor_view.material_override = Looks.mat(Color("899474") if surface_type == C.SURFACE_DIRT else Color("a5a099"), 1.0)
	floor_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_view)


func _pitch() -> void:
	if field_type == C.FIELD_STREET:
		_street_pitch()
		return
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform sampler2D lines : filter_linear_mipmap_anisotropic;
uniform vec3 grass_a : source_color = vec3(0.17, 0.33, 0.15);
uniform vec3 grass_b : source_color = vec3(0.15, 0.29, 0.13);
uniform vec2 size = vec2(40.0, 24.0);
uniform bool street = false;
uniform int field_type = 0;
uniform vec3 court_main : source_color = vec3(0.20, 0.48, 0.61);
uniform vec3 court_zone : source_color = vec3(0.14, 0.33, 0.42);
uniform vec3 court_edge : source_color = vec3(0.85, 0.61, 0.28);
uniform float corner_radius = 3.5;
uniform float box_depth = 7.0;
uniform float box_half_width = 7.5;
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 w = wpos.xz;
	float band = step(0.5, fract((w.x + size.x * 0.5) / 4.0));
	vec3 g = mix(grass_a, grass_b, band);
	float n = vnoise(w * 0.6) * 0.5 + vnoise(w * 3.1) * 0.3 + hash(floor(w * 60.0)) * 0.2;
	g *= 0.86 + n * 0.26;
	float wear = smoothstep(0.55, 0.0, length(w) / 6.0) * 0.07;
	g = mix(g, vec3(0.3, 0.33, 0.2), wear);
	vec2 uv = (w + size * 0.5) / size;
	float l = texture(lines, clamp(uv, vec2(0.001), vec2(0.999))).a;
	if (street && field_type == 0) {
		// Painted sports surface: one clear playing area, contrasting penalty
		// boxes and a warm trim outside the rounded rebound boundary.
		vec2 q = abs(w) - (size * 0.5 - vec2(corner_radius));
		float signed_dist = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - corner_radius;
		float zone = smoothstep(-0.07, 0.07, abs(w.x) - (size.x * 0.5 - box_depth)) *
			(1.0 - smoothstep(-0.07, 0.07, abs(w.y) - box_half_width));
		g = mix(court_main, court_zone, zone);
		float wear_tone = smoothstep(0.12, 0.9, vnoise(w * 0.18));
		g *= 0.96 + n * 0.065 + wear_tone * 0.065;
		float edge = smoothstep(-0.32, -0.18, signed_dist) * (1.0 - smoothstep(0.16, 0.30, signed_dist));
		g = mix(g, court_edge, edge);
		g = mix(g, vec3(0.13, 0.17, 0.20), smoothstep(0.25, 0.48, signed_dist));
		l *= 1.0 - smoothstep(0.07, 0.23, signed_dist);
	}

	if (field_type == 1) {
		g = vec3(0.277, 0.283, 0.285) + (vnoise(w * 0.45) - 0.5) * 0.055;
		g += (hash(floor(w * 42.0)) - 0.5) * 0.042;
		float crack = abs(vnoise(w * 0.23 + vec2(vnoise(w * 2.0), 0.0)) - 0.5);
		g *= mix(0.89, 1.0, smoothstep(0.003, 0.012, crack));
	} else if (field_type == 2) {
		float soil = vnoise(w * 0.32) * 0.65 + vnoise(w * 2.0) * 0.35;
		g = mix(vec3(0.37, 0.22, 0.12), vec3(0.64, 0.43, 0.24), soil);
		g += (hash(floor(w * 45.0)) - 0.5) * 0.075;
	}
	if (field_type != 0) { l *= step(abs(w.x), size.x * 0.5 + 0.05) * step(abs(w.y), size.y * 0.5 + 0.05); }
	ALBEDO = mix(g, vec3(0.86, 0.88, 0.84), l * 0.92);
	ROUGHNESS = mix(0.95, 0.8, l);
	SPECULAR = 0.2;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("lines", _line_texture())
	m.set_shader_parameter("street", street)
	m.set_shader_parameter("court_main", COURT_BLUE)
	m.set_shader_parameter("court_zone", COURT_ZONE)
	m.set_shader_parameter("court_edge", COURT_EDGE)
	m.set_shader_parameter("corner_radius", C.CORNER_R)
	m.set_shader_parameter("box_depth", C.BOX_DEPTH)
	m.set_shader_parameter("box_half_width", C.BOX_HW)
	m.set_shader_parameter("field_type", 0 if field_type == C.FIELD_COURT else (2 if surface_type == C.SURFACE_DIRT else 1))
	m.set_shader_parameter("size", Vector2(hx * 2.0, hz * 2.0))
	var pm := PlaneMesh.new()
	pm.size = Vector2(hx * 2.0 + C.GOAL_DEPTH * 2.0 + 0.4, hz * 2.0 + 0.4) if field_type == C.FIELD_COURT else Vector2(72.0, hz * 2.0 + 0.18)
	var mi := MeshInstance3D.new()
	mi.name = "CourtSurface"
	mi.mesh = pm
	mi.material_override = m
	add_child(mi)
	var floor_m := PlaneMesh.new()
	floor_m.size = Vector2(160, 120)
	var fm := MeshInstance3D.new()
	fm.mesh = floor_m
	fm.position.y = -0.02
	var outer_color := Color("333b41") if street else Color("202326")
	if field_type == C.FIELD_STREET and surface_type == C.SURFACE_DIRT:
		outer_color = Color("80613b")
	fm.material_override = Looks.mat(outer_color, 1.0)
	add_child(fm)


func _circle(img: Image, c: Vector2, r: float, lw: int, col: Color) -> void:
	var steps := int(r * 8.0)
	for i in steps:
		var a := TAU * i / steps
		var p := c + Vector2(cos(a), sin(a)) * r
		img.fill_rect(Rect2i(int(p.x) - lw / 2, int(p.y) - lw / 2, lw, lw), col)


func _disc(img: Image, c: Vector2, r: int, col: Color) -> void:
	for y in range(-r, r + 1):
		for x in range(-r, r + 1):
			if x * x + y * y <= r * r:
				var px := int(c.x) + x
				var py := int(c.y) + y
				if px >= 0 and py >= 0 and px < img.get_width() and py < img.get_height():
					img.set_pixel(px, py, col)


func _rect_outline(img: Image, r: Rect2i, lw: int, col: Color) -> void:
	img.fill_rect(Rect2i(r.position.x, r.position.y, r.size.x, lw), col)
	img.fill_rect(Rect2i(r.position.x, r.end.y - lw, r.size.x, lw), col)
	img.fill_rect(Rect2i(r.position.x, r.position.y, lw, r.size.y), col)
	img.fill_rect(Rect2i(r.end.x - lw, r.position.y, lw, r.size.y), col)


# ------------------------------------------------------------------ boards

func _board(a: Vector2, b: Vector2, ad: String = "", ad_col: Color = Color.WHITE) -> void:
	var mid := (a + b) * 0.5
	var d := b - a
	var len := d.length()
	var n := Vector2(-d.y, d.x).normalized()
	if n.dot(mid) < 0.0:
		n = -n
	var yaw := -atan2(d.y, d.x)
	var p := mid + n * 0.1
	if street:
		_street_board(mid, n, yaw, len, ad, ad_col)
		return
	# board body (dark) with a lighter kick plate
	_box_at(Vector3(len + 0.04, BOARD_H, 0.2), Vector3(p.x, BOARD_H * 0.5, p.y), yaw, Looks.mat(Color("15181d"), 0.6))
	_box_at(Vector3(len + 0.04, 0.18, 0.22), Vector3(p.x, 0.09, p.y), yaw, Looks.mat(Color("d4d4d4"), 0.7))
	_box_at(Vector3(len + 0.04, 0.06, 0.24), Vector3(p.x, BOARD_H, p.y), yaw, Looks.mat(Color("2b2f36"), 0.5))
	# glass with thin posts
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.8, 0.9, 1.0, 0.07)
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.roughness = 0.05
	gm.metallic_specular = 0.9
	gm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var gi := _box_at(Vector3(len + 0.04, GLASS_H, 0.03), Vector3(p.x, BOARD_H + GLASS_H * 0.5, p.y), yaw, gm)
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# LED advert, glowing softly on the dark board
	if ad != "" and len > 4.0:
		var lbl := Label3D.new()
		lbl.text = ad
		lbl.font_size = 80
		lbl.pixel_size = 0.0055
		lbl.modulate = ad_col
		lbl.outline_size = 0
		lbl.shaded = false
		var inner := mid + n * -0.004
		lbl.position = Vector3(inner.x, BOARD_H * 0.58, inner.y)
		lbl.rotation.y = atan2(-n.x, -n.y)
		add_child(lbl)


func _box_at(size: Vector3, at: Vector3, yaw: float, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = Looks.box(size)
	mi.material_override = m
	mi.position = at
	mi.rotation.y = yaw
	add_child(mi)
	return mi


func _boards() -> void:
	var ads := ["BATTLE KICK", "DOMINE A QUADRA", "SEM LIMITES", "FUTEBOL DE RUA"] if street else ["OPENPITCHBOX", "SEM LATERAIS", "6 CONTRA 6", "FUTEBOL LIVRE"]
	var ad_cols := [Color("e5e7eb"), Color("fbbf24"), Color("7dd3fc"), Color("86efac")]
	var cx := hx - C.CORNER_R
	var cz := hz - C.CORNER_R
	var segs := 4
	for side: float in [-1.0, 1.0]:
		for i in segs:
			var x0 := -cx + 2.0 * cx * i / segs
			var x1 := -cx + 2.0 * cx * (i + 1) / segs
			var k := (i + (0 if side > 0 else 2)) % 4
			_board(Vector2(x0, side * hz), Vector2(x1, side * hz), ads[k], ad_cols[k])
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			_board(Vector2(sx * hx, sz * C.GOAL_HW), Vector2(sx * hx, sz * cz))
		# wall above and around the goal
		_box_at(Vector3(0.2, BOARD_H + GLASS_H - C.GOAL_H, C.GOAL_HW * 2.0 + 0.2), Vector3(sx * (hx + C.GOAL_DEPTH + 0.1), C.GOAL_H + (BOARD_H + GLASS_H - C.GOAL_H) * 0.5, 0), 0.0, Looks.mat(Color("15181d"), 0.6))
		_box_at(Vector3(0.2, C.GOAL_H, C.GOAL_HW * 2.0 + 0.2), Vector3(sx * (hx + C.GOAL_DEPTH + 0.25), C.GOAL_H * 0.5, 0), 0.0, Looks.mat(Color("15181d"), 0.6))
	var steps := 6
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var c := Vector2(sx * cx, sz * cz)
			for i in steps:
				var a0 := PI * 0.5 * i / steps
				var a1 := PI * 0.5 * (i + 1) / steps
				_board(c + Vector2(cos(a0) * sx, sin(a0) * sz) * C.CORNER_R, c + Vector2(cos(a1) * sx, sin(a1) * sz) * C.CORNER_R)


# ------------------------------------------------------------------ street-court presentation (no gameplay colliders)

func _chain_link_material() -> ShaderMaterial:
	if fence_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
render_mode cull_disabled;
varying vec2 local_m;
void vertex() { local_m = VERTEX.xy; }
void fragment() {
	vec2 d = vec2(local_m.x + local_m.y, local_m.x - local_m.y);
	vec2 wire = abs(fract(d / 0.28 + 0.5) - 0.5);
	float dist = min(wire.x, wire.y);
	float width = clamp(fwidth(dist), 0.025, 0.14);
	ALPHA = 1.0 - smoothstep(0.035, 0.035 + width, dist);
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	ALBEDO = vec3(0.19, 0.23, 0.24);
	METALLIC = 0.35;
	ROUGHNESS = 0.7;
}
"""
		fence_mat = ShaderMaterial.new()
		fence_mat.shader = sh
	return fence_mat


func _street_board(mid: Vector2, normal: Vector2, yaw: float, length: float, ad: String, tint: Color) -> void:
	var outer := mid + normal * 0.1
	var p := Vector3(outer.x, 0, outer.y)
	# The near half of the rebound wall is only a low visual edge.
	# The independent SimBall collision boundary remains full height.
	var front := mid.y > hz - C.CORNER_R - 0.15
	var parent: Node3D = near_stand if front else self
	var wall_h := FRONT_WALL_H if front else BOARD_H
	var concrete := Looks.mat(Color("334953"), 0.98)
	var base := _box_at(Vector3(length + 0.04, wall_h, 0.20), p + Vector3.UP * wall_h * 0.5, yaw, concrete)
	base.name = "ReboundWall"
	if front:
		front_wall_sections.append(base)
	var cap := _box_at(Vector3(length + 0.04, 0.065, 0.24), p + Vector3.UP * (wall_h + 0.02), yaw, Looks.mat(COURT_EDGE, 0.8))
	cap.name = "ReboundWallTrim"
	_box_at(Vector3(length + 0.04, 0.06, 0.24), p + Vector3.UP * 0.035, yaw, Looks.mat(Color("202f36")))
	var fence := MeshInstance3D.new()
	fence.name = "ChainLink"
	var mesh := QuadMesh.new()
	mesh.size = Vector2(length, STREET_FENCE_HEIGHT)
	fence.mesh = mesh
	fence.material_override = _chain_link_material()
	fence.position = p + Vector3.UP * (BOARD_H + STREET_FENCE_HEIGHT * 0.5)
	fence.rotation.y = yaw
	fence.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(fence)
	var steel := Looks.mat(Color("39494b"), 0.55)
	var rail := _box_at(Vector3(length + 0.04, 0.075, 0.075), p + Vector3.UP * (BOARD_H + STREET_FENCE_HEIGHT), yaw, steel)
	if parent != self:
		rail.reparent(parent, false)
	var tangent := Vector3(cos(yaw), 0.0, -sin(yaw))
	var post := _box_at(Vector3(0.085, STREET_FENCE_HEIGHT, 0.085), p - tangent * (length * 0.5) + Vector3.UP * (BOARD_H + STREET_FENCE_HEIGHT * 0.5), yaw, steel)
	if parent != self:
		post.reparent(parent, false)
	if ad != "" and length > 4.0 and not front:
		var label := Label3D.new()
		label.name = "CourtMural"
		label.text = ad
		label.font_size = 96
		label.pixel_size = 0.005
		label.modulate = tint
		label.outline_size = 6
		label.outline_modulate = Color("25333a")
		label.shaded = true
		var inside := mid - normal * 0.015
		label.position = Vector3(inside.x, 0.56, inside.y)
		label.rotation.y = atan2(-normal.x, -normal.y)
		add_child(label)


func _build_court_trim() -> void:
	court_trim = Node3D.new()
	court_trim.name = "FutFightArchitecture"
	add_child(court_trim)
	# Low platforms and a painted walkway frame the court from the high camera.
	var walkway := Looks.mat(Color("44545b"), 0.95)
	var rim := Looks.mat(Color("293941"), 0.90)
	for side: float in [-1.0, 1.0]:
		var strip := _box_at(Vector3(hx * 2.0 + 3.8, 0.08, 2.4), Vector3(0, -0.045, side * (hz + 1.43)), 0.0, walkway)
		strip.name = "CourtWalkway"
		strip.reparent(court_trim, false)
		var outer := _box_at(Vector3(hx * 2.0 + 3.8, 0.14, 0.22), Vector3(0, 0.035, side * (hz + 2.72)), 0.0, rim)
		outer.reparent(court_trim, false)
	# Name painted on the ground behind the far touchline, not over players.
	var sign := Label3D.new()
	sign.name = "FutFightFloorSign"
	sign.text = "FUT FIGHT"
	sign.font_size = 128
	sign.pixel_size = 0.014
	sign.rotation.x = -PI * 0.5
	sign.position = Vector3(0, 0.025, -hz - 1.35)
	sign.modulate = Color("e1b56c")
	sign.outline_size = 0
	sign.shaded = false
	court_trim.add_child(sign)


func _city_facade() -> ShaderMaterial:
	if city_mat == null:
		var sh := Shader.new()
		sh.code = """
shader_type spatial;
varying vec3 lp;
varying vec3 ln;
varying vec2 building_key;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1,311.7))) * 43758.5453); }
void vertex() { lp = VERTEX; ln = NORMAL; building_key = MODEL_MATRIX[3].xz; }
void fragment() {
	float side = step(abs(ln.x), abs(ln.z));
	vec2 wall = vec2(mix(lp.z, lp.x, side), lp.y);
	vec2 grid = wall / vec2(2.25, 2.7);
	vec2 f = fract(grid);
	float window = step(0.21, f.x) * step(f.x, 0.77) * step(0.22, f.y) * step(f.y, 0.76);
	window *= 1.0 - step(0.7, abs(ln.y));
	float rnd = hash(floor(grid));
	float variety = hash(floor(building_key * 0.37));
	vec3 facade = mix(vec3(0.25, 0.32, 0.36), vec3(0.53, 0.43, 0.33), variety);
	facade += (hash(floor(wall * 0.32)) - 0.5) * 0.035;
	float sill = step(0.16, f.x) * step(f.x, 0.82) * step(0.16, f.y) * step(f.y, 0.80);
	sill *= 1.0 - step(0.7, abs(ln.y));
	float frame = max(1.0 - smoothstep(0.018, 0.034, abs(f.x - 0.49)), 1.0 - smoothstep(0.018, 0.03, abs(f.y - 0.49)));
	vec3 pane = mix(vec3(0.12, 0.23, 0.30), vec3(0.78, 0.60, 0.34), step(0.84, rnd));
	pane = mix(pane, pane * 0.42, frame);
	vec3 trim = facade * 0.65;
	ALBEDO = mix(mix(facade, trim, sill), pane, window);
	EMISSION = pane * window * step(0.84, rnd) * 0.16;
	ROUGHNESS = 0.9;
}
"""
		city_mat = ShaderMaterial.new()
		city_mat.shader = sh
	return city_mat


func _street_surroundings() -> void:
	var pavement := Looks.mat(Color("64686b"), 1.0)
	var dark := Looks.mat(Color("242d32"), 0.85)
	var steel := Looks.mat(Color("3b484f"), 0.6)
	var seat := Looks.mat(Color("975d3c"), 0.92)
	var city := _city_facade()
	var roofs := SceneryBatch.new()
	var benches := SceneryBatch.new()
	var supports := SceneryBatch.new()
	var housings := SceneryBatch.new()
	var lamps := SceneryBatch.new()
	var random := RandomNumberGenerator.new()
	random.seed = 812
	# Keep the background on the far side, clear of all four playable cameras.
	for i in 9:
		var height := random.randf_range(8.0, 19.0)
		var x := -48.0 + i * 12.0
		var depth := random.randf_range(9.0, 13.0)
		var width := random.randf_range(8.0, 11.5)
		var building := _box_at(Vector3(width, height, depth), Vector3(x, height * 0.5, -35.0 - random.randf_range(0.0, 4.0)), 0.0, city)
		building.name = "CityBlock"
		roofs.add_piece(building.position + Vector3.UP * (height * 0.5 + 0.12), Vector3(width + 0.4, 0.3, depth + 0.4), Color.WHITE)
	roofs.attach(self, "CityRoofCaps", null, dark, not _low)
	_box_at(Vector3(71.0, 0.08, 5.5), Vector3(0, 0.02, -hz - 5.2), 0.0, pavement)
	_box_at(Vector3(71.0, 0.25, 0.23), Vector3(0, 0.1, -hz - 2.7), 0.0, dark)
	# Original geometry, no downloaded art: benches, mural wall and floodlights.
	for x: float in [-17.0, -6.0, 6.0, 17.0]:
		var z := -hz - 3.6
		benches.add_piece(Vector3(x, 0.55, z), Vector3(2.8, 0.12, 0.55), Color.WHITE)
		benches.add_piece(Vector3(x, 0.92, z - 0.23), Vector3(2.8, 0.45, 0.12), Color.WHITE)
		for dx: float in [-1.0, 1.0]:
			supports.add_piece(Vector3(x + dx, 0.28, z), Vector3(0.14, 0.55, 0.45), Color.WHITE)
	benches.attach(self, "CourtBenchSeats", null, seat, not _low)
	var lamp_mat := StandardMaterial3D.new()
	lamp_mat.albedo_color = Color("fff2c4")
	lamp_mat.emission_enabled = true
	lamp_mat.emission = Color("ffe0a0")
	lamp_mat.emission_energy_multiplier = 2.5
	for x: float in [-19.0, 0.0, 19.0]:
		var z := -hz - 2.0
		supports.add_piece(Vector3(x, 4.0, z), Vector3(0.24, 8.0, 0.24), Color.WHITE)
		housings.add_piece(Vector3(x, 7.9, z + 0.4), Vector3(2.0, 0.45, 0.65), Color.WHITE)
		lamps.add_piece(Vector3(x, 7.9, z + 0.75), Vector3(1.8, 0.30, 0.06), Color.WHITE)
		if not _low:
			var light := SpotLight3D.new()
			light.position = Vector3(x, 7.6, z + 0.85)
			add_child(light)
			light.basis = Basis.looking_at(Vector3(x * 0.75, 0, -5.0) - light.position)
			light.light_color = Color("ffe4b5")
			light.light_energy = 1.25
			light.spot_range = 24.0
			light.spot_angle = 58.0
			light.shadow_enabled = false
	supports.attach(self, "CourtSteelSupports", null, steel, not _low)
	housings.attach(self, "CourtLampHousings", null, dark, not _low)
	lamps.attach(self, "CourtLampPanels", null, lamp_mat, not _low)
	# Large lettering on the far retaining wall rather than licensed street art.
	var mural := _box_at(Vector3(15.0, 3.5, 0.4), Vector3(0, 1.75, -hz - 9.2), 0.0, Looks.mat(Color("28454b"), 0.95))
	mural.name = "MuralWall"
	# A single original vector mural gives the arena a readable identity
	# without a real sponsor, copyrighted artwork or extra light sources.
	var painting := MeshInstance3D.new()
	painting.name = "FutFightMuralArt"
	var panel := QuadMesh.new()
	panel.size = Vector2(14.8, 3.30)
	painting.mesh = panel
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load(MURAL_PATH)
	paint.roughness = 0.94
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	painting.material_override = paint
	painting.position = Vector3(0, 1.75, -hz - 8.985)
	painting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(painting)
	var title := Label3D.new()
	title.text = "FUT FIGHT"
	title.font_size = 160
	title.pixel_size = 0.012
	title.position = Vector3(0, 1.8, -hz - 8.94)
	title.modulate = Color("fff2d6")
	title.outline_size = 12
	title.outline_modulate = Color("17232b")
	add_child(title)


# ------------------------------------------------------------------ open fields and improvised goals

func _improvised_goals() -> void:
	for side: float in [-1.0, 1.0]:
		for zside: float in [-1.0, 1.0]:
			var marker := Node3D.new()
			var marker_kind := marker_types[goal_markers.size()]
			marker.name = "SandalGoalMarker" if marker_kind == C.MARKER_SANDAL else "StoneGoalMarker"
			marker.set_meta("marker_kind", marker_kind)
			marker.position = Vector3(side * hx, 0.0, zside * C.goal_half_width(field_type))
			marker.scale = Vector3.ONE * (1.1 if marker_kind == C.MARKER_SANDAL else 0.85)
			add_child(marker)
			goal_markers.append(marker)
			if marker_kind == C.MARKER_SANDAL:
				_sandal(marker, side, zside)
			else:
				_stone(marker, side, zside)
		# Visual chalk only; the scoring mouth retains its exact width.
		var line := _box_at(Vector3(0.10, 0.012, C.goal_half_width(field_type) * 2.0), Vector3(side * hx, 0.012, 0), 0.0, Looks.unshaded(Color("eee6cf")))
		line.name = "GoalMouthMark"
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _marker_mesh(parent: Node3D, mesh: Mesh, at: Vector3, mat: Material, angles := Vector3.ZERO) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	node.rotation = angles
	node.material_override = mat
	parent.add_child(node)
	return node


func _sandal(marker: Node3D, side: float, zside: float) -> void:
	# Flattened oval rubber sole and raised Y-shaped straps.
	var sole := SphereMesh.new()
	sole.radius = 0.5
	sole.height = 1.0
	sole.radial_segments = 14
	sole.rings = 6
	var base := _marker_mesh(marker, sole, Vector3(0, 0.045, 0), Looks.mat(Color("e5b34c"), 0.92))
	base.scale = Vector3(0.30, 0.09, 0.62)
	var rubber := Looks.mat(Color("263a62"), 0.78)
	for end: float in [-1.0, 1.0]:
		var a := Vector3(end * 0.115, 0.075, -0.08)
		var b := Vector3(0.0, 0.14, 0.19)
		var tube := CylinderMesh.new()
		tube.top_radius = 0.028
		tube.bottom_radius = 0.028
		tube.height = a.distance_to(b)
		tube.radial_segments = 8
		var strap := _marker_mesh(marker, tube, (a + b) * 0.5, rubber)
		var axis := (b - a).normalized()
		strap.basis = Basis(Quaternion(Vector3.UP, axis))
	marker.rotation.y = side * zside * 0.28


func _stone(marker: Node3D, side: float, zside: float) -> void:
	# Low-poly asymmetric rock, easily read against the brown dirt.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var v := [Vector3(-0.32, 0, -0.23), Vector3(0.25, 0, -0.30), Vector3(0.33, 0, 0.18), Vector3(-0.22, 0, 0.30),
		Vector3(-0.17, 0.32, -0.14), Vector3(0.15, 0.40, -0.09), Vector3(0.17, 0.25, 0.17), Vector3(-0.13, 0.23, 0.20)]
	for tri in [[0, 1, 5], [0, 5, 4], [1, 2, 6], [1, 6, 5], [2, 3, 7], [2, 7, 6], [3, 0, 4], [3, 4, 7], [4, 5, 6], [4, 6, 7]]:
		for idx in tri:
			st.add_vertex(v[idx])
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("c7cbc9")
	mat.roughness = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_marker_mesh(marker, st.commit(), Vector3.ZERO, mat)
	marker.rotation.y = side * zside * 0.75


func _sidewalk_material() -> ShaderMaterial:
	# One tiled surface per side, rather than hundreds of individual bricks.
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
varying vec3 world_at;
void vertex() { world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 uv = world_at.xz / vec2(0.92, 0.58);
	uv.x += floor(uv.y) * 0.5;
	vec2 tile = floor(uv);
	vec2 f = fract(uv);
	float gap = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float seam = smoothstep(0.015, 0.045, gap);
	float variation = fract(sin(dot(tile, vec2(19.7, 37.1))) * 43758.54);
	vec3 stone = vec3(0.46, 0.47, 0.45) * (0.90 + variation * 0.18);
	ALBEDO = mix(vec3(0.28, 0.30, 0.29), stone, seam);
	ROUGHNESS = 0.98;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


static func sidewalk_segments() -> Array[Vector2]:
	var gap := DISTRICT_ROAD_WIDTH * 0.5
	return [Vector2(-DISTRICT_HALF_LENGTH, -DISTRICT_CROSS_X - gap),
		Vector2(-DISTRICT_CROSS_X + gap, DISTRICT_CROSS_X - gap),
		Vector2(DISTRICT_CROSS_X + gap, DISTRICT_HALF_LENGTH)]


func _open_street_surroundings() -> void:
	var sidewalk := _sidewalk_material()
	var curb := Looks.mat(Color("c0bcb0"), 0.95)
	for side: float in [-1.0, 1.0]:
		# Leave both junctions open; the central playable street is unchanged.
		for segment in sidewalk_segments():
			var x := (segment.x + segment.y) * 0.5
			var length := segment.y - segment.x
			var walk := _box_at(Vector3(length, 0.10, 2.16), Vector3(x, 0.025, side * (hz + 1.17)), 0, sidewalk)
			walk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var edge := _box_at(Vector3(length, 0.17, 0.18), Vector3(x, 0.08, side * (hz + 0.09)), 0, curb)
			edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _build_street_detail() -> void:
	surface_detail = Node3D.new()
	surface_detail.name = "StreetGroundDetail"
	add_child(surface_detail)
	# No shoulder strip: only small drainage covers embedded in the sidewalk.
	if surface_type == C.SURFACE_ASPHALT:
		for side: float in [-1.0, 1.0]:
			var drains := SceneryBatch.new()
			for x: float in [-11.0, -3.5, 4.0, 11.0]:
				drains.add_piece(Vector3(x, 0.084, side * (hz + 0.65)), Vector3(0.70, 0.012, 0.26), Color.WHITE)
			drains.attach(surface_detail, "DrainCoversFar" if side < 0.0 else "DrainCoversNear", null, Looks.mat(Color("42494a"), 0.85))
	# Small, flat painted road warnings beyond the goals. No nets, goal posts
	# or decorative objects are introduced into the improvised playing area.
	if surface_type == C.SURFACE_ASPHALT:
		for side: float in [-1.0, 1.0]:
			var warning := Label3D.new()
			warning.name = "SlowRoadMark"
			warning.text = "DEVAGAR"
			warning.font_size = 96
			warning.pixel_size = 0.012
			warning.rotation = Vector3(-PI * 0.5, 0.0, side * PI * 0.5)
			warning.position = Vector3(side * (hx + 4.5), 0.018, 0)
			warning.modulate = Color("d7cdb4")
			warning.outline_size = 0
			warning.shaded = false
			surface_detail.add_child(warning)


func _add_neighborhood_model(model: Node3D, parent: Node3D, at: Vector3, yaw: float, id: String) -> void:
	if model == null:
		return
	model.name = id
	model.position = at
	model.rotation.y = yaw
	NeighborhoodModels.disable_shadows(model)
	parent.add_child(model)
	neighborhood_models.append(model)


func _build_neighborhood() -> void:
	var far := Node3D.new()
	far.name = "NeighborhoodFar"
	add_child(far)
	neighborhood_near = Node3D.new()
	neighborhood_near.name = "NeighborhoodNear"
	add_child(neighborhood_near)
	# Keep the sidewalks free for players during the traffic interruption.
	# Near-side houses can be hidden by the match camera, not by the simulation.
	# The detailed frontage leaves two cross streets between the blocks.
	# Preserve imported houses near the pitch; farther rows are inexpensive
	# static batches rather than dozens of imported multi-surface scenes.
	for side: float in [-1.0, 1.0]:
		var parent := far if side < 0.0 else neighborhood_near
		for i in DISTRICT_FRONT_X.size():
			if _low and i in [0, DISTRICT_FRONT_X.size() - 1]:
				continue
			var x: float = DISTRICT_FRONT_X[i]
			var index := (i + (0 if side < 0.0 else 2)) % NeighborhoodModels.HOUSES.size()
			var house := NeighborhoodModels.house(index, 6.3 + float(i % 3) * 0.35)
			if house == null:
				continue
			var depth := NeighborhoodModels.bounds(house).size.z
			var painted := NeighborhoodModels.repaint_house(house, i + (0 if side < 0.0 else 3))
			street_painted_surfaces += painted
			house.set_meta("painted_surfaces", painted)
			house.set_meta("shopfront", index == 2)
			_add_neighborhood_model(house, parent, Vector3(x, 0.07, side * (hz + 2.65 + depth * 0.5)), 0.0 if side < 0.0 else PI, "House_%d" % i)
		for i in 3:
			var light := NeighborhoodModels.prop(1, 5.4, 1)
			_add_neighborhood_model(light, parent, Vector3(-17.0 + i * 17.0, 0.075, side * (hz + 2.40)), 0.0 if side < 0.0 else PI, "Lamp_%d" % i)
		var bin := NeighborhoodModels.prop(2, 1.0, 1)
		_add_neighborhood_model(bin, parent, Vector3(8.1 if side < 0.0 else -8.1, 0.075, side * (hz + 2.45)), 0.0, "TrashContainer")
		var wall := NeighborhoodModels.prop(0, 2.4, 0)
		_add_neighborhood_model(wall, parent, Vector3(-4.25, 0.075, side * (hz + 2.58)), 0.0, "BrickWall")
		var fence := NeighborhoodModels.prop(3, 2.8, 0)
		_add_neighborhood_model(fence, parent, Vector3(12.75, 0.075, side * (hz + 2.58)), 0.0, "MetalFence")
	_build_district_roads()
	_build_district_houses(far, -1.0)
	_build_district_houses(neighborhood_near, 1.0)
	# No parked vehicles or decorative obstacles in the carriageway.
	neighborhood_near.hide()


func _build_district_roads() -> void:
	var roads := SceneryBatch.new()
	# Asphalt/earth stays visually connected past the original traffic path.
	var color := street_surface_color(surface_type)
	for x: float in [-DISTRICT_CROSS_X, DISTRICT_CROSS_X]:
		# Split at the main road to avoid overlapping the playing surface.
		for side: float in [-1.0, 1.0]:
			var length := 55.0 - hz
			roads.add_piece(Vector3(x, 0.004, side * (hz + length * 0.5)), Vector3(DISTRICT_ROAD_WIDTH, 0.018, length), color)
	for z: float in DISTRICT_REAR_STREETS:
		for side: float in [-1.0, 1.0]:
			# Junctions share the same height/material and join seamlessly.
			for segment in sidewalk_segments():
				var length := segment.y - segment.x
				roads.add_piece(Vector3((segment.x + segment.y) * 0.5, 0.004, side * z), Vector3(length, 0.018, DISTRICT_ROAD_WIDTH), color)
	district_roads = roads.attach(self, "DistrictRoadNetwork")
	if district_roads != null:
		district_roads.set_meta("cross_streets", 2)
		district_roads.set_meta("parallel_streets", 4)


func _build_district_houses(parent: Node3D, side: float) -> void:
	var walls := SceneryBatch.new()
	var roofs := SceneryBatch.new()
	var details := SceneryBatch.new()
	var ordinal := 0
	# Two rows on each side, beyond the original imported facade. The same
	# three meshes/materials are reused for every distant building.
	for row in DISTRICT_HOUSE_ROWS.size():
		for i in DISTRICT_FRONT_X.size():
			var x: float = DISTRICT_FRONT_X[i]
			var z: float = side * float(DISTRICT_HOUSE_ROWS[row])
			var width := 5.7 + float((i + row) % 3) * 0.35
			var depth := 5.6 + float((i * 2 + row) % 3) * 0.40
			var height := 3.0 + float((i + row * 2) % 4) * 0.85
			var palette := posmod(i + row * 2 + (3 if side > 0.0 else 0), NeighborhoodModels.HOUSE_PAINT.size())
			var paint: Color = NeighborhoodModels.HOUSE_PAINT[palette]
			var roof: Color = NeighborhoodModels.ROOF_PAINT[palette % NeighborhoodModels.ROOF_PAINT.size()]
			var base := Vector3(x, height * 0.5 + 0.06, z)
			walls.add_piece(base, Vector3(width, height, depth), paint)
			var roof_height := 0.65 + float(i % 3) * 0.18
			if (i + row) % 3 == 0:
				walls.add_piece(Vector3(x, height + 0.18, z), Vector3(width + 0.24, 0.24, depth + 0.28), roof.darkened(0.18))
			else:
				roofs.add_piece(Vector3(x, height + 0.06 + roof_height * 0.5, z), Vector3(width + 0.5, roof_height, depth + 0.5), roof)
			var face := z - side * (depth * 0.5 + 0.035)
			# Readable windows and doors, no texture/rig/physics per house.
			details.add_piece(Vector3(x - width * 0.21, 1.0, face), Vector3(0.86, 1.9, 0.10), Color("625247"))
			details.add_piece(Vector3(x + width * 0.21, 1.62, face), Vector3(1.35, 1.0, 0.10), Color("4b6470"))
			if height > 4.0:
				for wx: float in [-0.23, 0.23]:
					details.add_piece(Vector3(x + width * wx, height - 1.0, face), Vector3(1.18, 0.90, 0.10), Color("546c75"))
			ordinal += 1
	var gable := PrismMesh.new()
	gable.size = Vector3.ONE
	for batch in [walls.attach(parent, "DistrictWalls"), roofs.attach(parent, "DistrictRoofs", gable), details.attach(parent, "DistrictFacadeDetails")]:
		if batch != null:
			district_batches.append(batch)
	district_house_count += ordinal


func _dirt_surroundings() -> void:
	var grass := Looks.mat(Color("637748"), 0.97)
	var wood := Looks.mat(Color("675342"), 0.95)
	var leaf := Looks.mat(Color("526b39"), 0.98)
	var trunks := SceneryBatch.new()
	var crowns := SceneryBatch.new()
	var fence := SceneryBatch.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 194
	for side: float in [-1.0, 1.0]:
		for segment in sidewalk_segments():
			var length := segment.y - segment.x
			var x := (segment.x + segment.y) * 0.5
			_box_at(Vector3(length, 0.035, 9.0), Vector3(x, 0.0, side * (hz + 6.75)), 0, grass)
			_box_at(Vector3(length, 0.05, 2.16), Vector3(x, 0.005, side * (hz + 1.17)), 0, Looks.mat(Color("a79777"), 1.0))
	for i in 12:
		var x := -42.0 + i * 7.6
		var z := -hz - rng.randf_range(16.0, 20.0)
		var h := rng.randf_range(2.2, 3.6)
		trunks.add_piece(Vector3(x, h * 0.5, z), Vector3(0.26, h, 0.26), Color.WHITE)
		crowns.add_piece(Vector3(x, h + 0.9, z), Vector3(1.0, 0.85, 1.0), Color.WHITE)
	trunks.attach(self, "DirtTreeTrunks", null, wood, not _low)
	crowns.attach(self, "DirtTreeCrowns", Looks.sphere(1.65, 3.3, 7, 4), leaf, not _low)
	# Low fence in the distance, outside the playable boundary.
	for i in 19:
		var x := -36.0 + i * 4.0
		fence.add_piece(Vector3(x, 0.5, -hz - 15.5), Vector3(0.14, 1.0, 0.14), Color.WHITE)
	fence.add_piece(Vector3(0, 0.85, -hz - 15.5), Vector3(72.0, 0.10, 0.10), Color.WHITE)
	fence.attach(self, "DirtFence", null, wood, not _low)


# ------------------------------------------------------------------ goals

func _goal(sx: float) -> void:
	var white := Looks.mat(Color("eeeeee"), 0.35)
	for pz: float in [-C.GOAL_HW, C.GOAL_HW]:
		var post := CylinderMesh.new()
		post.top_radius = C.POST_R
		post.bottom_radius = C.POST_R
		post.height = C.GOAL_H
		var pi := MeshInstance3D.new()
		pi.mesh = post
		pi.material_override = white
		pi.position = Vector3(sx * hx, C.GOAL_H * 0.5, pz)
		add_child(pi)
	var bar := CylinderMesh.new()
	bar.top_radius = C.POST_R
	bar.bottom_radius = C.POST_R
	bar.height = C.GOAL_HW * 2.0 + C.POST_R * 2.0
	var bi := MeshInstance3D.new()
	bi.mesh = bar
	bi.material_override = white
	bi.position = Vector3(sx * hx, C.GOAL_H, 0)
	bi.rotation.x = PI * 0.5
	add_child(bi)
	# net: short roof, then a sloping back down to a ground bar, side panels follow the profile
	var net := MeshInstance3D.new()
	net.mesh = _net_mesh(sx)
	net.material_override = _net_shader_material()
	net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(net)
	nets.append(net)
	# stanchions: roof bars, sloping back bars, ground bar
	var tube := Looks.mat(Color("d9d9d9"), 0.4)
	for pz: float in [-C.GOAL_HW, C.GOAL_HW]:
		_bar(Vector3(sx * hx, C.GOAL_H, pz), Vector3(sx * (hx + C.NET_TOP_DEPTH), C.GOAL_H - 0.05, pz), 0.025, tube)
		_bar(Vector3(sx * (hx + C.NET_TOP_DEPTH), C.GOAL_H - 0.05, pz), Vector3(sx * (hx + C.GOAL_DEPTH), 0.02, pz), 0.025, tube)
		_bar(Vector3(sx * hx, 0.02, pz), Vector3(sx * (hx + C.GOAL_DEPTH), 0.02, pz), 0.025, tube)
	_bar(Vector3(sx * (hx + C.GOAL_DEPTH), 0.02, -C.GOAL_HW), Vector3(sx * (hx + C.GOAL_DEPTH), 0.02, C.GOAL_HW), 0.03, tube)


func _bar(a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	add_child(mi)
	var mid := (a + b) * 0.5
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var fwd := side.cross(up).normalized()
	mi.transform = Transform3D(Basis(side, up, fwd), mid)


func _net_profile(t: float) -> Vector2:
	## Net profile from the crossbar (t=0) over the roof and down the back (t=1): (depth, height).
	var roof := C.NET_TOP_DEPTH
	var back := Vector2(C.GOAL_DEPTH - C.NET_TOP_DEPTH, C.GOAL_H).length()
	var total := roof + back
	var d := t * total
	if d <= roof:
		return Vector2(d, C.GOAL_H - sin(d / roof * PI) * 0.05)
	var k := (d - roof) / back
	var p := Vector2(roof, C.GOAL_H).lerp(Vector2(C.GOAL_DEPTH, 0.0), k)
	# slight outward belly, like a hanging net
	p.x += sin(k * PI) * 0.12
	return p


func _net_mesh(sx: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 24
	var nv := 16
	var mesh_size := 0.12   # metres per net cell
	var total := C.NET_TOP_DEPTH + Vector2(C.GOAL_DEPTH - C.NET_TOP_DEPTH, C.GOAL_H).length()
	# roof + back panel: u across the goal (z), v along the profile
	for j in nv:
		for i in nu:
			var quad: Array = []
			for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				var u := float(i + c[0]) / nu
				var v := float(j + c[1]) / nv
				var pr := _net_profile(v)
				var z := lerpf(-C.GOAL_HW, C.GOAL_HW, u)
				var sag := sin(u * PI) * 0.06 * sin(v * PI)
				quad.append([Vector3(sx * (hx + pr.x + sag), pr.y - sag * 0.5, z), Vector2(z / mesh_size, v * total / mesh_size), v])
			_quad_tris(st, quad)
	# side panels: polygon under the profile, filled down to the ground
	for pz: float in [-C.GOAL_HW, C.GOAL_HW]:
		for j in nv:
			for i in 8:
				var quad2: Array = []
				for c in [[0, 0], [1, 0], [1, 1], [0, 1]]:
					var v2 := float(j + c[0]) / nv
					var h := float(i + c[1]) / 8.0
					var pr2 := _net_profile(v2)
					var y := pr2.y * h
					var x := sx * (hx + pr2.x)
					quad2.append([Vector3(x, y, pz), Vector2((x * sx) / mesh_size, y / mesh_size), 0.5])
				_quad_tris(st, quad2)
	st.generate_normals()
	return st.commit()


func _quad_tris(st: SurfaceTool, q: Array) -> void:
	for idx in [0, 1, 2, 0, 2, 3]:
		st.set_uv(q[idx][1])
		st.set_uv2(Vector2(q[idx][2], 0))
		st.add_vertex(q[idx][0])


static var _net_shader: Shader


func _net_shader_material() -> ShaderMaterial:
	if _net_shader == null:
		_net_shader = Shader.new()
		_net_shader.code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform vec3 hit_pos = vec3(0.0, -10.0, 0.0);
uniform float hit_t = 10.0;
uniform float hit_amp = 0.0;
varying vec3 wpos;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float d = distance(w, hit_pos);
	float wave = exp(-d * d * 1.6) * sin(hit_t * 22.0 - d * 6.0) * exp(-hit_t * 3.5) * hit_amp;
	// bulge outward (away from the pitch) where the ball hit
	VERTEX.x += sign(w.x) * (wave * 0.25 + exp(-d * d * 2.5) * exp(-hit_t * 5.0) * hit_amp * 0.35);
	wpos = w;
}
void fragment() {
	vec2 g = abs(fract(UV) - 0.5);
	float line = step(0.40, max(g.x, g.y));
	if (line < 0.5) { discard; }
	ALBEDO = vec3(0.88);
	ROUGHNESS = 0.9;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _net_shader
	return m


func net_hit(pos: Vector3, strength: float) -> void:
	for n in nets:
		var mi := n as MeshInstance3D
		var mat := mi.material_override as ShaderMaterial
		if signf(pos.x) == signf(mi.get_aabb().get_center().x):
			mat.set_shader_parameter("hit_pos", pos)
			mat.set_shader_parameter("hit_amp", strength)
			_net_t[mi.get_instance_id()] = 0.0


func _net_material() -> StandardMaterial3D:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	for i in 32:
		img.set_pixel(i, 0, Color(1, 1, 1, 0.9))
		img.set_pixel(0, i, Color(1, 1, 1, 0.9))
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.albedo_color = Color(0.85, 0.85, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.3
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.uv1_scale = Vector3(14, 14, 1)
	return m


func _quad(at: Vector3, size: Vector2, rot: Vector3, m: Material) -> void:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ------------------------------------------------------------------ stands

func _fan_mesh() -> ArrayMesh:
	## A seated spectator: torso (instance colour) + head (skin), merged into one mesh.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var torso := CapsuleMesh.new()
	torso.radius = 0.17
	torso.height = 0.62
	# kept very low-poly: there are ~2000 of them (8 / 2 cost 456k triangles on a phone)
	torso.radial_segments = 6 if not _low else 5
	torso.rings = 1 if not _low else 0
	st.append_from(torso, 0, Transform3D(Basis().scaled(Vector3(1, 1, 0.75)), Vector3(0, 0, 0)))
	var tmesh := st.commit()
	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	var headm := SphereMesh.new()
	headm.radius = 0.11
	headm.height = 0.24
	headm.radial_segments = 6 if not _low else 5
	headm.rings = 3 if not _low else 2
	st2.append_from(headm, 0, Transform3D(Basis(), Vector3(0, 0.42, 0)))
	st2.commit(tmesh)
	return tmesh


func _stands(home: TeamData, away: TeamData) -> void:
	near_stand = Node3D.new()
	add_child(near_stand)
	var concrete := Looks.mat(Color("4a4d52"), 0.95)
	var seats := Looks.mat(Color("1e2a3a"), 0.8)
	var rows := 9
	var far_pos: Array = []
	var far_col: Array = []
	var near_pos: Array = []
	var near_col: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var cloth := [Color("2b2b2b"), Color("3d3d46"), Color("5b6573"), Color("7a5c48"), Color("cfcfcf"), Color("2f4a6b"), Color("6b2f2f"), Color("44553c")]
	for side: float in [-1.0, 1.0]:
		var parent: Node3D = near_stand if side > 0.0 else self
		for r in rows:
			var z := side * (hz + 1.6 + r * 0.85)
			var y := 0.5 + r * 0.5
			var step := BoxMesh.new()
			step.size = Vector3(hx * 2.0 + 8.0, y, 0.85)
			var si := MeshInstance3D.new()
			si.mesh = step
			si.material_override = concrete if r % 2 == 0 else seats
			si.position = Vector3(0, y * 0.5, z)
			parent.add_child(si)
			var x := -hx - 3.5
			while x < hx + 3.5:
				if rng.randf() < 0.8:
					var home_end := (x < 0.0)
					var col: Color
					if rng.randf() < 0.25:
						col = (home.color1 if home_end else away.color1).lerp(Color(0.3, 0.3, 0.3), 0.35)
					else:
						col = cloth[rng.randi() % cloth.size()]
					var pos := Vector3(x + rng.randf_range(-0.08, 0.08), y + 0.33, z)
					if side > 0.0:
						near_pos.append(pos)
						near_col.append(col)
					else:
						far_pos.append(pos)
						far_col.append(col)
				x += 0.52
	for sx: float in [-1.0, 1.0]:
		for r in rows - 3:
			var xx := sx * (hx + C.GOAL_DEPTH + 1.2 + r * 0.85)
			var y2 := 1.0 + r * 0.55
			var step2 := BoxMesh.new()
			step2.size = Vector3(0.85, y2, hz * 2.0 + 2.0)
			var si2 := MeshInstance3D.new()
			si2.mesh = step2
			si2.material_override = concrete if r % 2 == 0 else seats
			si2.position = Vector3(xx, y2 * 0.5, 0)
			add_child(si2)
			var zz := -hz
			while zz < hz:
				if rng.randf() < 0.75:
					var col2: Color = (home.color1 if sx < 0 else away.color1).lerp(Color(0.3, 0.3, 0.3), 0.3) if rng.randf() < 0.55 else cloth[rng.randi() % cloth.size()]
					far_pos.append(Vector3(xx, y2 + 0.33, zz + rng.randf_range(-0.08, 0.08)))
					far_col.append(col2)
				zz += 0.52
	_prepare_crowd_material()
	var fan := _fan_mesh()
	add_child(_crowd_mesh(fan, far_pos, far_col, rng))
	near_stand.add_child(_crowd_mesh(fan, near_pos, near_col, rng))


func _prepare_crowd_material() -> void:
	if crowd_mat != null:
		return
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
uniform float excite = 0.0;
varying vec3 col;
varying float is_head;
void vertex() {
	float ph = INSTANCE_CUSTOM.x;
	float sp = INSTANCE_CUSTOM.y;
	float idle = max(0.0, sin(TIME * 1.6 * sp + ph)) * 0.02;
	float jump = max(0.0, sin(TIME * 8.0 * sp + ph)) * 0.3 * excite;
	VERTEX.y += idle + jump;
	col = COLOR.rgb;
	is_head = step(0.3, VERTEX.y - idle - jump);
}
void fragment() {
	vec3 skin = vec3(0.62, 0.46, 0.36);
	ALBEDO = mix(col, skin, is_head);
	ROUGHNESS = 0.9;
}
"""
	crowd_mat = ShaderMaterial.new()
	crowd_mat.shader = sh


func _crowd_mesh(fan: Mesh, positions: Array, colors: Array, rng: RandomNumberGenerator) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = fan
	if _low:
		# phones: every other spectator
		var keep_p: Array = []
		var keep_c: Array = []
		for i in range(0, positions.size(), 2):
			keep_p.append(positions[i])
			keep_c.append(colors[i])
		positions = keep_p
		colors = keep_c
	mm.instance_count = positions.size()
	for i in positions.size():
		var p: Vector3 = positions[i]
		var yaw := atan2(-p.x, -p.z) + PI   # face the pitch centre
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), p))
		mm.set_instance_color(i, colors[i])
		mm.set_instance_custom_data(i, Color(rng.randf() * TAU, rng.randf_range(0.6, 1.4), 0, 0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = crowd_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mmi


func _roof() -> void:
	## Light banks above the long sides (emissive, picked up by glow).
	var em := StandardMaterial3D.new()
	em.albedo_color = Color(1, 1, 1)
	em.emission_enabled = true
	em.emission = Color(1.0, 0.97, 0.9)
	em.emission_energy_multiplier = 3.0
	for side: float in [-1.0, 1.0]:
		for i in 6:
			var x := -hx + 4.0 + i * (hx * 2.0 - 8.0) / 5.0
			var b := _box_at(Vector3(2.6, 0.25, 0.9), Vector3(x, 16.0, side * (hz + 4.0)), 0.0, em)
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _lights() -> void:
	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-62), deg_to_rad(22), 0)
	# Warm daylight in the neighborhood, neutral sports lighting on the
	# court. Keep exposure similar so player kits remain distinguishable.
	key.light_energy = 0.94 if field_type == C.FIELD_STREET else 0.88
	key.light_color = Color("ffebd0") if field_type == C.FIELD_STREET else Color("f4f6ff")
	key.shadow_enabled = not _low
	key.shadow_blur = 1.5
	key.directional_shadow_max_distance = 36.0 if field_type == C.FIELD_STREET else 80.0
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	add_child(key)
	if not _low:
		var fill := DirectionalLight3D.new()
		fill.rotation = Vector3(deg_to_rad(-55), deg_to_rad(202), 0)
		fill.light_energy = 0.30 if field_type == C.FIELD_STREET else 0.34
		fill.light_color = Color("dae5ff") if field_type == C.FIELD_STREET else Color("f5f3ea")
		add_child(fill)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("7297b0") if street else Color("07090c")
	if street:
		var sky_mat := ProceduralSkyMaterial.new()
		sky_mat.sky_top_color = Color("578db9")
		sky_mat.sky_horizon_color = Color("c5d2d7")
		sky_mat.ground_horizon_color = Color("b1b8b7")
		sky_mat.ground_bottom_color = Color("6b7379")
		sky_mat.sun_angle_max = 8.0
		var sky := Sky.new()
		sky.sky_material = sky_mat
		env.sky = sky
		env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b2bcc8") if field_type == C.FIELD_STREET else Color("bac8d5")
	env.ambient_light_energy = 0.63 if field_type == C.FIELD_STREET else (0.59 if street else 0.40)
	if _low:
		# Replace the secondary per-fragment light with a modest ambient fill.
		env.ambient_light_energy += 0.10 if field_type == C.FIELD_STREET else 0.12
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.95
	var forward := RenderingServer.get_current_rendering_method() == "forward_plus"
	env.ssao_enabled = forward
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.4
	env.glow_enabled = forward
	env.glow_intensity = 0.35
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.2
	if _low:
		# Compact profile: no screen-space effects or real directional shadows.
		env.ssao_enabled = false
		env.glow_enabled = false
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.02
	env.adjustment_saturation = 1.04 if street else 1.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ------------------------------------------------------------------ distinct identities, outside the physical fields

func _scenery_label(parent: Node3D, id: String, message: String, at: Vector3, pixel: float, tint: Color) -> Label3D:
	var label := Label3D.new()
	label.name = id
	label.text = message
	label.font_size = 72
	label.pixel_size = pixel
	label.position = at
	label.modulate = tint
	label.outline_size = 2
	label.outline_modulate = Color("263438")
	label.shaded = false
	parent.add_child(label)
	return label


func _build_street_identity() -> void:
	street_identity = Node3D.new()
	street_identity.name = "GozinhoNeighborhoodIdentity"
	add_child(street_identity)
	var architecture := SceneryBatch.new()
	var foliage := SceneryBatch.new()
	var far := get_node_or_null("NeighborhoodFar") as Node3D
	var stores := ["MERCEARIA", "PADARIA", "BARBEARIA"]
	var store_colors := [Color("437b6f"), Color("ac5945"), Color("516b91")]
	var shop_index := 0
	if far != null:
		for obj in far.get_children():
			if not obj.has_meta("shopfront") or not bool(obj.get_meta("shopfront")):
				continue
			var house := obj as Node3D
			var bounds := NeighborhoodModels.bounds(house)
			var face := minf(bounds.end.z + 0.045, -hz - 2.60)
			var y := minf(bounds.end.y - 0.45, maxf(1.75, bounds.size.y * 0.75))
			var width := minf(bounds.size.x * 0.70, 4.3)
			var center := Vector3(bounds.get_center().x, y, face)
			architecture.add_piece(center, Vector3(width, 0.56, 0.085), store_colors[shop_index % store_colors.size()])
			architecture.add_piece(center + Vector3(0, -0.37, 0.065), Vector3(width + 0.16, 0.075, 0.24), Color("d6c5a3"))
			_scenery_label(street_identity, "ShopSign_%d" % shop_index, stores[shop_index % stores.size()], center + Vector3(0, 0, 0.052), 0.0053, Color("fff1d2"))
			shop_index += 1
	# Small planted spaces occupy gaps between houses. They are behind the
	# pedestrian sidewalk, not on the ten-metre carriageway or traffic lanes.
	var count := 6 if _low else 8
	var planted := 0
	for i in range(count - 1):
		var x := (float(i) - float(count - 2) * 0.5) * 8.5
		if absf(absf(x) - DISTRICT_CROSS_X) < DISTRICT_ROAD_WIDTH * 0.5 + 0.9 or absf(x + 17.0) < 1.5 or absf(x) < 1.5 or absf(x - 17.0) < 1.5 or absf(x - 8.1) < 1.5:
			continue
		if _low and planted >= 2:
			break
		var z := -hz - 3.65
		var trunk_height := 2.45 + 0.20 * float(i % 3)
		architecture.add_piece(Vector3(x, 0.18, z), Vector3(1.24, 0.33, 1.35), Color("948576"))
		architecture.add_piece(Vector3(x, 0.355, z), Vector3(1.04, 0.04, 1.15), Color("5b4d37"))
		architecture.add_piece(Vector3(x, 0.37 + trunk_height * 0.5, z), Vector3(0.18, trunk_height, 0.18), Color("79604a"))
		foliage.add_piece(Vector3(x, trunk_height + 0.47, z), Vector3(1.25, 1.05, 1.19), Color("597443"))
		if not _low:
			foliage.add_piece(Vector3(x - 0.44, trunk_height + 0.26, z - 0.10), Vector3(0.86, 0.82, 0.82), Color("789358"))
			foliage.add_piece(Vector3(x + 0.48, trunk_height + 0.38, z - 0.12), Vector3(0.92, 0.86, 0.86), Color("46683e"))
		planted += 1
	# A fictional street plate, deliberately off the playable area.
	var plate := Vector3(-hx - 3.7, 2.35, -hz - 2.95)
	architecture.add_piece(Vector3(plate.x, 1.15, plate.z - 0.04), Vector3(0.08, 2.30, 0.08), Color("55605d"))
	architecture.add_piece(plate, Vector3(2.6, 0.42, 0.08), Color("345b75"))
	_scenery_label(street_identity, "StreetName", "RUA DA PELADA", plate + Vector3(0, 0, 0.047), 0.0035, Color("f4efe0"))
	architecture.attach(street_identity, "StreetArchitecture")
	foliage.attach(street_identity, "StreetTrees", Looks.sphere(0.5, 1.0, 7 if _low else 9, 4))


func _build_court_identity(home: TeamData, away: TeamData, fans: bool) -> void:
	court_identity = Node3D.new()
	court_identity.name = "FutFightArenaIdentity"
	add_child(court_identity)
	var architecture := SceneryBatch.new()
	var fan_entries: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 7123
	for side in 2:
		var team := home if side == 0 else away
		var x := -15.6 if side == 0 else 15.6
		var team_tint: Color = team.color1.lerp(Color("47545c"), 0.34)
		for row in 3:
			var height := 0.48 + float(row) * 0.53
			var z := -hz - 5.0 - float(row) * 1.04
			architecture.add_piece(Vector3(x, height * 0.5, z), Vector3(10.4, height, 1.04), Color("49545b"))
			architecture.add_piece(Vector3(x, height + 0.055, z), Vector3(10.18, 0.11, 0.52), team_tint)
			architecture.add_piece(Vector3(x, height - 0.085, z + 0.515), Vector3(10.4, 0.11, 0.035), COURT_EDGE.darkened(0.18))
			if fans:
				for seat in 13:
					if rng.randf() < 0.18:
						continue
					if _low and (seat + row) % 2 != 0:
						continue
					var shirt: Color = team.color1.lerp(Color("8d9293"), rng.randf_range(0.12, 0.57))
					fan_entries.append(SpectatorBatch.entry(Vector3(x - 4.65 + float(seat) * 0.775, height + 0.12, z + 0.11), shirt, side, rng))
		var back_z := -hz - 7.85
		architecture.add_piece(Vector3(x, 1.91, back_z), Vector3(10.7, 0.10, 0.10), Color("252e36"))
		for rail_x: float in [-5.1, 0.0, 5.1]:
			architecture.add_piece(Vector3(x + rail_x, 1.58, back_z), Vector3(0.10, 0.76, 0.10), Color("252e36"))
		# Team banners face the field, never in front of the near-side camera.
		var banner := Vector3(x, 2.55, -hz - 8.15)
		architecture.add_piece(banner, Vector3(8.4, 1.08, 0.12), team_tint)
		architecture.add_piece(banner + Vector3(0, 0.48, 0.065), Vector3(8.4, 0.10, 0.02), COURT_EDGE)
		_scenery_label(court_identity, "TeamBanner_%d" % side, team.short.to_upper() + "  |  " + team.name.to_upper().substr(0, 18), banner + Vector3(0, 0, 0.072), 0.0048, Color("f2ede1"))
	# Extra structural framing around the original far-side mural.
	for x: float in [-8.25, 8.25]:
		architecture.add_piece(Vector3(x, 2.0, -hz - 9.15), Vector3(0.32, 4.0, 0.52), Color("364650"))
	architecture.add_piece(Vector3(0, 3.85, -hz - 9.15), Vector3(16.8, 0.38, 0.48), Color("364650"))
	architecture.add_piece(Vector3(0, 3.66, -hz - 8.90), Vector3(16.5, 0.08, 0.055), COURT_EDGE)
	architecture.attach(court_identity, "ArenaArchitecture")
	if not fan_entries.is_empty():
		_prepare_detailed_crowd()
		var audience := SpectatorBatch.attach(court_identity, "ArenaSpectators", fan_entries, false, _low, crowd_mat)
		if audience != null:
			court_spectators = audience.multimesh.instance_count
