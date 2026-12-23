extends RefCounted

const Frame := preload("res://src/presentation/match_frame.gd")
const METRIC := preload("res://src/simulation/match_stats.gd").Metric
const Match := preload("res://src/simulation/match.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Rules := preload("res://src/simulation/rules.gd")
const Config := preload("res://src/simulation/config.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	_services(check)
	_calls(check)
	_match(check)
	_statistics(check)
	return true


func _services(check: Callable) -> void:
	var config := Config.new()
	config.cpu_speed = 0.0
	for server in [0, 1]:
		for parity in [0, 1]:
			for action: StringName in [&"serve", &"drop"]:
				if server == Match.CPU and action == &"drop":
					continue
				for aim: float in [-1.0, 0.0, 1.0]:
					var game := Match.new(27, config)
					game.board.server = server
					game.score[server] = parity
					game.reset_point()
					var label := "side %d, score %d, %s, aim %d" % [server, parity, action, aim]
					check.call(
						(
							game.board.stance_in(game.human, Match.HUMAN, config)
							and game.board.stance_in(game.cpu, Match.CPU, config)
						),
						"Ready positions " + label
					)
					var target_sign := game.board.service_sign(1 - server)
					# Isolate the untouched flight from opponent interception.
					if server == Match.HUMAN:
						game.cpu.x = -target_sign * 3.2
					game.step(DT, Vector2.ZERO, aim, action)
					game.step(game.serve_remaining, Vector2.ZERO, 0, &"")
					check.call(game.serving and game.velocity.y > 0, "Upward service " + label)
					for tick in 250:
						game.step(DT, Vector2.ZERO, 0, &"")
						if game.waiting:
							break
					var short: bool = game.serve_short and not game.flicking()
					var path := config.short_serve if short else config.serve
					if game.flicking():
						path = config.flick_serve
					check.call(
						(
							game.outcome == Rules.Outcome.DOWN
							and game.server == server
							and game.score[server] == parity + 1
							and game.point_contact.x * target_sign > 0
							and absf(absf(game.point_contact.z) - path.x) < 0.001
						),
						"Legal serve " + label
					)

	var high := Match.new()
	high.bird.y = Rules.MAX_SERVE_HEIGHT - 0.02
	high.step(high.config.service_windup.x, Vector2.ZERO, 0, &"serve")
	check.call(
		high.waiting and high.outcome == Rules.Outcome.SERVICE and high.score == [0, 1],
		"The entire shuttle must be below the service limit"
	)


func _calls(check: Callable) -> void:
	for example: Array in [
		[2.59, -6.70, false, Rules.Outcome.DOWN],
		[2.591, -6.70, false, Rules.Outcome.OUT],
		[0, -6.701, false, Rules.Outcome.OUT],
		[-0.1, -1.979, true, Rules.Outcome.SERVICE],
		[0.03, -3.0, true, Rules.Outcome.SERVICE],
		[0.02, -1.98, true, Rules.Outcome.DOWN],
		[0.03, -1.0, false, Rules.Outcome.DOWN],
	]:
		var game := Match.new()
		game.waiting = false
		game.serving = example[2]
		game.bird = Vector3(example[0], 0.003, example[1])
		game.velocity = Vector3.DOWN
		game.step(DT, Vector2.ZERO, 0, &"")
		var winner := Match.HUMAN if example[3] == Rules.Outcome.DOWN else Match.CPU
		check.call(
			(
				game.waiting
				and game.outcome == example[3]
				and game.score[winner] == 1
				and game.server == winner
			),
			"Landing call at %s" % game.point_contact
		)


func _match(check: Callable) -> void:
	var config := Config.new()
	config.cpu_speed = 0.0
	var game := Match.new(27, config)
	var reliable := true
	# Real launches, net crossings and landings through an entire match.
	# Nobody hits the returns. Remove the stationary defender for each serve.
	for number in 2:
		for point in 21:
			game.cpu.x = -game.board.service_sign(Match.CPU) * 3.2
			game.step(DT, Vector2.ZERO, 0, &"serve")
			for tick in 360 + roundi(config.service_windup.x / DT):
				game.step(DT, Vector2.ZERO, 0, &"")
			reliable = reliable and game.score == [point + 1, 0] and game.waiting
		check.call(
			reliable and game.board.games == [number + 1, 0] and game.board.game_over,
			"One point per rally, game %d" % (number + 1)
		)
		check.call(
			game.stats.totals[METRIC.WINNERS].x == 21 * (number + 1), "Totals span changes of ends"
		)
		if number == 0:
			game.step(DT, Vector2.ZERO, 0, &"serve")
			check.call(
				(
					game.score == [0, 0]
					and game.board.ends_swapped
					and game.waiting
					and game.server == 0
				),
				"Next game uses winner's service on the opposite end"
			)
	check.call(
		game.board.winner == 0 and game.board.history == [Vector2i(21, 0), Vector2i(21, 0)],
		"Completed match keeps the score of both games"
	)
	game.step(DT, Vector2.ZERO, 0, &"drop")
	check.call(game.board.game_over and game.waiting, "Match score stays up through shot keys")
	game.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(
		game.board.winner == -1 and game.board.history.is_empty() and game.waiting,
		"Space sets up a rematch"
	)
	for mode in [Board.Format.FIFTEEN, Board.Format.QUICK, Board.Format.CLASSIC]:
		game.step(DT, Vector2.ZERO, 0, &"format")
		check.call(game.board.format == mode, "Format change before play")
	game.board.award(1)
	game.step(DT, Vector2.ZERO, 0, &"format")
	check.call(
		game.board.format == Board.Format.CLASSIC and game.score == [0, 1],
		"Mid-match format changes are ignored"
	)


func _statistics(check: Callable) -> void:
	var game := Match.new()
	game.waiting = false
	game.bird = Vector3(2.8, 0.003, -5)
	game.velocity = Vector3.DOWN
	game.step(DT, Vector2.ZERO, 0, &"")
	var frame := Frame.new()
	frame.capture(game, "")
	var stats := game.stats
	check.call(
		stats.totals[METRIC.UNFORCED].x == 1 and stats.totals[METRIC.WIDE].x == 1,
		"A wide error counts once for its striker"
	)
	stats.returned(1, true, true)
	stats.finish(Rules.Outcome.NET, 0, Vector3.ZERO, game.board, game.config, false)
	check.call(
		(
			stats.totals[METRIC.FORCED].y == 1
			and stats.totals[METRIC.NET].y == 1
			and stats.totals[METRIC.MISREAD].y == 1
		),
		"A forced net error and playing an out shuttle have independent counts"
	)
	stats.finish(Rules.Outcome.DOWN, 1, Vector3.ZERO, game.board, game.config, true)
	check.call(
		(
			stats.totals[METRIC.MISREAD].y == 2
			and stats.totals[METRIC.UNFORCED].y == 1
			and stats.totals[METRIC.WINNERS].x == 0
		),
		"Leaving an in shot counts as a judgment error"
	)
	check.call(frame.totals[METRIC.MISREAD] == Vector2i.ZERO, "Replay keeps its original totals")
	game.restart()
	check.call(
		game.stats.totals[METRIC.WIDE] == Vector2i.ZERO and not game.stats.pressured,
		"Match restart clears statistics"
	)
