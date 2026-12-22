extends RefCounted

const Match := preload("res://src/simulation/match.gd")
const Report := preload("res://tools/rally_report.gd")
const Rules := preload("res://src/simulation/rules.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	var game := _game()
	check.call(
		game.lineup.players.size() == 4 and game.server_id == 0 and game.lineup.assigned == 1,
		"Serve opens from the correct doubles diagonal"
	)
	game.board.award(1)
	game.reset_point()
	check.call(
		(
			game.server_id == 3
			and game.lineup.assigned == 2
			and game.bird.distance_to(game.lineup.players[3].position) < 1.4
		),
		"After a service change the other pair's partner serves to ours"
	)
	game.hit(3, -1.2, 4.5, 1.4, &"serve")
	game.bird = game.human + Vector3.UP * 1.5
	game.step(DT, Vector2.ZERO, 0, &"clear")
	check.call(
		game.outcome == Rules.Outcome.RECEIVER_FAULT and game.score == [0, 2],
		"Taking a serve meant for a partner loses the rally"
	)
	game.restart()
	game.hit(1, 0, 4.8, 1.5)
	game.lineup.assigned = 2
	game.bird = game.human + Vector3.UP * 1.5
	game.step(DT, Vector2.ZERO, 0, &"clear")
	check.call(
		game.hitter == 0 and game.receiver == 1 and game.strokes == 2,
		"Either player can intercept a non-serve"
	)
	game.restart()
	var replay := _game()
	var bot := Report.Player.new()
	var returns := PackedInt32Array([0, 0, 0, 0])
	var closest := 12.0
	var same := true
	for tick in 24000:
		var action := bot.command(game)
		if game.serving and game.lineup.assigned == 2:
			action = &""
		var before := game.strokes
		game.step(DT * 2, bot.move, bot.aim, action, bot.sprint)
		replay.step(DT, bot.move, bot.aim, action, bot.sprint)
		replay.step(DT, bot.move, bot.aim, &"", bot.sprint)
		same = (
			same
			and replay.bird == game.bird
			and replay.score == game.score
			and game.hitter == replay.hitter
		)
		for id in 4:
			var pos := game.lineup.players[id].position
			same = same and pos == replay.lineup.players[id].position
			if id < 2:
				closest = minf(closest, pos.distance_to(game.lineup.players[id + 2].position))
		if game.strokes > before and game.strokes > 1:
			returns[game.hitter] += 1
		if game.board.winner >= 0:
			break
	check.call(
		game.board.winner >= 0 and game.board.history.size() == 1, "Full Quick doubles match"
	)
	check.call(0 not in returns, "All four players make returns")
	check.call(closest >= game.config.teammate_spacing - 0.0001, "Doubles players maintain spacing")
	check.call(same, "Four athletes, scores and flights agree at 60 and 120 Hz")
	return true


func _game() -> Match:
	return Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)
