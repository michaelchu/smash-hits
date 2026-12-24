extends RefCounted

## Keep one service history per match. Partners share the sequence, but
## a receiver's habit belongs to that seat even after a rotation.
const Config := preload("res://src/simulation/config.gd")
const Seats := preload("res://src/simulation/seats.gd")

var pressure := Vector4.ZERO
# Short serves since the last deep serve. -1 marks a flick on the previous turn.
var sequence := Vector2i.ZERO
var _config: Config


func _init(config: Config) -> void:
	_config = config


func launched(team: int, short: bool, flick: bool) -> void:
	if flick:
		sequence[team] = -1
	elif short:
		sequence[team] = maxi(0, sequence[team]) + 1
	else:
		sequence[team] = 0


func returned_short(seat: int, depth: float, stroke: StringName) -> void:
	var rush := (
		1.0
		- smoothstep(
			_config.net_play_depth, _config.short_service + _config.service_stance, absf(depth)
		)
	)
	var observed := 1.0 if _config.is_attack(stroke) else rush
	pressure[seat] = lerpf(pressure[seat], observed, _config.serve_memory_weight)


func adjustment(seat: int, depth: float, level: int, doubles: bool) -> float:
	var run := sequence[Seats.opponent_of(Seats.team_of(seat))]
	if run < 0:
		return -1.0
	var base := (
		(_config.start_depth + _config.short_service) * 0.5 if doubles else _config.start_depth
	)
	var forward := clampf((base - absf(depth)) / (base - _config.short_service), -1.0, 1.0)
	var awareness := (
		_config.doubles_awareness[level] if doubles else _config.singles_awareness[level]
	)
	var learned := _config.singles_learning[level] * pressure[seat]
	var pattern := smoothstep(1.0, 4.0, float(run))
	return _config.flick_weights.dot(Vector3(forward * awareness, learned, pattern))


## Split a single seeded draw so service choices don't consume extra tactic draws.
static func choose(roll: float, short_rate: float, share: float, adjustment: float) -> StringName:
	var flick := clampf((1.0 - short_rate) * share + adjustment, 0.0, 1.0)
	if roll >= 1.0 - flick:
		return &"flick"
	return &"short" if roll < short_rate else &"high"


func sync_state() -> Array:
	return [sequence, pressure]
