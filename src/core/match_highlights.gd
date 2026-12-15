class_name MatchHighlights
extends RefCounted
## Session-only archive. Each clip is a copy of references to immutable
## replay snapshots. No new world simulation, input, audio or game RNG.

const MAX_CLIPS := 6
const CLIP_SECONDS := 3.6
const MIN_FRAMES := 30
const DUPLICATE_TICKS := 72
var clips: Array[Dictionary] = []


static func enabled(sim: MatchSim, config: Dictionary) -> bool:
	return not sim.practice and bool(config.get("replays", true))


static func describe(sim: MatchSim, event: Dictionary) -> Dictionary:
	var kind := str(event.get("type", ""))
	var priority := 0
	var title := ""
	var actor := int(event.get("by", -1))
	var team := int(event.get("team", -1))
	match kind:
		"goal":
			actor = int(event.get("scorer", -1))
			title = "Gol contra" if bool(event.get("own", false)) else "Gol"
			priority = 100
			if bool(event.get("overtime", false)):
				title = "Gol de ouro"
				priority = 130
			elif bool(event.get("late_lead", false)):
				title = "Gol decisivo" if not bool(event.get("own", false)) else "Gol contra decisivo"
				priority = 120
		"save":
			if int(event.get("attacking_team", -1)) < 0:
				return {}
			title = "Defesa do goleiro" if bool(event.get("catch", false)) else "Defesa espalmada"
			priority = 64 + (8 if bool(event.get("diving", false)) else 0)
		"shot_block":
			title = "Chute bloqueado"
			priority = 58
		"post":
			if float(event.get("speed", 0.0)) < 3.0:
				return {}
			title = "Bola na trave"
			priority = 52
		"aerial":
			if not bool(event.get("shot", false)):
				return {}
			title = AerialPlay.name_for(int(event.get("kind", MatchSim.AER_VOLLEY)))
			priority = 44
		"combat_down":
			if not sim.street_combat:
				return {}
			title = "Derrubada"
			priority = 30
	if priority == 0:
		return {}
	var name := ""
	if actor >= 0 and actor < sim.players.size():
		var p := sim.players[actor] as SimPlayer
		name = p.data.name
		if team < 0:
			team = p.team
	return {"id": sim.tick_n, "kind": kind, "title": title, "name": name,
		"team": team, "time": sim.time_played, "priority": priority,
		"score": sim.score.duplicate()}


func observe(sim: MatchSim) -> void:
	if sim.events.is_empty():
		return
	var candidate := {}
	for event in sim.events:
		var row := describe(sim, event)
		if not row.is_empty() and (candidate.is_empty() or int(row["priority"]) > int(candidate["priority"])):
			candidate = row
	if candidate.is_empty():
		return
	var replacement := -1
	for i in clips.size():
		var old := clips[i]
		var gap := int(candidate["id"]) - int(old["id"])
		if gap == 0:
			return
		# Do not retain both a launch and its immediate outcome. Two
		# distinct goals remain distinct, even in an artificial fixture.
		if gap > 0 and gap <= DUPLICATE_TICKS and not (old["kind"] == "goal" and candidate["kind"] == "goal"):
			if int(candidate["priority"]) <= int(old["priority"]):
				return
			replacement = i
			break
	if replacement < 0 and clips.size() >= MAX_CLIPS:
		# Keep the strongest six. Ties keep the earlier clip.
		for i in clips.size():
			if replacement < 0 or int(clips[i]["priority"]) < int(clips[replacement]["priority"]):
				replacement = i
		if int(candidate["priority"]) <= int(clips[replacement]["priority"]):
			return
	var frames := sim.replay_frames(CLIP_SECONDS)
	if frames.size() < MIN_FRAMES:
		return
	candidate["frames"] = frames
	if replacement >= 0:
		clips.remove_at(replacement)
	clips.append(candidate)
	clips.sort_custom(func(a, b): return int(a["id"]) < int(b["id"]))


func summary() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for clip in clips:
		var row := {}
		for key in clip:
			if key != "frames":
				row[key] = clip[key]
		row["score"] = (clip["score"] as Array).duplicate()
		result.append(row)
	return result


func frames_for(id: int) -> Array:
	for clip in clips:
		if int(clip["id"]) == id:
			# The playback owns its array, not the archive. Clearing
			# playback must not destroy the original highlights.
			return (clip["frames"] as Array).duplicate()
	return []


func clear() -> void:
	clips.clear()
