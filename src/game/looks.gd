class_name Looks
extends RefCounted
## Palettes and shared materials for the procedural characters.

const SKIN := [Color("e8c1a0"), Color("d6a681"), Color("b98763"), Color("94654a"), Color("6e4733"), Color("4b3024")]
const HAIR_COLOR := [Color("161412"), Color("3b2a1e"), Color("6b4a2f"), Color("b89a6a"), Color("8a3b22"), Color("8c8c8c")]
const HAIR_NAMES := ["Repartido", "Careca", "Raspado", "Comprido", "Topete", "Repartido baixo"]
const HAIR_SOURCES := ["parted", "", "buzzed", "long", "parted", "parted"]
const BODY_NAMES := ["Esguio", "Atlético", "Robusto"]
const FACE_NAMES := ["Maxilar estreito", "Maxilar natural", "Maxilar largo"]
const BEARD_NAMES := ["Sem barba", "Com barba"]
const HUMAN_COLORS := [Color("38bdf8"), Color("f43f5e"), Color("a3e635"), Color("fbbf24")]
# Ability colours are independent of the team kit.
const POWER_COLORS := [Color("f5c451"), Color("42d9ef"), Color("ff7548")]

# Separate the clothes from the athlete's ability and game attributes.
enum { OUTFIT_LEGACY = -1, OUTFIT_COURT_CLASSIC = 0, OUTFIT_COURT_PANEL = 1, OUTFIT_KEEPER = 2,
	OUTFIT_STREET_TEE = 3, OUTFIT_STREET_TANK = 4, OUTFIT_STREET_LOOSE = 5 }
const OUTFIT_NAMES := ["Uniforme clássico", "Uniforme com painéis", "Goleiro",
	"Camiseta de rua", "Regata esportiva", "Camiseta larga"]


static func hair_source(index: int) -> String:
	return HAIR_SOURCES[clampi(index, 0, HAIR_SOURCES.size() - 1)]


static func outfit_for(field: int, team: int, slot: int, keeper: bool = false) -> int:
	if keeper:
		return OUTFIT_KEEPER
	if field == C.FIELD_STREET:
		# The three active outfield slots have visibly distinct cuts, with
		# no relation to power assignment or match RNG.
		return OUTFIT_STREET_TEE + posmod(slot - 1 + team, 3)
	return OUTFIT_COURT_CLASSIC if team == 0 else OUTFIT_COURT_PANEL


static func is_street_outfit(outfit: int) -> bool:
	return outfit >= OUTFIT_STREET_TEE and outfit <= OUTFIT_STREET_LOOSE


static func footwear(outfit: int, number: int, shirt: Color) -> Color:
	if is_street_outfit(outfit):
		var palette := [Color("d6d3ca"), Color("343942"), Color("ae9c86"), Color("e7e5e4")]
		return palette[posmod(number, palette.size())].lerp(shirt, 0.12)
	return Color("242a32").lerp(shirt, 0.18)


static func power_color(kind: int) -> Color:
	return POWER_COLORS[clampi(kind, 0, POWER_COLORS.size() - 1)]

static var _cache := {}
const MAX_SHARED_MATERIALS := 128
const MAX_SHARED_GEOMETRY := 64


# Dictionaries preserve insertion order. Reinsert on access to keep the
# most recently used resources; evict only the cache reference, never a
# resource still held by a live mesh, material or scene.
static func remember_resource(cache: Dictionary, key: Variant, value: Resource, limit: int) -> void:
	cache.erase(key)
	cache[key] = value
	while cache.size() > maxi(limit, 1):
		cache.erase(cache.keys()[0])


static func mat(c: Color, rough: float = 0.8) -> StandardMaterial3D:
	var key := "%s_%.2f" % [c.to_html(), rough]
	if _cache.has(key):
		var cached := _cache[key] as StandardMaterial3D
		remember_resource(_cache, key, cached, MAX_SHARED_MATERIALS)
		return cached
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	remember_resource(_cache, key, m, MAX_SHARED_MATERIALS)
	return m


