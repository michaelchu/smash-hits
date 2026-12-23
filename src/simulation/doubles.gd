extends "res://src/simulation/scoreboard.gd"

const Seats := preload("res://src/simulation/seats.gd")

## Score and server use team IDs. Each team owns two players, team and
## team + 2. Store only who occupies its right service court between rallies.
var _right: Array[int] = [0, 1]


func restart(first_server := 0) -> void:
	super.restart(first_server)
	_right = [0, 1]


func next_game() -> bool:
	if not super.next_game():
		return false
	_right = [0, 1]
	return true


## At 0–0 either player on each side may start on the right.
func set_openers(near_id: int, far_id: int) -> bool:
	if game_over or score[0] != 0 or score[1] != 0:
		return false
	if near_id not in [0, 2] or far_id not in [1, 3]:
		return false
	_right = [near_id, far_id]
	return true


func award(side: int) -> bool:
	var held_serve := side == server
	if not super.award(side):
		return false
	# Only the serving pair changes courts on winning a rally. Switching
	# courts and score parity together keeps the same individual serving.
	if held_serve:
		_right[side] = Seats.partner_of(_right[side])
	return true


func server_id() -> int:
	return _diagonal(server)


func receiver_id() -> int:
	return _diagonal(Seats.opponent_of(server))


func _diagonal(team: int) -> int:
	return _right[team] if score[server] % 2 == 0 else Seats.partner_of(_right[team])


## The serving pair's score determines the diagonal. Partners stand back
## and off the service path, leaving the other player a clear view.
func start_position(id: int, config: Config) -> Vector3:
	var team := Seats.team_of(id)
	var side := 1 if team == 0 else -1
	var x := config.doubles_half_width * 0.5
	var depth := (config.start_depth + config.long_service) * 0.5
	if id != _diagonal(team):
		x = -x
	elif team == server:
		x = config.service_stance
		depth = config.short_service + config.service_stance
	else:
		x = (x + config.service_stance) * 0.5
		depth = (config.short_service + config.start_depth) * 0.5
	return Vector3(x * service_sign(team), 0.0, side * depth)


func service_in(point: Vector3, config: Config) -> bool:
	var receiver := Seats.opponent_of(server)
	return (
		doubles_in(point, receiver, config)
		and absf(point.z) >= config.short_service - LINE_EPSILON
		and absf(point.z) <= config.long_service + LINE_EPSILON
		and point.x * service_sign(receiver) >= -LINE_WIDTH / 2.0 - LINE_EPSILON
	)


## Only the server's and designated receiver's feet must be in the box.
func stance_in(point: Vector3, side: int, config: Config) -> bool:
	var x := point.x * service_sign(side)
	var depth := absf(point.z)
	return (
		doubles_in(point, side, config)
		and x > LINE_WIDTH / 2.0 + LINE_EPSILON
		and x < config.doubles_half_width - LINE_WIDTH - LINE_EPSILON
		and depth > config.short_service + LINE_WIDTH + LINE_EPSILON
		and depth < config.long_service - LINE_WIDTH - LINE_EPSILON
	)


func landing_in(point: Vector3, receiver: int, config: Config) -> bool:
	return doubles_in(point, receiver, config)


static func doubles_in(point: Vector3, receiver: int, config: Config) -> bool:
	var depth := point.z if receiver == 0 else -point.z
	return (
		depth > 0.0
		and depth <= config.half_length + LINE_EPSILON
		and absf(point.x) <= config.doubles_half_width + LINE_EPSILON
	)
