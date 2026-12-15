extends RefCounted
var runner


func _body(view: PlayerView) -> MeshInstance3D:
	for child in view.skel.get_children():
		if child is MeshInstance3D and str(child.name).begins_with("SuperHero"):
			return child
	return null


func test_wardrobe_profiles_cover_both_game_modes() -> void:
	for team in 2:
		var styles := []
		for slot in range(1, 4):
			var outfit := Looks.outfit_for(C.FIELD_STREET, team, slot)
			runner.check(Looks.is_street_outfit(outfit), "casual street clothes")
			runner.check(not styles.has(outfit), "three different cuts per street team")
			styles.append(outfit)
		runner.check(Looks.outfit_for(C.FIELD_COURT, team, 0, true) == Looks.OUTFIT_KEEPER, "dedicated keeper uniform")
		runner.check(not Looks.is_street_outfit(Looks.outfit_for(C.FIELD_COURT, team, 1)), "court uniforms")
	runner.check(Looks.outfit_for(C.FIELD_COURT, 0, 1) != Looks.outfit_for(C.FIELD_COURT, 1, 1), "court kits have different panel designs")


func test_outfit_fit_keeps_rig_and_ground_contact() -> void:
	var v := Vector3(0.15, 1.18, 0.10)
	var normal := Vector3.BACK
	var tank := CharacterLib.tailored_vertex(v, normal, 0, false, Looks.OUTFIT_STREET_TANK)
	var loose := CharacterLib.tailored_vertex(v, normal, 0, false, Looks.OUTFIT_STREET_LOOSE)
	runner.check(loose.z > tank.z + 0.01, "different shirt silhouettes")
	var sole := Vector3(0.1, 0.0, 0.1)
	var fitted := CharacterLib.tailored_vertex(sole, Vector3.DOWN, 0, false, Looks.OUTFIT_STREET_LOOSE)
	runner.check(is_equal_approx(sole.y, fitted.y), "no change to foot contact height")
	var face := Vector3(0.06, 1.73, 0.07)
	runner.check(CharacterLib.tailored_vertex(face, normal, 0, false, Looks.OUTFIT_STREET_LOOSE) == face, "face mesh untouched")
	var pd := PlayerData.new()
	pd.hair = 1
	var view := PlayerView.new()
	view.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_FIRE, Looks.OUTFIT_STREET_LOOSE)
	var body := _body(view)
	runner.check(body != null and body.skin != null and view.skel.get_bone_count() > 0, "skin binding preserved")
	runner.check(view.anim.has_animation("Sprint") and view.anim.has_animation("Kick_Pass"), "existing animations preserved")
	view.free()


func test_same_cut_reuses_mesh_not_power_material() -> void:
	var pd := PlayerData.new()
	pd.hair = 1
	var first := PlayerView.new()
	var second := PlayerView.new()
	var third := PlayerView.new()
	first.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_FIRE, Looks.OUTFIT_STREET_TEE)
	second.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_SPEED, Looks.OUTFIT_STREET_TEE)
	third.build(Color.RED, Color.WHITE, pd, Color.TRANSPARENT, C.POWER_FIRE, Looks.OUTFIT_STREET_LOOSE)
	runner.check(_body(first).mesh == _body(second).mesh, "power does not create additional geometry")
	runner.check(_body(first).mesh != _body(third).mesh, "different cuts have separate geometry")
	var mat := first.kit_materials[0]
	runner.check(mat != second.kit_materials[0], "mutable power uniforms stay individual")
	runner.check(mat.get_shader_parameter("shirt") == Color.RED and mat.get_shader_parameter("outfit") == Looks.OUTFIT_STREET_TEE, "team colour and casual cut retained")
	first.set_power_visual(true)
	runner.check(mat.get_shader_parameter("ability_active") == 1.0 and second.kit_materials[0].get_shader_parameter("ability_active") == 0.0, "no power glow leak")
	for view in [first, second, third]:
		view.free()


func test_keeper_and_sports_materials_keep_team_identity() -> void:
	var pd := PlayerData.new()
	pd.hair = 1
	var view := PlayerView.new()
	var keeper_color := Color("87c752")
	view.build(Color.RED, Color.WHITE, pd, keeper_color, -1, Looks.OUTFIT_KEEPER)
	runner.check(view.kit_materials[0].get_shader_parameter("gloves") == 1.0, "keeper glove mask")
	runner.check(view.kit_materials[0].get_shader_parameter("shirt") == keeper_color and view.outfit == Looks.OUTFIT_KEEPER, "keeper distinct from teammates")
	runner.check(Looks.footwear(Looks.OUTFIT_STREET_TEE, 1, Color.RED) != Looks.footwear(Looks.OUTFIT_STREET_TEE, 2, Color.RED), "stable sneaker variation")
	view.free()
