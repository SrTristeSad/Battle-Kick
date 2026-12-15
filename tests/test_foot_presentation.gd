extends RefCounted
var runner


func test_running_phase_matching_uses_actual_leg_tracks() -> void:
	var lib := CharacterLib.library()
	var jog := lib.get_animation("Jog_Fwd")
	var sprint := lib.get_animation("Sprint")
	var a := FootPresentation.leg_samples(jog)
	var b := FootPresentation.leg_samples(sprint)
	runner.check(a.size() == FootPresentation.PHASE_SAMPLES and b.size() == FootPresentation.PHASE_SAMPLES, "both real motion clips supply leg rotations")
	if a.is_empty() or b.is_empty():
		return
	for phase: float in [0.0, 0.125, 0.25, 0.5, 0.75, 0.875]:
		var matched := FootPresentation.match_phase(jog, sprint, phase)
		var source := a[roundi(phase * a.size()) % a.size()]
		var chosen := b[roundi(matched * b.size()) % b.size()]
		runner.check(matched >= 0.0 and matched < 1.0, "phase remains in loop")
		runner.check(FootPresentation.pose_error(source, chosen) <= FootPresentation.pose_error(source, b[0]) + 0.0061, "matched legs no worse than restarting the sprint, within phase tie margin")
		runner.check(FootPresentation.pose_error(source, chosen) <= FootPresentation.pose_error(source, b[roundi(phase * b.size()) % b.size()]) + 0.0061, "match considers actual legs rather than assuming equal source phases")
	runner.check(FootPresentation.leg_samples(jog) == a, "leg samples cached across players")


func test_measured_cadence_slows_when_translation_is_blocked() -> void:
	var target := FootPresentation.cadence_target(6.0, Vector2.ZERO, C.TICK, true)
	runner.check(target == 0.0, "no travelling distance means no new stride demand")
	var cadence := 6.0
	for i in 60:
		cadence = FootPresentation.smooth_cadence(cadence, target, C.TICK, false)
	runner.check(cadence < 0.05 and PlayerView.choose_locomotion(cadence, "Sprint") == "Idle", "blocked athlete settles to idle despite nominal velocity")
	runner.check(is_equal_approx(FootPresentation.cadence_target(6.0, Vector2(0.1, 0), C.TICK, true), 6.0), "normal stride follows rendered travel")
	runner.check(FootPresentation.cadence_target(6.0, Vector2(12, 0), C.TICK, false) == 6.0, "teleport ignored")
	runner.check(FootPresentation.smooth_cadence(3.0, 0.0, 0.0, false) == 3.0, "pause freezes cadence")


func test_foot_support_is_upward_bounded_and_releases_smoothly() -> void:
	runner.check(FootPresentation.support_target(0.04, 0.16) == 0.0, "naturally lifted toe not dragged to ground")
	runner.check(is_equal_approx(FootPresentation.support_target(0.04, 0.0), 0.032), "small penetration correction")
	runner.check(FootPresentation.support_target(0.04, -1.0) == FootPresentation.MAX_LIFT, "large error capped")
	runner.check(FootPresentation.support_target(INF, 0.0) == 0.0, "missing rig safely disables support")
	var lift := FootPresentation.support_step(0.0, FootPresentation.MAX_LIFT, C.TICK)
	runner.check(lift > 0.0 and lift < FootPresentation.MAX_LIFT, "support ramps in")
	runner.check(FootPresentation.support_step(lift, 0.0, 0.0) == lift, "pause preserves support")
	runner.check(FootPresentation.support_step(lift, 0.0, 1.0) == 0.0, "support releases")
	var data := PlayerData.new()
	var view := PlayerView.new()
	view.build(Color.RED, Color.WHITE, data)
	runner.check(view.sole_indices.size() >= 2 and is_finite(view.sole_reference), "actual character has usable sole joints")
	runner.check(int(view.b["foot_l"]) >= 0 and int(view.b["foot_r"]) >= 0, "actual ankles exist")
	view.ground_lift = 0.06
	view.stride_speed = 5.0
	view.reset_presentation()
	runner.check(view.ground_lift == 0.0 and view.stride_speed < 0.0, "replay cut clears foot history")
	view.free()


func test_nearby_ball_orients_only_reachable_grounded_foot() -> void:
	var ankle := Vector3(0.0, 0.1, 0.0)
	var toe := Vector3(0.0, 0.05, 0.16)
	var left := FootPresentation.touch_profile(ankle, toe, Vector3(0.16, 0.15, 0.30))
	var right := FootPresentation.touch_profile(ankle, toe, Vector3(-0.16, 0.15, 0.30))
	runner.check(left.y > 0.0 and left.x > 0.0 and is_equal_approx(left.x, -right.x) and absf(left.x) <= FootPresentation.MAX_TOUCH_YAW + 0.000001, "toe turns towards nearby ball and mirrors")
	runner.check(FootPresentation.touch_profile(ankle, toe, Vector3(0, 0.15, 1.2)).is_zero_approx(), "far ball does not stretch leg")
	runner.check(FootPresentation.touch_profile(ankle, toe, Vector3(0, 0.8, 0.2)).is_zero_approx(), "aerial ball never receives ground adjustment")
	runner.check(FootPresentation.touch_profile(ankle, toe, Vector3(0, 0.15, -0.3)).is_zero_approx(), "no backwards ankle twist")
	runner.check(FootPresentation.touch_profile(ankle + Vector3.UP, toe + Vector3.UP, Vector3(0.16, 0.15, 0.30)).is_zero_approx(), "raised foot ignored")
