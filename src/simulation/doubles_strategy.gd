extends RefCounted

## One view of the rally shared by both pairs. IDs are stable, court X is
## screen-relative, and only the sign of depth changes across the net.
enum Phase { SERVING, RECEIVING, ATTACKING, DEFENDING, NEUTRAL, TRANSITION }

const Seats := preload("res://src/simulation/seats.gd")
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Flight := preload("res://src/simulation/flight.gd")

var phase: Array[int] = [Phase.SERVING, Phase.RECEIVING]
var target_phase: Array[int] = [Phase.SERVING, Phase.RECEIVING]
var front: Array[int] = [0, 1]
var left: Array[int] = [0, 1]
var goals: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]

var _config: Config
var _flight: Flight
var _shift := Vector2.ZERO
var _duration := Vector2.ZERO
var _start: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _elapsed: Array[float] = [0.0, 0.0]
var _channel: Array[float] = [0.0, 0.0]
var _receiving := 1
var _deep := false
var _serving := false


func _init(config: Config, level: int, near_level := -1) -> void:
	_config = config
	_flight = Flight.new(config)
	for team in 2:
		var tier := clampi(near_level if team == 0 and near_level >= 0 else level, 0, 2)
		_shift[team] = config.doubles_shift[tier]
		_duration[team] = config.doubles_transition[tier]


func reset(players: Array[Footwork], server: int, receiver: int) -> void:
	_receiving = Seats.team_of(receiver)
	_serving = true
	_deep = false
	for team in 2:
		phase[team] = Phase.RECEIVING if team == _receiving else Phase.SERVING
		target_phase[team] = phase[team]
		front[team] = receiver if team == _receiving else server
		left[team] = team if players[team].position.x < players[team + 2].position.x else team + 2
		_elapsed[team] = 0.0
		_channel[team] = 0.0
	for id in 4:
		goals[id] = players[id].position
		_start[id] = goals[id]


## Estimate the channel of the next playable contact from the visible flight.
## A lift/clear gives the other team the attack even though we just struck it.
func _arrival(bird: Vector3, velocity: Vector3) -> Vector3:
	var path := Flight.State.new()
	path.reset(bird, velocity)
	var side := 1 if _receiving == 0 else -1
	for tick in ceili(Flight.MAX_SHOT_SECONDS * 30):
		_flight.advance(path, 1.0 / 30.0)
		if path.position.y <= 0.0:
			break
		if (
			path.position.z * side > 0.0
			and path.velocity.y <= 0
			and path.position.y <= _config.max_contact
		):
			break
	return path.position


func next_shot(
	players: Array[Footwork],
	hitter: int,
	assigned: int,
	bird: Vector3,
	velocity: Vector3,
	serving: bool
) -> void:
	_receiving = Seats.team_of(assigned)
	_serving = serving
	var team := Seats.team_of(hitter)
	var arrival := _arrival(bird, velocity)
	var stroke := players[hitter].stroke
	_deep = (
		stroke in [&"clear", &"lift"]
		or (arrival.y >= _config.smash_height and absf(arrival.z) >= _config.short_service)
	)
	var direction := _config.doubles_channel_shift * _shift[team]
	var lane := clampf(arrival.x / _config.aim_width, -1.0, 1.0)
	var source := clampf(bird.x / _config.aim_width, -1.0, 1.0)
	_channel[team] = lane * direction
	_channel[_receiving] = source * _config.doubles_channel_shift * _shift[_receiving]
	if _deep:
		front[_receiving] = Seats.partner_of(assigned)
		_channel[_receiving] = lane * _config.doubles_channel_shift * _shift[_receiving]
		_set_phase(team, Phase.DEFENDING)
		_set_phase(_receiving, Phase.ATTACKING)
	elif stroke == &"drive" and velocity.y >= -absf(velocity.z) * 0.12:
		_set_phase(team, Phase.NEUTRAL)
		_set_phase(_receiving, Phase.NEUTRAL)
	else:
		# A controlled block follows its hitter to the net. A backcourt
		# attacker instead needs the partner to cut off a straight block.
		var partner := players[Seats.partner_of(hitter)].position
		var block := stroke in [&"drop", &"net", &"block"] and bird.y <= _config.lift_height
		if (
			serving
			or absf(bird.z) <= _config.short_service
			or (block and absf(bird.z) <= absf(partner.z) + _config.doubles_rotation_gap)
		):
			front[team] = hitter
		elif absf(bird.z) > _config.half_length * 0.5:
			front[team] = Seats.partner_of(hitter)
		if front[team] != hitter:
			var pressure := 1.0 - smoothstep(0.6, 0.9, players[hitter].quality)
			_channel[team] = lerpf(lane, -source, pressure) * direction
		elif absf(partner.z) + _config.doubles_rotation_gap < absf(bird.z):
			front[team] = Seats.partner_of(hitter)
		_set_phase(team, Phase.ATTACKING)
		if serving:
			front[_receiving] = assigned
		_set_phase(_receiving, Phase.ATTACKING if serving else Phase.DEFENDING)
	if serving:
		phase[team] = Phase.SERVING
		phase[_receiving] = Phase.RECEIVING
	update(players, assigned, bird, 0.0)


