extends RefCounted
var runner


func _body(view: PlayerView) -> MeshInstance3D:
	for child in view.skel.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("SuperHero"):
			return child
	return null


func test_appearance_round_trip_and_legacy_saves() -> void:
	var data := PlayerData.new()
	data.name = "Alex Costa"
	data.number = 10
	data.body_shape = 2
	data.face_shape = 0
	data.hair = 5
	var restored := PlayerData.from_dict(data.to_dict())
	runner.check(restored.body_shape == 2 and restored.face_shape == 0 and restored.hair == 5, "custom appearance persists")
	var legacy := data.to_dict()
	legacy.erase("body_shape")
	legacy.erase("face_shape")
	var first := PlayerData.from_dict(legacy)
	var second := PlayerData.from_dict(legacy)
	runner.check(first.body_shape == second.body_shape and first.face_shape == second.face_shape, "stable migration for old saves")
	legacy["body_shape"] = 100
	legacy["face_shape"] = -100
	var clamped := PlayerData.from_dict(legacy)
	runner.check(clamped.body_shape == 2 and clamped.face_shape == 0, "invalid appearance bounded")
	runner.check(restored.stats == data.stats, "visual edit does not alter stats")


func test_generated_shapes_are_deterministic_and_independent_of_rng() -> void:
	var a := TeamFactory.quick_pair(451)
	var b := TeamFactory.quick_pair(451)
	var bodies := {}
	var faces := {}
	for i in 2:
		var team := a[i] as TeamData
		var other := b[i] as TeamData
		for j in team.players.size():
			var p := team.players[j] as PlayerData
			var q := other.players[j] as PlayerData
			bodies[p.body_shape] = true
			faces[p.face_shape] = true
			runner.check(p.to_dict() == q.to_dict(), "same seed gives same roster and appearance")
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var saved := rng.state
	(a[0].players[0] as PlayerData).assign_visual_shapes()
	runner.check(rng.state == saved, "shape selection uses no match randomness")
	runner.check(bodies.size() >= 2 and faces.size() >= 2, "generated players have diverse silhouettes")


func test_morphs_preserve_contact_and_eye_alignment() -> void:
	var torso := Vector3(0.16, 1.16, 0.10)
	var narrow := CharacterLib.physique_vertex(torso, 0, 1)
	var wide := CharacterLib.physique_vertex(torso, 2, 1)
	runner.check(wide.x > torso.x and narrow.x < torso.x and wide.z > narrow.z, "distinct torso width and depth")
	var jaw := Vector3(0.055, 1.61, 0.065)
	runner.check(CharacterLib.jaw_vertex(jaw, 2).x > CharacterLib.jaw_vertex(jaw, 0).x, "distinct lower jaw")
	for point: Vector3 in [Vector3(0.1, 0, 0.1), Vector3(0.92, 1.4, 0), Vector3(0.048, 1.70, 0.08), Vector3(0, 1.81, 0)]:
		runner.check(CharacterLib.physique_vertex(point, 2, 2) == point, "feet hands eyes and skull unaffected")
	var hairline := Vector3(0.06, 1.72, 0.05)
	var crown := Vector3(0.02, 1.83, 0.02)
	runner.check(CharacterLib.hair_vertex(hairline, 4) == hairline and CharacterLib.hair_vertex(hairline, 5) == hairline, "hairline fixed")
	runner.check(CharacterLib.hair_vertex(crown, 4).y > crown.y and CharacterLib.hair_vertex(crown, 5).y < crown.y, "derived hair volume variants")


func test_skinned_physiques_share_resources_and_preserve_weights() -> void:
	var pd := PlayerData.new()
	pd.hair = 4
	pd.beard = 1
	pd.body_shape = 0
	pd.face_shape = 0
	var first := PlayerView.new()
	var second := PlayerView.new()
	var third := PlayerView.new()
	first.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_SPEED, Looks.OUTFIT_STREET_TEE)
	second.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_FIRE, Looks.OUTFIT_STREET_TEE)
	pd.body_shape = 2
	pd.face_shape = 2
	pd.hair = 5
	third.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_FIRE, Looks.OUTFIT_STREET_TEE)
	var a := _body(first)
	var b := _body(second)
	var c := _body(third)
	runner.check(a != null and b != null and c != null, "all bodies exist")
	if a != null and b != null and c != null:
		runner.check(a.mesh == b.mesh and a.mesh != c.mesh, "same physique reuses mesh, different physiques have distinct geometry")
		var ar := a.mesh.surface_get_arrays(0)
		var cr := c.mesh.surface_get_arrays(0)
		runner.check(ar[Mesh.ARRAY_BONES] == cr[Mesh.ARRAY_BONES] and ar[Mesh.ARRAY_WEIGHTS] == cr[Mesh.ARRAY_WEIGHTS], "original bone indices and weights unchanged")
		runner.check(ar[Mesh.ARRAY_VERTEX] != cr[Mesh.ARRAY_VERTEX] and ar[Mesh.ARRAY_TEX_UV] == cr[Mesh.ARRAY_TEX_UV], "geometry varies without changing texture UVs")
		runner.check(a.skin != null and c.skin != null and first.skel.get_bone_count() == third.skel.get_bone_count(), "original skeleton and skin retained")
		runner.check(first.anim.has_animation("Kick_Shot") and third.anim.has_animation("Sprint"), "animations retained")
	runner.check(first.hair_cut == 4 and third.hair_cut == 5, "new haircuts applied")
	runner.check(CharacterLib._tailored_meshes.size() <= CharacterLib.MAX_BODY_MESHES, "bounded mesh cache")
	for v in [first, second, third]:
		v.free()


func test_compact_body_shader_removes_texture_work_without_losing_kit() -> void:
	var full := CharacterLib.body_material(Color.RED, Color.WHITE, Color.RED, Color.BISQUE, false, C.POWER_FIRE)
	var low := CharacterLib.body_material(Color.RED, Color.WHITE, Color.RED, Color.BISQUE, false, C.POWER_FIRE, Color.ORANGE, true)
	var other := CharacterLib.body_material(Color.BLUE, Color.WHITE, Color.BLUE, Color.BISQUE, false, C.POWER_FIRE, Color.ORANGE, true)
	runner.check(full.shader != low.shader and low.shader == other.shader, "one cached shader per graphics profile")
	var source := low.shader.code
	runner.check(not source.contains("normal_tex") and not source.contains("rough_tex") and not source.contains("NORMAL_MAP") and not source.contains("low_detail") and not source.contains("anisotropic"), "compact shader has no extra texture path")
	runner.check(full.shader.code.contains("normal_tex") and full.shader.code.contains("rough_tex"), "full shader retains original textures")
	runner.check(source.contains("bind_signed") and source.contains("collar") and source.contains("EMISSION"), "kit patterns and ability highlights preserved")
	low.set_shader_parameter("ability_active", 1.0)
	runner.check(is_equal_approx(float(other.get_shader_parameter("ability_active")), 0.0), "individual player uniforms remain isolated")


func test_compact_character_meshes_do_not_cast_shadows() -> void:
	var root := Node3D.new()
	var nested := Node3D.new()
	var body := MeshInstance3D.new()
	var hair := MeshInstance3D.new()
	root.add_child(body)
	root.add_child(nested)
	nested.add_child(hair)
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	hair.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	PlayerView.disable_character_shadow_casters(root)
	runner.check(body.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and hair.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "body and accessories skip shadow pass")
	root.free()
