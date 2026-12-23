extends RefCounted

## Singles recovery is relative to the lane of the next likely contact.
## The base is a steering target, never a change to the player's position.
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const STEP := 1.0 / 30.0

var feet: Feet
var _config: Config
var _flight: Flight
var _path := Flight.State.new()
var _base_depth: float
var _awareness: float
var _arrival := Vector3.ZERO
var _age := INF


func _init(config: Config, own: Feet, level: int, depth: float) -> void:
	_config = config
	feet = own
	_flight = Flight.new(config)
	_base_depth = depth
	_awareness = config.singles_awareness[level]


func reset() -> void:
	_age = INF


func recovery(bird: Vector3, velocity: Vector3, rival: Vector3, anticipation: float) -> Vector3:
	if feet.stroke_age < _age:
		_path.reset(bird, velocity)
		for tick in ceili(Flight.MAX_SHOT_SECONDS / STEP):
			_flight.advance(_path, STEP)
			if (
				_path.position.y <= 0
				or (
					_path.position.z > 0
					and _path.velocity.y <= 0
					and _path.position.y <= _config.max_contact
				)
			):
				break
		_arrival = _path.position
	_age = feet.stroke_age
	var lane := clampf(_arrival.x / _config.aim_width, -1, 1)
	var depth := _base_depth
	var shift := 0.6
	match feet.stroke:
		&"clear", &"lift", &"attack_clear", &"serve":
			# An underhit lift invites a steep attack. A deep clear buys
			# time to move in a little and still defend the straight side.
			var threat := 1.0 - smoothstep(_config.start_depth, _config.long_service, _arrival.z)
			depth = lerpf(_base_depth - 0.18, _config.start_depth + 0.28, threat)
			if feet.stroke == &"serve" and _arrival.y < _config.smash_height:
				depth = _base_depth - 0.35
		&"smash", &"jump_smash", &"half_smash", &"kill":
			depth = lerpf(_base_depth, _config.short_service + 0.45, feet.quality)
			shift = 1.0
		&"net", &"block", &"drop", &"fast_drop", &"slice":
			depth = _config.short_service + (0.2 if feet.stroke == &"net" else 0.8)
			shift = 0.9
	if feet.energy < _config.fatigue_threshold or feet.quality < 0.65:
		depth = lerpf(depth, _config.start_depth, 0.5)
	var x := lane * shift * _config.singles_recovery_shift + anticipation * _config.reach * 0.4
	var bias := 0.35 + _awareness * 0.65
	return Vector3(lerpf(rival.x * 0.18, x, bias), 0, -lerpf(_base_depth, depth, bias))