func _set_phase(team: int, next: Phase) -> void:
	if target_phase[team] != next:
		target_phase[team] = next
		_elapsed[team] = 0.0
		for id in range(team, 4, 2):
			_start[id] = goals[id]
	if not _serving:
		phase[team] = next if _elapsed[team] >= _duration[team] else Phase.TRANSITION


## Hold roles through small crossings. A committed run across the court
## hands off responsibility, including when a human leaves their lane.
func update(players: Array[Footwork], assigned: int, bird: Vector3, dt: float) -> void:
	if _deep:
		front[_receiving] = Seats.partner_of(assigned)
	for team in 2:
		var wing := left[team]
		var net := front[team]
		var gap := _config.doubles_rotation_gap
		if players[wing].position.x - players[Seats.partner_of(wing)].position.x > gap:
			left[team] = Seats.partner_of(wing)
		if (
			not (_deep and team == _receiving)
			and (
				absf(players[net].position.z) - absf(players[Seats.partner_of(net)].position.z)
				> gap
			)
		):
			front[team] = Seats.partner_of(net)
		_elapsed[team] += dt
		if not _serving and _elapsed[team] >= _duration[team]:
			phase[team] = target_phase[team]
		var weight := (
			smoothstep(0.0, _duration[team], _elapsed[team]) if _duration[team] > 0.0 else 1.0
		)
		for id in range(team, 4, 2):
			var target := _cover(id, players[Seats.partner_of(id)].position, bird)
			goals[id] = _start[id].lerp(target, weight)


func _cover(id: int, partner: Vector3, bird: Vector3) -> Vector3:
	var team := Seats.team_of(id)
	var side := 1 if team == 0 else -1
	var wing := -1 if id == left[team] else 1
	var channel := _channel[team]
	var half := _config.doubles_half_width * 0.5
	var x := wing * half
	var depth := _config.half_length * 0.5
	match target_phase[team]:
		Phase.ATTACKING:
			if id == front[team]:
				x = channel
				depth = _config.short_service
			else:
				x = clampf(-partner.x * _shift[team], -half, half)
				depth = (_config.start_depth + _config.long_service) * 0.5
		Phase.DEFENDING:
			# Straight defender guards the tramline. The diagonal defender
			# shades towards centre and steps in for a possible drop.
			x += channel * 0.65
			depth = _config.start_depth - maxf(-wing * channel, 0.0) * 0.5
		Phase.NEUTRAL:
			x += (
				clampf(bird.x / _config.doubles_half_width, -1, 1)
				* _shift[team]
				* _config.service_stance
			)
	if target_phase[team] != Phase.ATTACKING:
		# Cover a partner pulled to the net or into the back corner.
		var displaced := clampf(absf(partner.z) - depth, -_config.reach, _config.reach)
		depth -= displaced * _shift[team] * 0.5
	return Vector3(x, 0, side * depth)


func role(id: int) -> String:
	var team := Seats.team_of(id)
	if target_phase[team] == Phase.ATTACKING:
		return "Front" if front[team] == id else "Rear"
	if target_phase[team] in [Phase.SERVING, Phase.RECEIVING]:
		if id != front[team]:
			return "Partner"
		return "Server" if target_phase[team] == Phase.SERVING else "Receiver"
	return "Left" if left[team] == id else "Right"


func sync_state() -> Array:
	return [
		phase,
		target_phase,
		front,
		left,
		goals,
		_start,
		_elapsed,
		_channel,
		_receiving,
		_deep,
		_serving
	]
