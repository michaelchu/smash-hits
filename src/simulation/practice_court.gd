extends RefCounted

## One dedicated singles match. Stop at each boundary so the coach can inspect
## the actual landing before reset, even when one caller step spans many feeds.
enum Event { NONE, LANDED, READY }
const Game := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")


class Feed:
	var x: float
	var depth: float
	var duration: float

	func _init(lateral: float, distance: float, seconds: float) -> void:
		x = lateral
		depth = distance
		duration = seconds


var event := Event.NONE
var last_position: Vector3
var _game: Game


func _init(game: Game) -> void:
	assert(game.kind == Game.Kind.SINGLES)
	_game = game
	_game.cpu_enabled = false
	_game.practice = true


func prepare_feed(carry_position: bool, restart_set := false) -> void:
	var config := _game.config
	if restart_set:
		_game.lineup.restart()
	_game.board.restart(Game.CPU)
	_game.reset_point()
	_game.human = (
		last_position if carry_position and not restart_set else Vector3(0, 0, config.start_depth)
	)
	_game.cpu = Vector3(-config.serve_offset.x, 0, -config.start_depth)
	_game.bird = _game.cpu + config.serve_offset * Vector3(1, 1, -1)
	event = Event.NONE


func launch_feed(feed: Feed) -> void:
	_game.hit(Game.CPU, feed.x, feed.depth, feed.duration, &"lift")


## Consume the edge once on the coach's private command copy.
func advance(seconds: float, command: Command) -> float:
	event = Event.NONE
	while seconds > Game.TIME_EPSILON:
		var interval := minf(seconds, Game.MAX_INTERVAL)
		var resting := _game.waiting
		last_position = _game.human
		_game.step(
			interval, command.movement, command.aim, command.action, command.sprint, command.fine
		)
		command.action = Command.continued_action(command.action)
		seconds -= interval
		if not resting and _game.waiting:
			event = Event.LANDED
			break
		if resting and _game.pause == 0:
			event = Event.READY
			break
	return seconds
