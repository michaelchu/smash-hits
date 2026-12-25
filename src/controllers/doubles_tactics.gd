extends RefCounted

## Read public court positions only. The shot still goes through the same
## reach, accuracy and flight model as a human's request.
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")

var _config: Config
var _first: Footwork
var _second: Footwork
var _partner: Footwork


func _init(config: Config, players: Array[Footwork], id: int) -> void:
	_config = config
	_first = players[1 - id % 2]
	_second = players[(1 - id % 2) + 2]
	_partner = players[id ^ 2]


func opponents_deep() -> bool:
	return minf(absf(_first.position.z), absf(_second.position.z)) > _config.start_depth


## Keep style preferences, but reward downward chances, quick exchanges
## and blocks (the existing net shot) over handing the attack back.
func preferences(base: Vector4, bird: Vector3, stretch: float) -> Vector4:
	var weights := base * _config.doubles_shot_bias
	var depth := absf(bird.z)
	var front := depth <= _config.net_play_depth
	if opponents_deep():
		weights.y *= 4.0
		weights.x *= 0.4
	elif maxf(absf(_first.position.z), absf(_second.position.z)) < _config.start_depth:
		weights.x *= 3.0
	if stretch > 0.85:
		weights.x *= 2.0
		weights.z *= 0.35
	if front:
		weights.z *= 4.0
		if bird.y < _config.attack_height(bird.z):
			weights.y *= 2.0
	elif absf(_partner.position.z) <= _config.net_play_depth:
		# Use the teammate waiting to finish a blocked smash.
		weights.z *= 1.5
	if bird.y < _config.lift_height:
		weights.w = 0.0
		# A soft block can steal the attack from the midcourt. When
		# stretched or facing a net player, prefer the safer deep lift.
		if (
			not front
			and (
				stretch > 0.85
				or minf(absf(_first.position.z), absf(_second.position.z)) < _config.net_play_depth
			)
		):
			weights.y *= 0.4
	return weights


## Return a lateral aim fraction. The callers add normal aim error.
func placement(
	bird: Vector3, action: StringName, awareness: float, rng: RandomNumberGenerator
) -> float:
	var width := _config.doubles_aim_width
	var a := _first.position.x
	var b := _second.position.x
	var centre := (a + b) * 0.5
	var direct := clampf(bird.x / width, -0.85, 0.85)
	if rng.randf() > awareness:
		return direct if rng.randf() < 0.5 else rng.randf_range(-0.8, 0.8)
	var attack := action in [&"smash", &"drive"]
	if attack and maxf(_first.recovery, _second.recovery) > 0.0:
		# Jam a defender whose feet are still committed to the last shot.
		var slow := a if _first.recovery > _second.recovery else b
		return clampf(slow / width, -0.85, 0.85)

	var left := minf(a, b) + _config.doubles_half_width
	var right := _config.doubles_half_width - maxf(a, b)
	var middle := absf(a - b) * 0.5
	if maxf(left, right) > middle + _config.reach * 0.5:
		# A front/back pair or a pair crowded into one channel leaves a wing open.
		if absf(left - right) < _config.service_stance:
			return (1.0 if rng.randf() < 0.5 else -1.0) * 0.85
		return 0.85 if right > left else -0.85
	if attack and (middle > _config.reach or rng.randf() < 0.5):
		return centre / width
	# A straight attack lets the front player hunt the predictable block.
	return direct if attack else (0.8 if right > left else -0.8)
