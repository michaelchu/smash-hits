extends RefCounted

const Strategy := preload("res://src/simulation/doubles_strategy.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Flight := preload("res://src/simulation/flight.gd")
const SETTINGS := preload("res://data/match.tres")

var _players: Array[Footwork] = []
var _flight := Flight.new(SETTINGS)


func run(check: Callable, _root: Window) -> bool:
	for id in 4:
		var side := 1 if id % 2 == 0 else -1
		var feet := Footwork.new(SETTINGS, side, SETTINGS.cpu_speed)
		feet.reset(Vector3(-1.5 if id < 2 else 1.5, 0, side * SETTINGS.start_depth))
		_players.append(feet)
	var strategy := Strategy.new(SETTINGS, 2)
	for team in 2:
		_serve(check, strategy, team)
		_rally(check, strategy, team)
	_rotate(check, strategy)
	return true


func _serve(check: Callable, strategy: Strategy, team: int) -> void:
	var server := team + 2
	var receiver := 1 - team
	var side := 1 if team == 0 else -1
	var point := Vector3(0.25, 1.03, side * 2.35)
	_players[server].position = point.slide(Vector3.UP)
	_players[server].stroke = &"serve"
	for path: Vector2 in [SETTINGS.short_serve, SETTINGS.serve]:
		strategy.reset(_players, server, receiver)
		check.call(
			strategy.role(server) == "Server" and strategy.role(receiver) == "Receiver",
			"Ready positions respect service order"
		)
		var velocity := _flight.launch(point, Vector3(-0.5, 0, -side * path.x), path.y)
		strategy.next_shot(_players, server, receiver, point, velocity, true)
		strategy.update(_players, receiver, point, 0.4)
		check.call(
			(
				strategy.phase[team] == Strategy.Phase.SERVING
				and strategy.phase[1 - team] == Strategy.Phase.RECEIVING
			),
			"Only service roles during the first flight"
		)
		if path == SETTINGS.short_serve:
			check.call(
				(
					strategy.role(server) == "Front"
					and strategy.role(receiver) == "Front"
					and strategy.role(server ^ 2) == "Rear"
				),
				"Short serve protects the net and the third shot"
			)
		else:
			check.call(
				(
					strategy.target_phase[team] == Strategy.Phase.DEFENDING
					and strategy.role(receiver) == "Rear"
				),
				"High service allows an overhead and requires defensive cover"
			)
	_players[server].position = Vector3(1.5, 0, side * SETTINGS.start_depth)


func _rally(check: Callable, strategy: Strategy, team: int) -> void:
	var side := 1 if team == 0 else -1
	var other := 1 - team
	var easy := Strategy.new(SETTINGS, 0)
	var point := Vector3(-2.25, 2.6, side * 4.1)
	var smash := _flight.launch(point, Vector3(-2.25, 0, -side * 5.9), 0.45)
	_players[team].stroke = &"smash"
	for planner: Strategy in [easy, strategy]:
		planner.reset(_players, team, other)
		planner.next_shot(_players, team, other, point, smash, false)
		planner.update(_players, other, point, 0.18)
	check.call(
		(
			strategy.phase[team] == Strategy.Phase.ATTACKING
			and easy.phase[team] == Strategy.Phase.TRANSITION
		),
		"Difficulty changes rotation speed"
	)
	easy.update(_players, other, point, 0.3)
	var front := team ^ 2
	check.call(
		strategy.goals[front].x < easy.goals[front].x and easy.goals[front].x < 0,
		"Front player follows a strong straight attack"
	)
	var straight := strategy.goals[other]
	var diagonal := strategy.goals[other ^ 2]
	check.call(
		(
			strategy.phase[other] == Strategy.Phase.DEFENDING
			and straight.x < -1.5
			and diagonal.x < 1.5
			and absf(diagonal.z) < absf(straight.z)
		),
		"Defenders shade towards the attacker, diagonal partner moves in"
	)
	_players[team].quality = 0.5
	strategy.next_shot(_players, team, other, point, smash, false)
	check.call(
		strategy.goals[front].x > 0, "Under pressure the net player protects a cross-court counter"
	)
	_players[team].quality = 1.0
	_players[other].stroke = &"lift"
	point = Vector3(-2.25, 0.8, -side * 1.7)
	var lift := _flight.launch(point, Vector3(2.25, 0, side * 5.95), 2.12)
	strategy.next_shot(_players, other, front, point, lift, false)
	strategy.update(_players, front, point, 0.5)
	check.call(
		(
			strategy.phase[other] == Strategy.Phase.DEFENDING
			and strategy.role(front) == "Rear"
			and strategy.goals[team].x > 0
		),
		"The lifting team defends and the player receiving the lift takes the rear"
	)
	strategy.update(_players, team, point, 0.01)
	check.call(strategy.role(team) == "Rear", "An interception reassigns partner coverage")
	_players[team].stroke = &"drive"
	strategy.next_shot(
		_players, team, other, Vector3(0, 1.6, side * 2), Vector3(0, 2, -side * 16), false
	)
	strategy.update(_players, other, Vector3.ZERO, 0.5)
	check.call(
		strategy.phase == [Strategy.Phase.NEUTRAL, Strategy.Phase.NEUTRAL],
		"Flat exchanges contest the middle"
	)


func _rotate(check: Callable, strategy: Strategy) -> void:
	strategy.reset(_players, 0, 1)
	_players[0].stroke = &"net"
	_players[0].position = Vector3(-0.2, 0, 1.0)
	strategy.next_shot(_players, 0, 1, Vector3(0, 1.4, 1), Vector3(0, 3, -4), false)
	strategy.update(_players, 1, Vector3.ZERO, 0.5)
	check.call(
		strategy.front[0] == 0 and strategy.goals[2].z > 4, "A short block secures front position"
	)
	_players[0].position = _players[2].position + Vector3(0.15, 0, 0.15)
	strategy.update(_players, 1, Vector3.ZERO, 0.1)
	check.call(
		strategy.front[0] == 0 and strategy.left[0] == 0, "Small crossings keep roles stable"
	)
	_players[0].position += Vector3(1, 0, 1)
	strategy.update(_players, 1, Vector3.ZERO, 0.1)
	check.call(
		strategy.front[0] == 2 and strategy.left[0] == 2 and strategy.goals[2].z < 2.5,
		"Partner takes the front after a committed human retreat"
	)
