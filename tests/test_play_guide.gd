extends RefCounted
var runner


func _setup(field: int) -> MatchSim:
	var pair := TeamFactory.quick_pair(72)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "traffic": false, "humans": [{"id": 0, "team": 0}]})
	sim.phase = C.PH_PLAY
	for obj in sim.players:
		var p := obj as SimPlayer
		p.pos = Vector2(-6, -2)
		p.set_state(C.ST_RUN, 0.0)
	var h: Dictionary = sim.humans[0]
	var carrier := sim.players[1] as SimPlayer
	sim._give_control(h, carrier)
	carrier.pos = Vector2.ZERO
	carrier.facing = Vector2.RIGHT
	var receiver := sim.players[2] as SimPlayer
	receiver.pos = Vector2(4, 0)
	sim.ball.owner = carrier.index
	sim.ball.pos = C.v3(carrier.pos, C.BALL_R)
	return sim


func test_preview_uses_real_pass_selection_in_both_modes() -> void:
	for field in [C.FIELD_COURT, C.FIELD_STREET]:
		var sim := _setup(field)
		var carrier := sim.players[1] as SimPlayer
		var h: Dictionary = sim.humans[0]
		var inp: InputFrame = h["input"]
		inp.move = Vector2.RIGHT
		var target := sim.choose_pass_target(carrier, MatchSim.human_pass_direction(carrier, inp.move))
		var preview := sim.human_pass_preview()
		runner.check(target == 2 and preview.get("to", -1) == target, "preview matches actual target")
		inp.pass_pressed = true
		sim._human_control(h, C.TICK)
		runner.check(sim.pass_target == target and sim.visible_pass_receiver() == target, "real windup selects shown receiver")
		sim._release_kick(carrier, carrier.pending_v, carrier.pending_kind)
		runner.check(sim.visible_pass_receiver() == target, "released pass preserves intended receiver")
		sim.touch_id += 1
		runner.check(sim.visible_pass_receiver() == -1, "another touch removes marker")


func test_pass_indicators_clear_when_play_interrupts() -> void:
	var sim := _setup(C.FIELD_STREET)
	var carrier := sim.players[1] as SimPlayer
	var receiver := sim.players[2] as SimPlayer
	sim.pass_to(carrier, receiver)
	runner.check(sim.visible_pass_receiver() == receiver.index, "windup marker")
	carrier.set_state(C.ST_STAGGER, 0.2)
	runner.check(sim.visible_pass_receiver() == -1, "interrupted windup clears")
	carrier.set_state(C.ST_RUN, 0.0)
	sim.pass_to(carrier, receiver)
	sim.phase = C.PH_TRAFFIC
	runner.check(sim.visible_pass_receiver() == -1 and sim.human_pass_preview().is_empty(), "no markers during traffic")
	sim.phase = C.PH_PLAY
	receiver.set_state(C.ST_DOWN, 1.0)
	runner.check(sim.visible_pass_receiver() == -1, "downed receiver not highlighted")


func test_ball_arrow_stays_on_safe_border() -> void:
	var area := Rect2(20, 15, 900, 510)
	runner.check(PlayGuide.edge_indicator(area, area.get_center()).is_empty(), "no arrow for central ball")
	for point: Vector2 in [Vector2(-100, 250), Vector2(1200, 250), Vector2(450, -200), Vector2(450, 900), Vector2(2000, -1000)]:
		var edge := PlayGuide.edge_indicator(area, point)
		runner.check(not edge.is_empty(), "outside ball has arrow")
		var at: Vector2 = edge.get("at", Vector2(-999, -999))
		var dir: Vector2 = edge.get("dir", Vector2.ZERO)
		runner.check(area.has_point(at) and is_equal_approx(dir.length(), 1.0), "arrow inside usable viewport")


func test_personal_guide_distance_labels_and_priority() -> void:
	runner.check(PlayGuide.subject_distance(Vector3(1, 0, 1), Vector3(4, 7, 5)) == 5, "ground distance from athlete, not camera or altitude")
	runner.check(PlayGuide.subject_distance(Vector3.ZERO, Vector3.INF) == -1, "invalid ball has no distance")
	for area: Rect2 in [Rect2(14, 10, 612, 340), Rect2(24, 18, 1200, 660)]:
		for dir: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN, Vector2(1, 1).normalized()]:
			var edge := PlayGuide.edge_indicator(area, area.get_center() + dir * 3000.0)
			var at: Vector2 = edge["at"]
			var label_size := Vector2(54, 18)
			var pos := PlayGuide.indicator_label_position(area, at, dir, label_size)
			runner.check(area.encloses(Rect2(pos, label_size)), "whole label stays on usable screen")
			runner.check(not PlayGuide.separate_edge_markers(at, at + Vector2(20, 20)), "ball has priority over crowded pass marker")
			runner.check(PlayGuide.separate_edge_markers(at, at + Vector2(100, 0)), "separated receiver can be marked")
