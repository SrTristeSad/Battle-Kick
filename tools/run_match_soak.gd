extends SceneTree
## godot --headless --script res://tools/run_match_soak.gd -- <output.json> [duration_seconds]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if not args.is_empty() else "user://battle_kick_soak.json"
	var duration := clampf(float(args[1]), 5.0, 300.0) if args.size() > 1 else 120.0
	var results := []
	var failures := 0
	for config in MatchSoak.scenarios(duration):
		var result := MatchSoak.run_case(config)
		results.append(result)
		if not result["passed"]:
			failures += 1
		print("SOAK %s seed=%d field=%d surface=%d controller_mode=%s combat=%s ticks=%d score=%s warnings=%d %s" % [
			"PASS" if result["passed"] else "FAIL", config["seed"], config["field_type"],
			config["surface_type"], str(config["controller_mode"]), str(config["street_combat"]), result["tick"], str(result["score"]),
			result["warnings"].size(), result["error"]])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not write soak report: " + path)
		quit(1)
		return
	file.store_string(JSON.stringify({"schema": 2, "duration_seconds": duration, "failures": failures, "cases": results}, "  "))
	file.flush()
	var saved := file.get_error() == OK
	file.close()
	print("SOAK SUMMARY: %d cases, %d failures, report=%s" % [results.size(), failures, path])
	quit(0 if failures == 0 and saved else 1)
