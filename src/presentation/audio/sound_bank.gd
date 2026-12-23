extends RefCounted

## Court samples and procedural cues are prepared once outside the physics loop.
## All variations are local to the listener and independent of the match seed.
const TAKES := {
	&"touch": 1,
	&"serve": 1,
	&"slice": 1,
	&"drive": 2,
	&"clear": 2,
	&"smash": 2,
	&"floor": 3,
	&"shoe": 3,
	&"skid": 1
}
const RATE := 24000
const PEAK := 0.84
var _sounds: Dictionary[StringName, Array] = {}
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.seed = 721919
	for key: StringName in TAKES:
		for i in TAKES[key]:
			var file := String(key) + (str(i) if TAKES[key] > 1 else "")
			_add(key, _sample(file))
	_add(&"cord", _cord())
	_add(&"select", _button(true), false)
	_add(&"back", _button(false), false)
	_add(&"applause", _applause(false), false)
	_add(&"ovation", _applause(true), false)


func stream(key: StringName, pan: int = 0, take := 0) -> AudioStreamWAV:
	var variants: Array = _sounds[key]
	if variants.size() == 1:
		return variants[0]
	return variants[3 * posmod(take, TAKES.get(key, 1)) + clampi(pan, -1, 1) + 1]


static func _sample(file: String) -> PackedFloat32Array:
	var path := "res://assets/audio/%s.wav" % file
	# Raw source checkouts may run headless before the first editor import.
	var wav := (
		AudioStreamWAV.load_from_file(path) if FileAccess.file_exists(path) else load(path)
		as AudioStreamWAV
	)
	assert(wav.mix_rate == RATE and not wav.stereo and wav.format == AudioStreamWAV.FORMAT_16_BITS)
	var pcm := wav.data
	var samples := PackedFloat32Array()
	samples.resize(pcm.size() >> 1)
	for i in samples.size():
		samples[i] = pcm.decode_s16(i * 2) / 32768.0
	return samples


static func _buffer(duration: float) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(roundi(RATE * duration))
	return data


## A damped mode. Bend is an initial frequency offset that decays in 4 ms.
static func _mode(
	data: PackedFloat32Array, hz: float, strength: float, decay: float, at := 0.0, bend := 0.0
) -> void:
	var start := roundi(RATE * at)
	var phase := 0.0
	var falloff := exp(-1.0 / (decay * RATE))
	var glide := exp(-1.0 / (0.004 * RATE))
	for i in range(start, mini(data.size(), start + roundi(7.0 * RATE * decay))):
		data[i] += strength * sin(phase)
		phase += TAU * (hz + bend) / RATE
		strength *= falloff
		bend *= glide


## A band of noise with independent attack, damping and brightness.
func _brush(
	data: PackedFloat32Array,
	at: float,
	strength: float,
	attack: float,
	decay: float,
	bright: float,
	low: float
) -> void:
	var start := roundi(RATE * at)
	var rise := 1.0
	var falloff := exp(-1.0 / (decay * RATE))
	var ramp := exp(-1.0 / (attack * RATE))
	var fast := 0.0
	var slow := 0.0
	for i in range(start, mini(data.size(), start + roundi(6.0 * RATE * decay))):
		var noise := _random.randf_range(-1.0, 1.0)
		fast += bright * (noise - fast)
		slow += low * (noise - slow)
		data[i] += (fast - slow) * strength * (1.0 - rise)
		strength *= falloff
		rise *= ramp


func _cord() -> PackedFloat32Array:
	var data := _buffer(0.29)
	_mode(data, 183, 0.31, 0.033, 0, 68)
	_mode(data, 436, 0.18, 0.016, 0, 43)
	_brush(data, 0, 1.5, 0.001, 0.017, 0.67, 0.14)
	_brush(data, 0.023, 0.55, 0.004, 0.023, 0.47, 0.13)
	return data


func _button(accepted: bool) -> PackedFloat32Array:
	var data := _buffer(0.126)
	var note := 660.0 if accepted else 494.0
	_mode(data, note, 0.36, 0.014, 0, 38)
	_mode(data, note * 1.5, 0.18, 0.010, 0.004)
	_brush(data, 0, 0.42, 0.0004, 0.004, 0.89, 0.26)
	return data


