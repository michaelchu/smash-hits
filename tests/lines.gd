extends RefCounted

const Game := preload("res://src/simulation/match.gd")


func run(check: Callable, _root: Window) -> bool:
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		var game := Game.new(11, null, Game.Board.Format.CLASSIC, 1, 0, kind)
		var width := (
			game.config.half_width if kind == Game.Kind.SINGLES else game.config.doubles_half_width
		)
		for side in [-1, 1]:
			for depth: float in [5.6, 7.4]:
				game.restart()
				game.cpu = Vector3(side * 2.2, 0, -4.5)
				game.bird = Vector3(0, 2.5, 4)
				game.hit(0, side * (width + 0.6 if depth < 6 else 1.0), depth, 1.45)
				game.step(1.6, Vector2.ZERO, 0, &"")
				check.call(
					(
						game.strokes == 1
						and game.outcome == Game.Rules.Outcome.OUT
						and game.score[1] == 1
					),
					"CPU leaves wide and long clears on either side in mode %s" % kind
				)
		game.restart()
		game.cpu = Vector3(2.2, 0, -4.5)
		game.bird = Vector3(0, 2.5, 4)
		game.hit(0, 2.8, 5.6, 1.45)
		check.call(
			game.lineup.leaving == (kind == Game.Kind.SINGLES), "Alley uses the correct court width"
		)
		game.step(1.5, Vector2.ZERO, 0, &"")
		check.call(
			(game.strokes > 1) == (kind == Game.Kind.DOUBLES),
			"Only doubles returns the alley clear"
		)
		game.restart()
		game.bird = Vector3(0, 1, 4)
		game.hit(0, -game.board.service_sign(1) * 1.5, 4.5, 1.5, &"serve")
		check.call(game.lineup.leaving, "Leave a serve to the wrong box")
	_uncertainty(check)
	return true


func _uncertainty(check: Callable) -> void:
	var close := 0
	var played_out := 0
	for i in 40:
		var game := Game.new(i)
		var sample := game.lineup.sample(game.board, 1, 1, &"line")
		check.call(
			(
				sample == game.lineup.sample(game.board, 1, 1, &"line")
				and sample.abs().x <= 1
				and sample.abs().y <= 1
			),
			"Bounded, stable read per stroke"
		)
		for delta: float in [-0.01, 0.01]:
			game.restart()
			game.bird = Vector3(0, 2.5, 4)
			game.hit(0, game.config.half_width + delta, 5.6, 1.45)
			if delta < 0:
				close += int(game.lineup.leaving)
			else:
				played_out += int(not game.lineup.leaving)
	check.call(
		close > 0 and close < 40 and played_out > 0 and played_out < 40,
		"Close calls can be misread both ways"
	)
