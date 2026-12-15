extends RefCounted
var runner


func test_immutable_geometry_is_reused() -> void:
	var a := Looks.torus(0.66, 0.78, 32, 6)
	runner.check(a == Looks.torus(0.66, 0.78, 32, 6), "identical player rings share geometry")
	runner.check(a != Looks.torus(0.47, 0.61, 24, 5), "different ring shapes remain separate")
	runner.check(a.rings == 32 and a.ring_segments == 6, "original mesh detail")
	var fx := AbilityFx.new()
	fx.build(C.POWER_FIRE, true)
	var ball := BallView.new()
	ball.build(C.FIELD_STREET)
	var second := AbilityFx.new()
	second.build(C.POWER_FIRE, true)
	# Embers and the rounded trail now use distinct, cached meshes.
	runner.check(fx.accents[0].mesh == second.accents[0].mesh and fx.accents[0].mesh == Looks.cone(0.0, 0.45, 1.0, 5), "ember geometry shared")
	runner.check(ball.trail[0].mesh == Looks.sphere(0.5, 1.0, 8, 4) and ball.trail[0].mesh == ball.trail[1].mesh, "trail geometry shared")
	runner.check(fx.accents[0].mesh != ball.trail[0].mesh, "distinct art keeps distinct meshes")
	fx.accents[0].position = Vector3(2, 0, 0)
	runner.check(second.accents[0].position == Vector3.ZERO and ball.trail[0].position == Vector3.ZERO, "instances retain independent transforms")
	fx.free()
	second.free()
	ball.free()


func test_ball_shares_shadow_but_not_mutable_emission() -> void:
	var a := BallView.new()
	var b := BallView.new()
	a.build(C.FIELD_STREET)
	b.build(C.FIELD_COURT)
	runner.check(a.blob.mesh == b.blob.mesh and a.blob.material_override == b.blob.material_override, "shadow reused across matches")
	runner.check(a.locator.mesh == b.locator.mesh, "locator reused")
	runner.check(a.ball_material != b.ball_material, "independent power materials")
	a.set_fire(true)
	runner.check(a.ball_material.emission_enabled and not b.ball_material.emission_enabled, "fire cannot leak")
	a.free()
	b.free()


func test_hair_tint_cache_preserves_source() -> void:
	var original := StandardMaterial3D.new()
	original.albedo_color = Color.WHITE
	var red := CharacterLib.hair_material(original, Color.RED)
	runner.check(red == CharacterLib.hair_material(original, Color.RED), "same source and color reused")
	runner.check(red != CharacterLib.hair_material(original, Color.BLUE), "different colors remain separate")
	runner.check(red != original and original.albedo_color == Color.WHITE, "imported material unchanged")
	runner.check(is_equal_approx(red.roughness, 0.76), "original tint treatment")
	CharacterLib._hair_materials.clear()


func test_audio_data_reused_between_matches() -> void:
	var first := Sfx.shared_streams()
	var second := Sfx.shared_streams()
	runner.check(first.has("car_horn") and first["car_horn"] == second["car_horn"], "synthesized horn cached")
	var horn := first["car_horn"] as AudioStreamWAV
	runner.check(horn != null and horn.get_length() > 0.3, "horn still playable")
	var crowd := Sfx.shared_crowd()
	if crowd != null:
		runner.check(crowd == Sfx.shared_crowd() and crowd.loop_mode == AudioStreamWAV.LOOP_FORWARD, "crowd loop data shared")


func test_loading_layer_contains_progress_and_blocks_gameplay() -> void:
	var card := Game._loading_card()
	runner.check(card.layer == 100, "loading layer above HUD")
	runner.check(card.get_node_or_null("Background/Status") is Label, "loading message exists")
	runner.check(card.get_node_or_null("Background/Progress") is ProgressBar, "progress control exists")
	card.free()
	var view := MatchView.new()
	runner.check(not view.loading_complete, "new view cannot simulate before setup")
	view._physics_process(C.TICK)
	view._process(C.TICK)
	runner.check(view._frame_no == 0, "incomplete view remains idle")
	view.free()