func _applause(full: bool) -> PackedFloat32Array:
	var data := _buffer(1.90 if full else 0.85)
	# Individual listeners react at different times and clap at their own pace.
	for listener in 32 if full else 12:
		var at := _random.randf_range(0.105, 0.405 if full else 0.32)
		var period := _random.randf_range(0.145, 0.275)
		var loudness := _random.randf_range(0.22, 0.79) if listener > 2 else 1.34
		for clap in 6 if full else 3:
			_brush(data, at, loudness, 0.00015, 0.004, 0.71, 0.09)
			_brush(data, at + 0.0027, loudness * 0.68, 0.0007, 0.011, 0.41, 0.067)
			_mode(data, _random.randf_range(760, 1630), loudness * 0.25, 0.004, at)
			loudness *= 0.86 if full else 0.63
			at += period * _random.randf_range(0.9, 1.1)
	# Broad vocal resonances under the sharper applause. The pitch rises
	# gently with the crowd, without a distinct repeating voice sample.
	var low := 0.0
	var low_last := 0.0
	var high := 0.0
	var high_last := 0.0
	for i in data.size():
		var t := float(i) / data.size()
		var envelope := smoothstep(0.1, 0.25, t) * (1.0 - smoothstep(0.25, 0.98, t))
		var noise := _random.randf_range(-1, 1)
		var base := TAU * (254.0 + 91.0 * envelope) / RATE
		var a := 1.948 * cos(base) * low - 0.974 * 0.974 * low_last + 0.003 * noise
		var b := 1.926 * cos(base * 2.82) * high - 0.963 * 0.963 * high_last + 0.009 * noise
		low_last = low
		low = a
		high_last = high
		high = b
		data[i] += (low * 0.55 + high) * envelope * (1.1 if full else 0.52)
	return data


func _add(key: StringName, data: PackedFloat32Array, spatial := true) -> void:
	# Irregular delayed reflections. Filtering attenuates the highest modes
	# on subsequent bounces, without a scene-wide reverb effect.
	if key in [&"cord", &"applause", &"ovation"]:
		for delay: int in [211, -337, 571, -827, 1123]:
			var filtered := 0.0
			var feedback := signi(delay) * (0.38 if spatial else 0.24)
			for i in range(absi(delay), data.size()):
				filtered += 0.65 * (data[i - absi(delay)] - filtered)
				data[i] += feedback * filtered
	var peak := 0.0
	var dc := 0.0
	for i in data.size():
		dc += 0.008 * (data[i] - dc)
		data[i] = (data[i] - dc) * smoothstep(0, 4, i) * smoothstep(0, 624, data.size() - 1 - i)
		peak = maxf(peak, absf(data[i]))
	var scale := 32767.0 * PEAK / maxf(peak, 0.00001)
	var variants: Array[AudioStreamWAV] = []
	for pan in range(-1 if spatial else 0, 2 if spatial else 1):
		var pcm := PackedByteArray()
		pcm.resize(data.size() * 4)
		var left := scale * (0.69 if pan > 0 else 1.0)
		var right := scale * (0.69 if pan < 0 else 1.0)
		var audience := key == &"applause" or key == &"ovation"
		for i in data.size():
			# A diffuse audience across both stands, downmixable to mono.
			var side := 0.0
			if audience and i >= 447:
				side = data[i - 447] * 0.32 * smoothstep(0, 624, data.size() - 1 - i)
			var center := data[i] * (0.68 if audience else 1.0)
			pcm.encode_s16(i * 4, roundi((center + side) * left))
			pcm.encode_s16(i * 4 + 2, roundi((center - side) * right))
		var wav := AudioStreamWAV.new()
		wav.format = AudioStreamWAV.FORMAT_16_BITS
		wav.mix_rate = RATE
		wav.stereo = true
		wav.data = pcm
		wav.resource_name = String(key)
		variants.append(wav)
	if not _sounds.has(key):
		_sounds[key] = variants
	else:
		_sounds[key].append_array(variants)
