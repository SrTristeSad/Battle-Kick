extends RefCounted
var runner


func test_street_uniforms_keep_original_rig_and_individual_materials() -> void:
	var pd := PlayerData.new()
	pd.hair = 1
	var shirt := Color("3257a0")
	var shorts := Color("d1d5db")
	var views: Array[PlayerView] = []
	for kind in C.POWER_NAMES.size():
		var v := PlayerView.new()
		v.build(shirt, shorts, pd, Color(0, 0, 0, 0), kind)
		views.append(v)
		runner.check(v.skel != null and v.skel.get_bone_count() > 0, "original skeleton preserved")
		runner.check(v.anim.has_animation("Sprint") and v.anim.has_animation("Kick_Shot"), "football animation retained")
		runner.check(not v.kit_materials.is_empty(), "street kit material exists")
		if not v.kit_materials.is_empty():
			var mat := v.kit_materials[0]
			runner.check(mat.get_shader_parameter("street_style") == kind, "distinct street outfit")
			runner.check(mat.get_shader_parameter("shirt") == shirt, "team shirt preserved")
			runner.check(mat.get_shader_parameter("ability_accent") == Looks.power_color(kind), "ability accent matches power")
	if views.size() == 3 and not views[0].kit_materials.is_empty() and not views[1].kit_materials.is_empty():
		views[0].set_power_visual(true)
		runner.check(views[0].ability_glowing and views[0].kit_materials[0].get_shader_parameter("ability_active") == 1.0, "active power illuminates trim")
		runner.check(views[1].kit_materials[0].get_shader_parameter("ability_active") == 0.0, "glow does not leak to other players")
		views[0].set_power_visual(false)
		runner.check(views[0].kit_materials[0].get_shader_parameter("ability_active") == 0.0, "glow clears on interruption")
	for v in views:
		v.free()


func test_court_uniforms_and_keeper_unchanged() -> void:
	var pd := PlayerData.new()
	pd.hair = 1
	for gk in [Color(0, 0, 0, 0), Color("87c752")]:
		var v := PlayerView.new()
		v.build(Color.RED, Color.WHITE, pd, gk)
		runner.check(v.street_style == -1 and not v.kit_materials.is_empty(), "normal sports outfit")
		v.set_power_visual(true)
		runner.check(not v.ability_glowing, "court kit not changed by street visual")
		if not v.kit_materials.is_empty():
			runner.check(v.kit_materials[0].get_shader_parameter("gloves") == (1.0 if gk.a > 0.0 else 0.0), "keeper gloves unchanged")
		v.free()
