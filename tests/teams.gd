extends RefCounted

const Seats := preload("res://src/simulation/seats.gd")
const Match := preload("res://src/simulation/match.gd")
const Report := preload("res://tools/rally_report.gd")
const Rules := preload("res://src/simulation/rules.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	for seat in 4:
		var partner := Seats.partner_of(seat)
		check.call(
			(
				Seats.team_of(seat) == [0, 1, 0, 1][seat]
				and partner == [2, 3, 0, 1][seat]
				and Seats.partner_of(partner) == seat
			),
			"Seat order and partner mapping"
		)
	for level in 3:
		var pair := (
			Match.new(11, null, Match.Board.Format.QUICK, level, 0, Match.Kind.DOUBLES).lineup
		)
		check.call(
			(
				pair.controllers[1].difficulty == level
				and pair.controllers[3].difficulty == level
				and pair.controllers[2].difficulty == Match.Tactics.Difficulty.NORMAL
			),
			"Only opponents change skill on tier %d" % level
		)
	_mixed(check)
	_coordination(check)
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
			and game.lineup.assigned == replay.lineup.assigned
		)
		for id in 4:
			var pos := game.lineup.players[id].position
			same = same and pos == replay.lineup.players[id].position
			same = same and game.lineup.cover_target(id) == replay.lineup.cover_target(id)
			same = same and game.lineup.role_name(id) == replay.lineup.role_name(id)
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


func _coordination(check: Callable) -> void:
	var game := _game()
	var ally := game.lineup.players[2]
	game.human = Vector3(-1.5, 0, 5.6)
	ally.position = Vector3(1.5, 0, 4.2)
	game.bird = Vector3(0, 1.1, -2)
	game.hit(1, -1.5, 6.25, 2.05, &"lift")
	check.call(game.lineup.assigned == 0, "Human owns a lift into their rear corner")
	# Hold the runner off the shuttle and leave the rear to the partner.
	game.human = Vector3(2.5, 0, 1.2)
	ally.position = Vector3(-1.5, 0, 5.6)
	game.step(0.1, Vector2.ZERO, 0, &"")
	check.call(game.lineup.assigned == 0, "The partner waits for a visible commitment")
	game.step(0.2, Vector2.ZERO, 0, &"")
	check.call(
		game.lineup.assigned == 2 and game.lineup.role_name(0) == "Front",
		"Partner takes over an abandoned rear corner"
	)
	for tick in 240:
		game.step(DT, Vector2.ZERO, 0, &"")
		if game.waiting or game.hitter == 2:
			break
	check.call(game.hitter == 2 and game.receiver == 1, "Covering player returns the lift")

	game.restart()
	game.human = Vector3(0, 0, 2.05)
	ally.position = Vector3(0.9, 0, 1.8)
	game.bird = Vector3(0, 1.65, -1.5)
	game.hit(1, 0, 1.6, 1.0, &"drop")
	game.lineup.assigned = 2
	game.bird = Vector3(0, 1.5, 0.45)
	game.velocity = Vector3(0, -1, 3.5)
	ally.prepare(&"clear", 0, game.bird, Vector2.ZERO)
	game.step(DT, Vector2.ZERO, 0, &"hit")
	check.call(
		game.lineup.assigned == 0 and ally.swing == &"" and game.hitter == 1,
		"A reachable queued tap calls the partner off before contact"
	)
	game.step(0.15, Vector2.ZERO, 0, &"")
	check.call(game.hitter == 0, "The committed human interception still has to connect")


func _game() -> Match:
	return Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES)


func _mixed(check: Callable) -> void:
	for pairing in [Match.Lineup.Pair.MIXED_MAN, Match.Lineup.Pair.MIXED_WOMAN]:
		var game := Match.new(11, null, Match.Board.Format.QUICK, 1, 0, Match.Kind.DOUBLES, pairing)
		var lineup := game.lineup
		for team in 2:
			var side := 1 if team == 0 else -1
			var front := 1 if team == 1 else (0 if pairing == Match.Lineup.Pair.MIXED_WOMAN else 2)
			var hitter := 1 - team
			var bird := Vector3(0, 1.5, side * 2.0)
			var velocity := Vector3(0, -1, side * 2)
			lineup.players[team].position = Vector3(-0.6, 0, side * 2)
			lineup.players[team + 2].position = Vector3(0.6, 0, side * 2)
			for stroke: StringName in [&"drop", &"clear"]:
				lineup.players[hitter].stroke = stroke
				lineup.next_shot(team, bird, velocity, game.board, false, hitter)
				check.call(
					lineup.assigned == (front if stroke == &"drop" else front ^ 2),
					"Mixed pair breaks a coverage tie on a %s" % stroke
				)
			lineup.players[front].position.z = side * 6.0
			lineup.players[hitter].stroke = &"net"
			lineup.next_shot(team, bird, velocity, game.board, false, hitter)
			check.call(lineup.assigned == front ^ 2, "A closer partner can cover the net")
