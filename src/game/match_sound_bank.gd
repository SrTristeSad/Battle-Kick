class_name MatchSoundBank
extends RefCounted
## Small original procedural effects. Built once while the match loads;
## no speech, music, external samples, or per-frame PCM synthesis.

const RATE := 22050
const EFFECTS := {
	"step_court": [0.085, 155.0, 85.0, 0.45, 0.20, 0.025],
	"step_asphalt": [0.105, 105.0, 55.0, 0.62, 0.32, 0.029],
	"step_dirt": [0.13, 80.0, 40.0, 0.34, 0.42, 0.038],
	"bounce_asphalt": [0.14, 160.0, 70.0, 0.28, 0.20, 0.035],
	"bounce_dirt": [0.11, 95.0, 42.0, 0.38, 0.22, 0.026],
	"body_hit": [0.22, 115.0, 42.0, 0.26, 0.34, 0.053],
	"guard_hit": [0.15, 190.0, 95.0, 0.40, 0.20, 0.036],
	"fall": [0.29, 80.0, 35.0, 0.30, 0.42, 0.067],
	"whiff": [0.19, 290.0, 90.0, 0.02, 0.64, 0.055],
	"trap": [0.09, 96.0, 48.0, 0.27, 0.14, 0.025],
	"fire": [0.48, 135.0, 65.0, 0.27, 0.65, 0.12],
	"power_speed": [0.31, 140.0, 440.0, 0.19, 0.35, 0.095],
	"power_strength": [0.37, 90.0, 165.0, 0.55, 0.21, 0.12],
	"power_fire": [0.34, 95.0, 175.0, 0.25, 0.40, 0.10],
	"street_cheer": [1.65, 170.0, 135.0, 0.11, 0.64, 0.44],
}
const LOOPS := ["street_bed", "car_engine"]
static var _cache := {}


static func names() -> Array[String]:
	var result: Array[String] = []
	for key in EFFECTS:
		result.append(str(key))
	for key in LOOPS:
		result.append(str(key))
	return result


static func stream(key: String) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key] as AudioStreamWAV
	var audio: AudioStreamWAV
	if EFFECTS.has(key):
		audio = _effect(key)
	elif key in LOOPS:
		audio = _loop(key)
	else:
		return null
	_cache[key] = audio
	return audio


static func _pcm(values: PackedFloat32Array, looping: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(values.size() * 2)
	var peak := 0.001
	for value in values:
		peak = maxf(peak, absf(value))
	var gain := (0.52 if looping else 0.82) / peak
	for i in values.size():
		bytes.encode_s16(i * 2, roundi(clampf(values[i] * gain, -1.0, 1.0) * 32767.0))
	var audio := AudioStreamWAV.new()
	audio.format = AudioStreamWAV.FORMAT_16_BITS
	audio.mix_rate = RATE
	audio.stereo = false
	audio.data = bytes
	if looping:
		audio.loop_mode = AudioStreamWAV.LOOP_FORWARD
		audio.loop_begin = 0
		audio.loop_end = values.size()
	return audio


static func _effect(key: String) -> AudioStreamWAV:
	var spec: Array = EFFECTS[key]
	var duration := float(spec[0])
	var count := maxi(1, roundi(duration * RATE))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1993 + key.hash()
	var values := PackedFloat32Array()
	values.resize(count)
	var phase := 0.0
	var filtered := 0.0
	for i in count:
		var t := float(i) / RATE
		var progress := t / duration
		var frequency := lerpf(float(spec[1]), float(spec[2]), progress)
		phase += TAU * frequency / RATE
		var white := rng.randf_range(-1.0, 1.0)
		filtered = lerpf(filtered, white, 0.19)
		var texture := filtered * 0.72 + (white - filtered) * (0.65 if key == "step_asphalt" or key == "guard_hit" else 0.16)
		var env := minf(1.0, t / 0.004) * minf(1.0, (duration - t) / 0.018) * exp(-t / float(spec[5]))
		var tone := sin(phase) + sin(phase * 2.01) * 0.18
		if key == "street_cheer":
			# A small, abstract neighborhood crowd reaction, not sampled voices.
			tone *= sin(t * TAU * 5.0)
			texture *= 0.65 + 0.35 * sin(t * TAU * 4.2)
		values[i] = (tone * float(spec[3]) + texture * float(spec[4])) * env
	return _pcm(values, false)


static func _loop(key: String) -> AudioStreamWAV:
	var duration := 4.0 if key == "street_bed" else 2.0
	var count := roundi(duration * RATE)
	var cross := roundi(0.12 * RATE)
	var values := PackedFloat32Array()
	values.resize(count + cross)
	var rng := RandomNumberGenerator.new()
	rng.seed = 66231 + key.hash()
	var low := 0.0
	var mid := 0.0
	for i in values.size():
		var t := float(i) / RATE
		var white := rng.randf_range(-1.0, 1.0)
		low = lerpf(low, white, 0.012)
		mid = lerpf(mid, white, 0.12)
		if key == "car_engine":
			var motor := sin(TAU * 56.0 * t) * 0.48 + sin(TAU * 112.0 * t) * 0.21 + sin(TAU * 168.0 * t) * 0.08
			values[i] = motor * (0.84 + 0.16 * sin(TAU * 4.0 * t)) + low * 0.75 + mid * 0.18
		else:
			values[i] = low * 1.3 + mid * (0.38 + 0.10 * sin(TAU * 0.5 * t))
	# Blend tail into the beginning to avoid a seam at a loop boundary.
	for i in cross:
		var fraction := float(i) / float(cross)
		values[i] = lerpf(values[count + i], values[i], fraction)
	values.resize(count)
	return _pcm(values, true)
