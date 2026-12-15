class_name FootPresentation
extends RefCounted
## Visual-only cadence, phase matching and bounded foot support. No
## change to simulation, hitboxes, root position or ball trajectory.

const PHASE_SAMPLES := 32
const LEG_BONES := ["thigh_l", "thigh_r", "calf_l", "calf_r"]
const MAX_LIFT := 0.08
const MAX_TOUCH_YAW := 0.18
const MAX_TOUCH_HEIGHT := 0.35
static var _samples := {}


static func running_clip(name: String) -> bool:
	return name in ["Jog_Fwd", "Sprint"]


static func leg_samples(clip: Animation) -> Array[PackedFloat32Array]:
	if clip == null or clip.length <= 0.0:
		return []
	var key := clip.get_instance_id()
	if _samples.has(key):
		var cached: Array[PackedFloat32Array] = _samples[key]
		return cached
	var tracks: Array[int] = []
	for bone: String in LEG_BONES:
		var found := -1
		for i in clip.get_track_count():
			if clip.track_get_type(i) == Animation.TYPE_ROTATION_3D and str(clip.track_get_path(i)).ends_with(":" + bone):
				found = i
				break
		if found < 0:
			return []
		tracks.append(found)
	var result: Array[PackedFloat32Array] = []
	for i in PHASE_SAMPLES:
		var t := clip.length * float(i) / PHASE_SAMPLES
		var row := PackedFloat32Array()
		for track in tracks:
			var q := clip.rotation_track_interpolate(track, t).normalized()
			row.append_array(PackedFloat32Array([q.x, q.y, q.z, q.w]))
		result.append(row)
	# Only two motion clips in ordinary play. Bound the cache even if the
	# library is rebuilt repeatedly by development tools.
	if _samples.size() >= 8:
		_samples.clear()
	_samples[key] = result
	return result


static func pose_error(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	if a.size() != b.size() or a.is_empty() or a.size() % 4 != 0:
		return INF
	var error := 0.0
	for i in range(0, a.size(), 4):
		var dot := a[i] * b[i] + a[i + 1] * b[i + 1] + a[i + 2] * b[i + 2] + a[i + 3] * b[i + 3]
		error += 1.0 - clampf(absf(dot), 0.0, 1.0)
	return error


static func match_phase(source: Animation, destination: Animation, phase: float) -> float:
	var wrapped := fposmod(phase, 1.0)
	var from_samples := leg_samples(source)
	var to_samples := leg_samples(destination)
	if from_samples.is_empty() or to_samples.is_empty():
		return wrapped
	var index := roundi(wrapped * from_samples.size()) % from_samples.size()
	var reference := from_samples[index]
	var best := 0
	var best_error := INF
	for i in to_samples.size():
		var candidate := float(i) / to_samples.size()
		var phase_distance := absf(wrapped - candidate)
		var error := pose_error(reference, to_samples[i]) + minf(phase_distance, 1.0 - phase_distance) * 0.012
		if error < best_error:
			best_error = error
			best = i
	return float(best) / to_samples.size()


static func cadence_target(speed: float, travel: Vector2, dt: float, continuous: bool) -> float:
	var nominal := maxf(0.0, speed)
	if not continuous or dt <= 0.0 or not travel.is_finite():
		return nominal
	# Rendered translation already accounts for separation, boundaries and
	# interpolation. Limit noisy one-frame estimates after corrections.
	return clampf(travel.length() / dt, 0.0, nominal * 1.35 + 0.30)


static func smooth_cadence(previous: float, target: float, dt: float, reset: bool) -> float:
	if reset or previous < 0.0:
		return target
	if dt <= 0.0:
		return previous
	return lerpf(previous, target, 1.0 - exp(-dt * 14.0))


static func relative_to(node: Node3D, ancestor: Node3D) -> Transform3D:
	var result := Transform3D.IDENTITY
	var item: Node = node
	while item != null and item != ancestor:
		if item is Node3D:
			result = (item as Node3D).transform * result
		item = item.get_parent()
	return result if item == ancestor else Transform3D.IDENTITY


static func support_target(reference: float, measured: float) -> float:
	if not is_finite(reference) or not is_finite(measured):
		return 0.0
	# Only relieve penetration. Never pull a naturally airborne foot down.
	return clampf(reference - measured - 0.008, 0.0, MAX_LIFT)


static func support_step(previous: float, target: float, dt: float) -> float:
	return move_toward(clampf(previous, 0.0, MAX_LIFT), clampf(target, 0.0, MAX_LIFT), maxf(dt, 0.0) * (1.8 if target > previous else 0.75))


# Return [ankle yaw, contact weight] from actual animated ankle/toe
# coordinates in model space. Do not stretch a foot towards a far ball.
static func touch_profile(ankle: Vector3, toe: Vector3, ball: Vector3) -> Vector2:
	if not ankle.is_finite() or not toe.is_finite() or not ball.is_finite() or ball.y > MAX_TOUCH_HEIGHT or ball.y < 0.0:
		return Vector2.ZERO
	if toe.y > 0.25:
		return Vector2.ZERO
	var foot_dir := Vector2(toe.x - ankle.x, toe.z - ankle.z)
	var ball_dir := Vector2(ball.x - ankle.x, ball.z - ankle.z)
	if foot_dir.length_squared() < 0.0025 or ball_dir.length_squared() < 0.0064 or foot_dir.normalized().dot(ball_dir.normalized()) < 0.25:
		return Vector2.ZERO
	var weight := 1.0 - smoothstep(0.17, 0.48, toe.distance_to(ball))
	# Positive rotation about 3D Y corresponds to negative rotation in XZ.
	var yaw := clampf(-foot_dir.angle_to(ball_dir), -MAX_TOUCH_YAW, MAX_TOUCH_YAW) * weight
	return Vector2(yaw, weight)
