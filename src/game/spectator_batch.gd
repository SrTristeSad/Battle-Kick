class_name SpectatorBatch
extends RefCounted
## Original low-poly spectator geometry, one surface and one draw batch.
## No skeletons, physics bodies, per-fan nodes or gameplay RNG.

const SHIRT := 0.0
const SKIN := 1.0
const PANTS := 2.0
const SHOES := 3.0
const HAIR := 4.0
const LEFT_ARM := 5.0
const RIGHT_ARM := 6.0
const LEFT_HAND := 7.0
const RIGHT_HAND := 8.0
const CASUAL := [Color("a49d83"), Color("597d91"), Color("ad6448"), Color("6b8061"), Color("a7a1a7"), Color("514959")]
const GROUP_X := [-11.6, -7.1, -1.85, 2.05, 5.35, 10.45]
const STREET_BUDGET := 18
const STREET_LOW_BUDGET := 6
static var _mesh_cache := {}


static func entry(pos: Vector3, shirt: Color, team: int, rng: RandomNumberGenerator) -> Dictionary:
	return {"position": pos, "shirt": shirt, "team": clampi(team, 0, 2),
		"phase": rng.randf(), "pace": rng.randf(), "skin": rng.randf(),
		"scale": rng.randf_range(0.92, 1.04)}


static func street_entries(home: TeamData, away: TeamData, half_width: float, low: bool, surface: int) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 92613
	# At the outer edge of the far sidewalk, beyond the traffic retreat
	# radius and in front of the houses. Avoid lamps, bins and fence gaps.
	var ground := 0.03 if surface == C.SURFACE_DIRT else 0.075
	for group in GROUP_X.size():
		if low and group % 2 != 0:
			continue
		var count := 2 if low else 3
		for i in count:
			var x := float(GROUP_X[group]) + (float(i) - float(count - 1) * 0.5) * 0.70
			var section := (group / 2) % 2 if low else group % 2
			var team: int = section if i == 0 else 2
			var shirt: Color = CASUAL[(group + i * 2) % CASUAL.size()]
			if team != 2:
				shirt = (home.color1 if team == 0 else away.color1).lerp(shirt, 0.36)
			result.append(entry(Vector3(x, ground, -half_width - 2.40), shirt, team, rng))
	return result


static func _piece(st: SurfaceTool, mesh: PrimitiveMesh, at: Vector3, part: float, pivot: float = 0.0) -> void:
	# UV encodes a stable material/animation region instead of relying on
	# the vertex colour, which MultiMesh multiplies by the shirt tint.
	var arrays := mesh.get_mesh_arrays()
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var indices := PackedInt32Array()
	if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array:
		indices = arrays[Mesh.ARRAY_INDEX]
	var count := indices.size() if not indices.is_empty() else vertices.size()
	for j in count:
		var i := int(indices[j]) if not indices.is_empty() else j
		st.set_color(Color.WHITE)
		st.set_normal(normals[i])
		st.set_uv(Vector2(part, pivot))
		st.add_vertex(vertices[i] + at)


