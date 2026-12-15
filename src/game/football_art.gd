class_name FootballArt
extends RefCounted
## Original 32-panel, smoothly rounded football. Built once per visual style,
## using a single vertex-coloured mesh and one material. No external textures.
const PANEL_COUNT := 32
const EDGE_STEPS := 2
const PENTAGONS := 12
const HEXAGONS := 20
static var _meshes := {}


static func _icosahedron() -> Array[Vector3]:
	var phi := (1.0 + sqrt(5.0)) * 0.5
	var points: Array[Vector3] = []
	for a: float in [-1.0, 1.0]:
		for b: float in [-1.0, 1.0]:
			points.append(Vector3(0, a, b * phi))
			points.append(Vector3(a, b * phi, 0))
			points.append(Vector3(b * phi, 0, a))
	return points


static func _neighbors(a: Vector3, b: Vector3) -> bool:
	return absf(a.distance_squared_to(b) - 4.0) < 0.001


static func _cut(a: Vector3, b: Vector3) -> Vector3:
	return ((a * 2.0 + b) / 3.0).normalized()


static func panels() -> Array[Dictionary]:
	var ico := _icosahedron()
	var result: Array[Dictionary] = []
	# Truncating each vertex produces twelve pentagons.
	for a in ico:
		var center := a.normalized()
		var axis := center.cross(Vector3.UP).normalized()
		if axis.length_squared() < 0.01:
			axis = center.cross(Vector3.RIGHT).normalized()
		var other := center.cross(axis).normalized()
		var corners: Array[Vector3] = []
		for b in ico:
			if _neighbors(a, b):
				corners.append(_cut(a, b))
		corners.sort_custom(func(p: Vector3, q: Vector3): return atan2(p.dot(other), p.dot(axis)) < atan2(q.dot(other), q.dot(axis)))
		result.append({"center": center, "vertices": corners, "pentagon": true})
	# The twenty triangular faces of the original icosahedron become hexagons.
	for i in ico.size():
		for j in range(i + 1, ico.size()):
			if not _neighbors(ico[i], ico[j]):
				continue
			for k in range(j + 1, ico.size()):
				var a := ico[i]
				var b := ico[j]
				var c := ico[k]
				if not _neighbors(a, c) or not _neighbors(b, c):
					continue
				var corners: Array[Vector3] = [_cut(a, b), _cut(b, a), _cut(b, c), _cut(c, b), _cut(c, a), _cut(a, c)]
				result.append({"center": (a + b + c).normalized(), "vertices": corners, "pentagon": false})
	return result


static func _paint(field: int, pentagon: bool, index: int) -> Color:
	if field == C.FIELD_STREET:
		if pentagon:
			return Color("263c50") if index % 3 != 0 else Color("365b70")
		return Color("e8dec4") if index % 4 == 0 else Color("f6f2e6")
	if pentagon:
		return Color("234b71") if index % 3 != 0 else Color("de9638")
	return Color("dce9ed") if index % 4 == 0 else Color("fbfaf3")


static func _vertex(st: SurfaceTool, p: Vector3, tint: Color) -> void:
	var normal := p.normalized()
	st.set_normal(normal)
	st.set_color(tint)
	st.add_vertex(normal * C.BALL_R)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	# Godot's front face is clockwise; both face types use the same outward
	# winding even when their input polygon was assembled in reverse order.
	_vertex(st, a, ca)
	if (b - a).cross(c - a).dot(a + b + c) > 0.0:
		_vertex(st, c, cc)
		_vertex(st, b, cb)
	else:
		_vertex(st, b, cb)
		_vertex(st, c, cc)


static func mesh_for(field: int) -> ArrayMesh:
	var key := C.normalize_field(field)
	if _meshes.has(key):
		return _meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var all := panels()
	for i in all.size():
		var panel: Dictionary = all[i]
		var center: Vector3 = panel["center"]
		var corners: Array[Vector3] = panel["vertices"]
		var base := _paint(key, panel["pentagon"], i)
		var middle := base.lightened(0.035)
		var border := base.darkened(0.09)
		var seam := Color("26323b") if key == C.FIELD_COURT else Color("4b4b45")
		var perimeter: Array[Vector3] = []
		for j in corners.size():
			for step in EDGE_STEPS:
				perimeter.append(corners[j].lerp(corners[(j + 1) % corners.size()], float(step) / EDGE_STEPS).normalized())
		for j in perimeter.size():
			var a := perimeter[j]
			var b := perimeter[(j + 1) % perimeter.size()]
			var a_mid := center.lerp(a, 0.58).normalized()
			var b_mid := center.lerp(b, 0.58).normalized()
			var a_in := center.lerp(a, 0.967).normalized()
			var b_in := center.lerp(b, 0.967).normalized()
			_triangle(st, center, a_mid, b_mid, middle, base, base)
			_triangle(st, a_mid, a_in, b_in, base, border, border)
			_triangle(st, a_mid, b_in, b_mid, base, border, base)
			_triangle(st, a_in, a, b, border, seam, seam)
			_triangle(st, a_in, b, b_in, border, seam, border)
	st.index()
	var result := st.commit()
	_meshes[key] = result
	return result
