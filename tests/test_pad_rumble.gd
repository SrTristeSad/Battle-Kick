extends RefCounted
var runner


func test_pass_feedback_before_switch() -> void:
	var events := [{"type": "kick", "kind": "pass", "power": 12.0, "by": 1}, {"type": "switch", "human": 0, "from": 1, "to": 2}, {"type": "skill", "by": 1}]
	var out := PadRumble.collect(events, {1: 0, 7: 1}, {0: "joy3", 1: "joy6"}, {0: 0, 1: 1})
	runner.check(out.size() == 1 and out.get(3) == PadRumble.PASS, "original passer receives pulse")


func test_rumble_combat_routing_and_priority() -> void:
	var events := [{"type": "combat_hit", "by": 1, "victim": 7, "blocked": false}, {"type": "combat_down", "by": 1, "victim": 7}, {"type": "skill", "by": 7}]
	var out := PadRumble.collect(events, {1: 0, 7: 1}, {0: "joy2", 1: "joy4"}, {0: 0, 1: 1})
	runner.check(out.get(2) == PadRumble.HIT_GIVEN and out.get(4) == PadRumble.DOWN, "attacker/victim distinct, knockdown wins")
	out = PadRumble.collect([{"type": "combat_hit", "by": 1, "victim": 7, "blocked": true}], {1: 0, 7: 1}, {0: "kb1", 1: "joy4"}, {0: 0, 1: 1})
	runner.check(out.size() == 1 and out.get(4) == PadRumble.BLOCK, "keyboard ignored")


func test_goal_save_and_stoppage_feedback() -> void:
	var devices := {0: "joy0", 1: "joy2", 2: "touch"}
	var teams := {0: 0, 1: 1, 2: 0}
	var out := PadRumble.collect([{"type": "save", "by": 6}], {}, devices, teams, {6: 1})
	runner.check(out.size() == 1 and out.get(2) == PadRumble.SAVE, "AI keeper's team receives save cue")
	out = PadRumble.collect([{"type": "goal", "team": 0}], {}, devices, teams)
	runner.check(out.size() == 2 and out.get(0) == PadRumble.GOAL and out.get(2) == PadRumble.CONCEDE, "goal and concede distinct")
	out = PadRumble.collect([{"type": "goal", "team": 0}, {"type": "fulltime"}], {}, devices, teams)
	runner.check(out.is_empty(), "stoppage clears pending pulses")


func test_rumble_backend_limits_and_stop() -> void:
	var starts: Array = []
	var stops: Array = []
	var pad := PadRumble.new(func(id: int, weak: float, strong: float, duration: float): starts.append([id, weak, strong, duration]), func(id: int): stops.append(id), func(id: int) -> bool: return id == 2)
	pad.dispatch({2: Vector4(2.0, 3.0, 0.0, 4), 5: PadRumble.GOAL}, 2.0, 1000)
	runner.check(starts.size() == 1, "only supported pad starts")
	runner.check(starts[0][0] == 2 and starts[0][1] == 1.0 and starts[0][2] == 1.0 and starts[0][3] > 0.0, "finite bounded pulse")
	pad.dispatch({2: PadRumble.PASS}, 0.65, 1010)
	runner.check(starts.size() == 1, "weak pulse cannot interrupt")
	pad.dispatch({2: PadRumble.GOAL}, 0.65, 1015)
	runner.check(starts.size() == 2 and is_equal_approx(float(starts[1][2]), PadRumble.GOAL.y * 0.65), "stronger pulse preempts and scales")
	pad.dispatch({2: PadRumble.GOAL}, 0.0, 1020)
	runner.check(stops == [2] and pad._playing.is_empty(), "off cancels motor")
	pad.dispatch({2: PadRumble.SHOT}, 0.65, 1100)
	pad.stop_all()
	pad.stop_all()
	runner.check(stops == [2, 2] and pad._playing.is_empty(), "stop is idempotent")


func test_rumble_does_not_restart_each_tick() -> void:
	var starts: Array = []
	var pad := PadRumble.new(func(id: int, _weak: float, _strong: float, _duration: float): starts.append(id), func(_id: int): pass, func(_id: int) -> bool: return true)
	pad.dispatch({0: PadRumble.GOAL}, 1.0, 1000)
	for t in range(1016, 1400, 16):
		pad.dispatch({0: PadRumble.GOAL}, 1.0, t)
	runner.check(starts.size() == 1, "no vibration restart each frame")
	pad.dispatch({0: PadRumble.PASS}, 1.0, 1500)
	runner.check(starts.size() == 2, "new pulse after expiration")
	pad.stop_device(0)
	runner.check(pad._playing.is_empty(), "unbind clears state")