static func fabric(c: Color) -> StandardMaterial3D:
	## Matte jersey cloth with a soft sheen at grazing angles.
	var key := "f_%s" % c.to_html()
	if _cache.has(key):
		var cached := _cache[key] as StandardMaterial3D
		remember_resource(_cache, key, cached, MAX_SHARED_MATERIALS)
		return cached
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.82
	m.rim_enabled = true
	m.rim = 0.25
	m.rim_tint = 0.6
	remember_resource(_cache, key, m, MAX_SHARED_MATERIALS)
	return m


static func skin(c: Color) -> StandardMaterial3D:
	var key := "s_%s" % c.to_html()
	if _cache.has(key):
		var cached := _cache[key] as StandardMaterial3D
		remember_resource(_cache, key, cached, MAX_SHARED_MATERIALS)
		return cached
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.6
	m.rim_enabled = true
	m.rim = 0.15
	m.rim_tint = 0.8
	remember_resource(_cache, key, m, MAX_SHARED_MATERIALS)
	return m


static func unshaded(c: Color) -> StandardMaterial3D:
	var key := "u_%s" % c.to_html()
	if _cache.has(key):
		var cached := _cache[key] as StandardMaterial3D
		remember_resource(_cache, key, cached, MAX_SHARED_MATERIALS)
		return cached
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = false
	remember_resource(_cache, key, m, MAX_SHARED_MATERIALS)
	return m


# Only immutable presentation geometry is shared. Transforms, visibility and
# mutable per-athlete materials always belong to their respective instances.
static var _toruses := {}
static var _spheres := {}
static var _planes := {}
static var _cones := {}
static var _boxes := {}


static func torus(inner: float, outer: float, rings: int, segments: int) -> TorusMesh:
	var key := Vector4(inner, outer, rings, segments)
	if not _toruses.has(key):
		var mesh := TorusMesh.new()
		mesh.inner_radius = inner
		mesh.outer_radius = outer
		mesh.rings = rings
		mesh.ring_segments = segments
		remember_resource(_toruses, key, mesh, MAX_SHARED_GEOMETRY)
	var cached := _toruses[key] as TorusMesh
	remember_resource(_toruses, key, cached, MAX_SHARED_GEOMETRY)
	return cached


static func sphere(radius: float, height: float, radial: int, rings: int) -> SphereMesh:
	var key := Vector4(radius, height, radial, rings)
	if not _spheres.has(key):
		var mesh := SphereMesh.new()
		mesh.radius = radius
		mesh.height = height
		mesh.radial_segments = radial
		mesh.rings = rings
		remember_resource(_spheres, key, mesh, MAX_SHARED_GEOMETRY)
	var cached := _spheres[key] as SphereMesh
	remember_resource(_spheres, key, cached, MAX_SHARED_GEOMETRY)
	return cached


static func plane(size: Vector2) -> PlaneMesh:
	if not _planes.has(size):
		var mesh := PlaneMesh.new()
		mesh.size = size
		remember_resource(_planes, size, mesh, MAX_SHARED_GEOMETRY)
	var cached := _planes[size] as PlaneMesh
	remember_resource(_planes, size, cached, MAX_SHARED_GEOMETRY)
	return cached


static func cone(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var key := Vector4(top, bottom, height, segments)
	if not _cones.has(key):
		var mesh := CylinderMesh.new()
		mesh.top_radius = top
		mesh.bottom_radius = bottom
		mesh.height = height
		mesh.radial_segments = segments
		remember_resource(_cones, key, mesh, MAX_SHARED_GEOMETRY)
	var cached := _cones[key] as CylinderMesh
	remember_resource(_cones, key, cached, MAX_SHARED_GEOMETRY)
	return cached


static func box(size: Vector3) -> BoxMesh:
	if not _boxes.has(size):
		var mesh := BoxMesh.new()
		mesh.size = size
		remember_resource(_boxes, size, mesh, MAX_SHARED_GEOMETRY)
	var cached := _boxes[size] as BoxMesh
	remember_resource(_boxes, size, cached, MAX_SHARED_GEOMETRY)
	return cached
