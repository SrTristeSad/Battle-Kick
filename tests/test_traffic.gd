extends RefCounted
var runner

func _sim(field: int, practice: bool = false, enabled: bool = true) -> MatchSim:
	var pair := TeamFactory.quick_pair(90)
	var sim := MatchSim.new()
	sim.setup(pair[0], pair[1], {"field_type": field, "street_combat": true, "practice": practice, "traffic": enabled, "length": 120.0})
	sim.phase = C.PH_PLAY
	sim.traffic_until = 0.0
	return sim

func test_traffic_excluded_from_court_practice_and_disabled() -> void:
	for sim in [_sim(C.FIELD_COURT), _sim(C.FIELD_STREET, true), _sim(C.FIELD_STONES, false, false)]:
		sim.tick()
		runner.check(not sim.traffic_enabled and sim.phase != C.PH_TRAFFIC, "traffic excluded")

func test_traffic_freezes_and_resumes_exact_match_state() -> void:
	for field in [C.FIELD_STREET, C.FIELD_STONES]:
		var sim := _sim(field)
		var p := sim.players[sim.ball.owner] as SimPlayer
		p.power_cd = 6.0
		p.power_t = 2.0
		p.resistance = 55.0
		var owner := sim.ball.owner
		var at := p.pos
		var ball_at := sim.ball.pos
		var clock := sim.clock
		var played := sim.time_played
		var snapshots := sim.replay_buf.size()
		sim.tick()
		runner.check(sim.phase == C.PH_TRAFFIC, "car stops both open fields")
		for i in range(ceili(C.TRAFFIC_TOTAL_TIME / C.TICK) + 2):
			if sim.phase != C.PH_TRAFFIC:
				break
			sim.tick()
		runner.check(sim.phase == C.PH_PLAY and sim.traffic_until >= C.TRAFFIC_MIN_INTERVAL, "match resumes and next car scheduled")
		runner.check(is_equal_approx(sim.clock, clock) and is_equal_approx(sim.time_played, played), "clock frozen")
		runner.check(sim.ball.owner == owner and sim.ball.pos == ball_at and p.pos == at, "possession and positions retained")
		runner.check(p.power_cd == 6.0 and p.power_t == 2.0 and p.resistance == 55.0, "combat and powers frozen")
		runner.check(sim.replay_buf.size() == snapshots, "traffic omitted from match replays")

func test_car_waits_until_ball_is_controlled() -> void:
	var sim := _sim(C.FIELD_STREET)
	sim.ball.owner = -1
	sim.ball.pos = Vector3(0, 2.5, 0)
	sim.ball.vel = Vector3(15, 0, 0)
	sim.tick()
	runner.check(sim.phase != C.PH_TRAFFIC, "does not interrupt shot in flight")
	sim.phase = C.PH_PLAY
	var p := sim.players[1] as SimPlayer
	p.set_state(C.ST_RUN, 0)
	p.charge_t = 0.2
	sim.ball.owner = p.index
	sim.tick()
	runner.check(sim.phase != C.PH_TRAFFIC, "does not interrupt charged shot")

func test_car_lane_clearance_and_position() -> void:
	var sim := _sim(C.FIELD_STONES)
	sim.tick()
	sim.phase_t = C.TRAFFIC_TOTAL_TIME - C.TRAFFIC_CLEAR_TIME - C.TRAFFIC_DRIVE_TIME * 0.5
	runner.check(absf(sim.traffic_player_position(Vector2.ZERO).y) >= C.TRAFFIC_CLEARANCE - 0.01, "central players move onto sidewalk")
	runner.check(absf(sim.traffic_player_position(Vector2(0, -C.STREET_HZ + 0.5)).y) > C.STREET_HZ, "players at curb leave road")
	runner.check(sim.traffic_player_position(Vector2(4, 8)) == Vector2(4, 8), "players already clear stay put")
	runner.check(absf(sim.traffic_car_x()) < 0.01, "car crosses pitch centre")
	sim.phase_t = 0.0
	runner.check(sim.traffic_player_position(Vector2.ZERO).is_equal_approx(Vector2.ZERO), "players return")
	runner.check(absf(sim.traffic_car_x()) > C.STREET_HX, "car leaves field")
	var car := TrafficCar.new()
	car.build()
	runner.check(car.model != null and car.wheels.size() == 4 and not car.visible, "imported car and four wheels ready")
	car.present(true, -4.0, 1.0)
	car.present(true, -2.0, 1.0)
	runner.check(car.visible and car.position.x == -2.0 and car.wheel_angle > 0.0, "car moves and wheels rotate")
	car.present(false, 0.0, 1.0)
	runner.check(not car.visible, "car hides when traffic ends")
	car.free()


func test_two_cars_can_cross_without_shoulder_or_collision() -> void:
	var sim := _sim(C.FIELD_STREET)
	sim.tick()
	sim.traffic_count = 2
	sim.phase_t = C.TRAFFIC_TOTAL_TIME - C.TRAFFIC_CLEAR_TIME - C.TRAFFIC_DRIVE_TIME * 0.5
	runner.check(is_equal_approx(sim.traffic_car_x(0), sim.traffic_car_x(1)), "vehicles meet at midpoint")
	runner.check(sim.traffic_vehicle_direction(0) == -sim.traffic_vehicle_direction(1), "opposing directions")
	runner.check(absf(sim.traffic_car_z(0) - sim.traffic_car_z(1)) == 2.0 * C.TRAFFIC_LANE_OFFSET, "separate travel lanes")
	var cars: Array[TrafficCar] = []
	for i in 2:
		var car := TrafficCar.new()
		car.build(i)
		car.present(true, sim.traffic_car_x(i), sim.traffic_vehicle_direction(i), sim.traffic_car_z(i))
		var box := NeighborhoodModels.bounds(car)
		runner.check(box.position.z > -C.STREET_HZ and box.end.z < C.STREET_HZ, "car fully inside road")
		cars.append(car)
	runner.check(not NeighborhoodModels.bounds(cars[0]).intersects(NeighborhoodModels.bounds(cars[1])), "vehicle bodies do not overlap")
	for car in cars:
		car.free()
	for p in sim.players:
		if p.active:
			runner.check(absf(sim.traffic_player_position(p.pos).y) > C.STREET_HZ, "all athletes evacuated")
