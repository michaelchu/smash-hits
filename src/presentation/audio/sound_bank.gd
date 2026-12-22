extends RefCounted

## Short, original one-shots. A local noise source keeps synthesis independent
## of game seeds. All samples are built once, outside the input and physics loops.
const RATE := 24000
const PEAK := 0.84
var _sounds: Dictionary[StringName, Array] = {}
var _random := RandomNumberGenerator.new()


func _init() -> void:
	_random.seed = 721919
	_add(&"touch", _racket(0.0))
	_add(&"serve", _racket(0.23))
	_add(&"slice", _racket(0.31, true))
	_add(&"clear", _racket(0.58))
	_add(&"drive", _racket(0.74))
	_add(&"smash", _racket(1.0))
	_add(&"floor", _floor())
	_add(&"cord", _cord())
	_add(&"shoe", _shoe(false))
	_add(&"skid", _shoe(true))
	_add(&"select", _button(true), false)
	_add(&"back", _button(false), false)
	_add(&"applause", _applause(false), false)
	_add(&"ovation", _applause(true), false)


func stream(key: StringName, pan: int = 0) -> AudioStreamWAV:
	var variants: Array = _sounds[key]
	return variants[clampi(pan, -1, 1) + 1 if variants.size() == 3 else 0]


static func _buffer(duration: float) -> PackedFloat32Array:
	var data := PackedFloat32Array()
	data.resize(roundi(RATE * duration))
	return data


## A damped mode. Bend is an initial frequency offset that decays in 4 ms.
static func _mode(
	data: PackedFloat32Array, hz: float, strength: float, decay: float,
	at := 0.0, bend := 0.0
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
	data: PackedFloat32Array, at: float, strength: float, attack: float, decay: float,
	bright: float, low: float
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


func _racket(power: float, glancing := false) -> PackedFloat32Array:
	var data := _buffer(0.34)
	# Cork compression and frame, followed by inharmonic string modes.
	var bed := 1080.0 + 200.0 * power
	_mode(data, 275.0 + 43.0 * power, 0.36 + power * 0.48, 0.008, 0.0, 236.0)
	_mode(data, 577.0, 0.41, 0.004, 0.0, 121.0)
	_mode(data, bed, 0.28 + power * 0.38, 0.013 + power * 0.017, 0.0006, 45.0)
	_mode(data, bed * 1.51, 0.20, 0.012, 0.0003, -29.0)
	_mode(data, bed * 2.23, 0.19, 0.008, 0.0008)
	_brush(data, 0, 1.17 + power, 0.00014, 0.0037, 0.91, 0.16)
	_brush(data, 0, 0.36 + power * 0.68, 0.001, 0.014, 0.53, 0.06)
	if glancing:
		_brush(data, 0.003, 0.72, 0.003, 0.029, 0.80, 0.24)
	return data


func _floor() -> PackedFloat32Array:
	var data := _buffer(0.33)
	# The cork strikes the mat, then the skirt folds over it.
	_mode(data, 385, 0.86, 0.006, 0, 260)
	_mode(data, 684, 0.43, 0.007)
	_brush(data, 0, 0.85, 0.0003, 0.007, 0.78, 0.15)
	_mode(data, 525, 0.24, 0.004, 0.064)
	_brush(data, 0.061, 0.72, 0.001, 0.016, 0.66, 0.25)
	_brush(data, 0.117, 0.27, 0.002, 0.009, 0.69, 0.31)
	return data


func _cord() -> PackedFloat32Array:
	var data := _buffer(0.29)
	_mode(data, 183, 0.31, 0.033, 0, 68)
	_mode(data, 436, 0.18, 0.016, 0, 43)
	_brush(data, 0, 1.5, 0.001, 0.017, 0.67, 0.14)
	_brush(data, 0.023, 0.55, 0.004, 0.023, 0.47, 0.13)
	return data


func _shoe(skidding: bool) -> PackedFloat32Array:
	var data := _buffer(0.243)
	_mode(data, 107, 0.61, 0.012, 0.0, 98)
	_mode(data, 218, 0.17, 0.009)
	_brush(data, 0, 1.45, 0.0007, 0.015, 0.49, 0.05)
	_brush(data, 0.021, 0.71, 0.004, 0.018, 0.66, 0.09)
	if skidding:
		# Rubber sticks, slips, then grabs the mat a second time.
		var phase := 0.0
		for i in roundi(RATE * 0.121):
			var t := float(i) / RATE
			var pressure := smoothstep(0.0, 0.012, t) * (1.0 - smoothstep(0.041, 0.115, t))
			var slip := 1.0 - 0.88 * exp(-pow((t - 0.043) / 0.007, 2))
			var hz := 1420.0 + 185.0 * sin(t * 65.0) + _random.randf_range(-43.0, 43.0)
			phase += TAU * hz / RATE
			data[i + 246] += 0.22 * pressure * slip * (sin(phase) + 0.33 * sin(phase * 2.07))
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
	for listener in (32 if full else 12):
		var at := _random.randf_range(0.105, 0.405 if full else 0.32)
		var period := _random.randf_range(0.145, 0.275)
		var loudness := _random.randf_range(0.22, 0.79) if listener > 2 else 1.34
		for clap in (6 if full else 3):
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
	if key not in [&"select", &"back"]:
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
	_sounds[key] = variants
