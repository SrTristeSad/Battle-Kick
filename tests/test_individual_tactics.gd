extends RefCounted
var runner


func _sim(order: int, side: int, overrides: Dictionary = {}) -> MatchSim:
	var pair := TeamFactory.quick_pair(451)
	(pair[side] as TeamData).formation = "2-2-1"
	var cfg := {"humans": [{"id": 0, "team": side}], "career_opponent": 1 - side, "career_user_style": ClubTactics.BALANCED, "career_user_orders": [order, order, order, order, order], "field_type": C.FIELD_COURT}
	cfg.merge(overrides, true)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], cfg)
	sim.phase = C.PH_PLAY
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0.0, C.BALL_R, 0.0)
	sim._clear_court_tactics()
	return sim


func test_individual_plan_saves_atomically_and_migrates_legacy() -> void:
	var c := Career.create(452)
	var original := c.user().to_dict()
	var fixture := c.fixture_token()
	var rng_state := c.rng.state
	var plan := [1, 0, 3, 2, 2]
	runner.check(c.user_orders() == IndividualTactics.defaults(), "old behavior is the default")
	runner.check(c.set_user_plan(ClubTactics.POSSESSION, "3-1-1", plan), "formation and orders applied")
	plan[0] = 3
	runner.check(c.user_orders() == [1, 0, 3, 2, 2] and c.user().formation == "3-1-1", "input detached from saved plan")
	runner.check(c.user().to_dict()["players"] == original["players"] and c.rng.state == rng_state and c.fixture_token() == fixture, "no changes to roster, attributes or fixture")
	for bad in [[], [1, 1, 1, 1, 4], [true, 0, 0, 0, 0], [0.5, 0, 0, 0, 0]]:
		runner.check(not c.set_user_plan(0, "1-2-2", bad), "invalid instruction rejected")
	runner.check(not c.set_user_plan(0, "invalid", plan) and c.user().formation == "3-1-1" and c.user_tactic() == ClubTactics.POSSESSION, "invalid draft leaves all choices intact")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(c.to_dict()))
	runner.check(CareerStore.valid(saved), "valid save")
	var restored := Career.from_dict(saved)
	runner.check(restored.user_orders() == c.user_orders() and restored.user_orders()[0] is int and restored.user().formation == "3-1-1", "canonical plan restored")
	var legacy := saved.duplicate(true)
	legacy["opts"].erase("individual_orders")
	runner.check(CareerStore.valid(legacy) and Career.from_dict(legacy).user_orders() == IndividualTactics.defaults(), "legacy save has no special instructions")
	saved["opts"]["individual_orders"][1] = 9
	runner.check(not CareerStore.valid(saved), "malformed persisted instructions rejected")


func test_individual_instructions_change_real_ai_zones_on_both_sides() -> void:
	for side in 2:
		var neutral := _sim(IndividualTactics.NORMAL, side)
		var holding := _sim(IndividualTactics.HOLD, side)
		var attacking := _sim(IndividualTactics.ADVANCE, side)
		var wide := _sim(IndividualTactics.WIDE, side)
		var index := side * 6 + 1
		if (neutral.players[index] as SimPlayer).human >= 0:
			index += 1
		var base := TeamAI.attack_spot(neutral, neutral.players[index] as SimPlayer)
		var back := TeamAI.attack_spot(holding, holding.players[index] as SimPlayer)
		var front := TeamAI.attack_spot(attacking, attacking.players[index] as SimPlayer)
		var wing := TeamAI.attack_spot(wide, wide.players[index] as SimPlayer)
		var direction := neutral.attack_dir(side)
		runner.check((back.x - base.x) * direction < 0.0 and (front.x - base.x) * direction > 0.0, "holding and attacking depth differ")
		runner.check(absf(wing.y) > absf(base.y) and absf(wing.y) < wide.half_width(), "wider lane inside field")
		var normal_defense := TeamAI.defend_spot(neutral, neutral.players[index] as SimPlayer, false)
		var hold_defense := TeamAI.defend_spot(holding, holding.players[index] as SimPlayer, false)
		runner.check((hold_defense.x - normal_defense.x) * direction < 0.0, "holding zone is deeper")
		var manual := wide.players[int(wide.humans[0]["player"])] as SimPlayer
		runner.check(wide.individual_order(manual) == IndividualTactics.NORMAL and wide.individual_order(wide.players[side * 6] as SimPlayer) == IndividualTactics.NORMAL and wide.individual_order(wide.players[(1 - side) * 6 + 1] as SimPlayer) == IndividualTactics.NORMAL, "manual athlete, keeper and rivals unaffected")
		runner.check(wide.change_career_tactic(ClubTactics.HIGH_PRESS) and wide.individual_order(wide.players[index] as SimPlayer) == IndividualTactics.WIDE, "team instruction does not erase individual orders")


func test_individual_outlets_preserve_safe_support_and_noncareer_modes() -> void:
	runner.check(IndividualTactics.outlet_bias(IndividualTactics.HOLD, true, 5, 3, 3) < IndividualTactics.outlet_bias(IndividualTactics.HOLD, false, 5, 3, 3), "hold prefers rear support")
	runner.check(IndividualTactics.outlet_bias(IndividualTactics.ADVANCE, true, 5, 3, 3) > 0.0, "advance prefers safe forward option")
	runner.check(IndividualTactics.outlet_bias(IndividualTactics.WIDE, true, 7, 0.5, 3) == 0.0, "blocked lane no wide bonus")
	for options in [{"career_opponent": -1}, {"practice": true}, {"drill_slot": 2}, {"field_type": C.FIELD_STREET}, {"humans": []}, {"humans": [{"id": 0, "team": 0}, {"id": 1, "team": 1}]}]:
		var sim := _sim(IndividualTactics.HOLD, 0, options)
		for obj in sim.players:
			runner.check(sim.individual_order(obj as SimPlayer) == IndividualTactics.NORMAL, "other modes unchanged")
	var invalid := _sim(IndividualTactics.WIDE, 0, {"career_user_orders": [3]})
	runner.check(invalid.career_user_orders == IndividualTactics.defaults(), "invalid match data defaults safely")
	var reused := _sim(IndividualTactics.WIDE, 0)
	var pair := TeamFactory.quick_pair(453)
	reused.setup(pair[0], pair[1], {"humans": [{"id": 0, "team": 0}]})
	runner.check(reused.career_user_orders == IndividualTactics.defaults(), "simulator reuse resets instructions")