static func _box(st: SurfaceTool, at: Vector3, size: Vector3, part: float, pivot: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_piece(st, mesh, at, part, pivot)


static func geometry(standing: bool, low: bool) -> ArrayMesh:
	var key := "%s:%s" % [str(standing), str(low)]
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Seat height is the origin for a seated fan; standing feet start at y=0.
	var hips := 0.79 if standing else 0.035
	var shoulder := hips + 0.47
	var head_y := hips + 0.76
	var body := CapsuleMesh.new()
	body.radius = 0.19
	body.height = 0.55
	body.radial_segments = 5 if low else 8
	body.rings = 1 if low else 2
	_piece(st, body, Vector3(0, hips + 0.27, 0), SHIRT)
	_box(st, Vector3(0, hips + 0.56, 0), Vector3(0.13, 0.15, 0.13), SKIN)
	var head := SphereMesh.new()
	head.radius = 0.135
	head.height = 0.285
	head.radial_segments = 6 if low else 9
	head.rings = 2 if low else 3
	_piece(st, head, Vector3(0, head_y, 0), SKIN)
	var hair := SphereMesh.new()
	hair.radius = 0.137
	hair.height = 0.15
	hair.radial_segments = 6 if low else 9
	hair.rings = 2
	_piece(st, hair, Vector3(0, head_y + 0.08, 0.012), HAIR)
	for side: float in [-1.0, 1.0]:
		var arm := LEFT_ARM if side < 0.0 else RIGHT_ARM
		var hand := LEFT_HAND if side < 0.0 else RIGHT_HAND
		_box(st, Vector3(side * 0.245, shoulder - 0.145, 0), Vector3(0.125, 0.36, 0.13), arm, shoulder)
		_box(st, Vector3(side * 0.25, shoulder - 0.37, 0), Vector3(0.11, 0.11, 0.12), hand, shoulder)
		if standing:
			_box(st, Vector3(side * 0.103, 0.43, 0), Vector3(0.17, 0.70, 0.23), PANTS)
			_box(st, Vector3(side * 0.103, 0.075, -0.057), Vector3(0.18, 0.14, 0.27), SHOES)
		else:
			_box(st, Vector3(side * 0.104, -0.005, -0.20), Vector3(0.17, 0.17, 0.45), PANTS)
			_box(st, Vector3(side * 0.104, -0.235, -0.39), Vector3(0.16, 0.38, 0.17), PANTS)
			_box(st, Vector3(side * 0.104, -0.43, -0.43), Vector3(0.18, 0.13, 0.25), SHOES)
		if not low:
			_box(st, Vector3(side * 0.047, head_y + 0.008, -0.127), Vector3(0.023, 0.019, 0.014), HAIR)
	var result := st.commit()
	_mesh_cache[key] = result
	return result


static func material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
uniform float crowd_time = 0.0;
uniform float excite = 0.0;
uniform vec3 team_excite = vec3(0.0);
uniform float traffic = 0.0;
varying vec3 shirt;
varying float part;
varying float skin_seed;
void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.2831853;
	float pace = mix(0.75, 1.35, INSTANCE_CUSTOM.y);
	float group_id = INSTANCE_CUSTOM.w;
	float energy = group_id < 0.25 ? team_excite.x : (group_id < 0.75 ? team_excite.y : team_excite.z);
	energy = clamp(min(energy, excite), 0.0, 1.0) * (1.0 - traffic * 0.85);
	part = floor(UV.x + 0.5);
	shirt = COLOR.rgb;
	skin_seed = INSTANCE_CUSTOM.z;
	if (part >= 5.0) {
		float side = (part == 5.0 || part == 7.0) ? -1.0 : 1.0;
		vec2 anchor = vec2(side * 0.215, UV.y);
		float lift = (0.12 + 1.80 * energy) * (0.78 + 0.22 * sin(crowd_time * 6.2 * pace + phase + side));
		float angle = side * lift;
		float co = cos(angle);
		float si = sin(angle);
		vec2 offset = VERTEX.xy - anchor;
		VERTEX.xy = anchor + vec2(co * offset.x - si * offset.y, si * offset.x + co * offset.y);
		NORMAL.xy = vec2(co * NORMAL.x - si * NORMAL.y, si * NORMAL.x + co * NORMAL.y);
	}
	float idle = sin(crowd_time * 1.7 * pace + phase) * 0.018;
	float bounce = max(0.0, sin(crowd_time * 7.0 * pace + phase)) * 0.18 * energy;
	VERTEX.x += idle * max(0.0, VERTEX.y);
	VERTEX.y += bounce;
}
void fragment() {
	vec3 skin = mix(vec3(0.30, 0.17, 0.11), vec3(0.88, 0.67, 0.49), skin_seed);
	vec3 tint = shirt;
	if (part == 1.0 || part >= 7.0) {
		tint = skin;
	} else if (part == 2.0) {
		tint = mix(vec3(0.12, 0.16, 0.21), shirt, 0.18);
	} else if (part == 3.0) {
		tint = mix(vec3(0.10, 0.11, 0.13), vec3(0.72, 0.70, 0.65), step(0.65, skin_seed));
	} else if (part == 4.0) {
		tint = mix(vec3(0.045, 0.033, 0.025), vec3(0.23, 0.13, 0.065), skin_seed);
	}
	ALBEDO = tint;
	ROUGHNESS = 0.92;
}
"""
	var result := ShaderMaterial.new()
	result.shader = shader
	return result


static func attach(parent: Node3D, id: String, entries: Array[Dictionary], standing: bool, low: bool, paint: ShaderMaterial) -> MultiMeshInstance3D:
	if entries.is_empty():
		return null
	var mesh := geometry(standing, low)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = entries.size()
	# Bounds include animation, but no animated depth displacement.
	var local := mesh.get_aabb()
	local.position -= Vector3(0.45, 0.02, 0)
	local.size += Vector3(0.90, 0.65, 0)
	var bounds := AABB()
	for i in entries.size():
		var row := entries[i]
		var transform := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * float(row["scale"])), row["position"])
		mm.set_instance_transform(i, transform)
		mm.set_instance_color(i, row["shirt"])
		mm.set_instance_custom_data(i, Color(float(row["phase"]), float(row["pace"]), float(row["skin"]), float(row["team"]) * 0.5))
		var at := transform * local
		bounds = at if i == 0 else bounds.merge(at)
	mm.custom_aabb = bounds
	var view := MultiMeshInstance3D.new()
	view.name = id
	view.multimesh = mm
	view.material_override = paint
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	view.set_meta("scenery_bounds", bounds)
	view.set_meta("spectators", entries.duplicate(true))
	view.set_meta("standing", standing)
	parent.add_child(view)
	return view
