extends RefCounted
var runner


func test_ball_has_32_real_panels_and_shared_meshes() -> void:
	var panels := FootballArt.panels()
	var pentagons := 0
	var hexagons := 0
	for panel in panels:
		var corners: Array[Vector3] = panel["vertices"]
		if panel["pentagon"]:
			pentagons += 1
			runner.check(corners.size() == 5, "real pentagon")
		else:
			hexagons += 1
			runner.check(corners.size() == 6, "real hexagon")
		for vertex in corners:
			runner.check(is_equal_approx(vertex.length(), 1.0), "unit sphere panel")
	runner.check(pentagons == 12 and hexagons == 20 and panels.size() == FootballArt.PANEL_COUNT, "traditional 32-panel football")
	var court := FootballArt.mesh_for(C.FIELD_COURT)
	var road := FootballArt.mesh_for(C.FIELD_STREET)
	runner.check(court != road and court == FootballArt.mesh_for(C.FIELD_COURT), "mode colours cached separately")
	for mesh: ArrayMesh in [court, road]:
		runner.check(mesh.get_surface_count() == 1, "one draw surface")
		var arrays: Array = mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var colours: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
		runner.check(vertices.size() == colours.size() and vertices.size() > 0, "mesh colour attributes")
		for v in vertices:
			runner.check(absf(v.length() - C.BALL_R) < 0.0001, "unchanged ball radius")
		runner.check(arrays[Mesh.ARRAY_INDEX].size() / 3 <= 2000, "lightweight panel tessellation")


func test_cloth_tailoring_preserves_rig_and_foot_contact() -> void:
	var at := Vector3(0.12, 1.18, 0.10)
	var fitted := CharacterLib.tailored_vertex(at, Vector3.BACK, -1, false)
	var loose := CharacterLib.tailored_vertex(at, Vector3.BACK, 0, false)
	runner.check(loose.z > fitted.z and fitted.z > at.z, "real fabric volume")
	var face := Vector3(0.02, 1.75, 0.08)
	runner.check(CharacterLib.tailored_vertex(face, Vector3.BACK, 0, false) == face, "face unchanged")
	var ground := Vector3(0.12, 0.0, 0.03)
	runner.check(CharacterLib.tailored_vertex(ground, Vector3.DOWN, 0, false).y == ground.y, "foot contact unchanged")
	var pd := PlayerData.new()
	pd.hair = 1
	var player := PlayerView.new()
	player.build(Color("397b98"), Color("e9dec3"), pd, Color.TRANSPARENT, 0)
	var meshes: Array = []
	player._collect(player.skel, meshes)
	var body: ArrayMesh
	for node in meshes:
		if String(node.name).begins_with("SuperHero"):
			body = node.mesh
			break
	runner.check(body != null and player.skel.get_bone_count() > 0 and player.anim.has_animation("Kick_Shot"), "football rig and animations preserved")
	if body != null:
		var arrays: Array = body.surface_get_arrays(0)
		runner.check(not arrays[Mesh.ARRAY_BONES].is_empty() and not arrays[Mesh.ARRAY_WEIGHTS].is_empty(), "skinning retained")
	player.free()


func test_court_mural_is_original_imported_texture() -> void:
	var pair := TeamFactory.quick_pair(33)
	var arena := ArenaView.new()
	arena.build(pair[0], pair[1], true, C.FIELD_COURT)
	var mural := arena.get_node_or_null("FutFightMuralArt") as MeshInstance3D
	runner.check(mural != null, "original mural surface")
	if mural != null:
		var material := mural.material_override as StandardMaterial3D
		runner.check(material != null and material.albedo_texture != null, "art imported")
		runner.check(mural.position.z < -C.HZ, "art outside play area")
	arena.free()
