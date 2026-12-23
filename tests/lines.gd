extends RefCounted

const Lockstep := preload("res://src/network/lockstep.gd")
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
	_boundaries(check)
	_repeatability(check)
	_human_override(check)
	_deflection(check)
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


func _boundaries(check: Callable) -> void:
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		var game := Game.new(27, null, Game.Board.Format.QUICK, 1, 0, kind)
		var c := game.config
		var width := c.doubles_half_width if kind == Game.Kind.DOUBLES else c.half_width
		var back := c.long_service if kind == Game.Kind.DOUBLES else c.half_length
		for team in 2:
			game.board.restart(1 - team)
			var side := 1 - 2 * team
			for x: float in [-width, width]:
				var corner := Vector3(x, 0, side * c.half_length)
				check.call(
					(
						Game.Rules.court_landing(corner, team, game.board, false, c)
						== Game.Rules.Outcome.DOWN
					),
					"Baseline and sideline corner is in"
				)
			var sign_x := game.board.service_sign(team)
			for depth: float in [c.short_service, back]:
				var line := Vector3(sign_x * width, 0, side * depth)
				check.call(
					(
						Game.Rules.court_landing(line, team, game.board, true, c)
						== Game.Rules.Outcome.DOWN
					),
					"Service line intersection is in"
				)


func _repeatability(check: Callable) -> void:
	for kind in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		var whole := Game.new(7, null, Game.Board.Format.QUICK, 1, 0, kind)
		var split := Game.new(7, null, Game.Board.Format.QUICK, 1, 0, kind)
		for game: Game in [whole, split]:
			game.human = Vector3(0, 0, 3.5)
			game.bird = Vector3(0, 2.5, -4)
			game.hit(1, 0, 5.6, 1.45)
		var pressed := false
		for tick in 240:
			var action := &""
			if not pressed and whole.reachable(whole.human):
				pressed = true
				action = &"clear"
			whole.step(2 * Game.MAX_INTERVAL, Vector2.ZERO, 1, action)
			split.step(Game.MAX_INTERVAL, Vector2.ZERO, 1, action)
			split.step(Game.MAX_INTERVAL, Vector2.ZERO, 1, &"")
			if whole.waiting:
				break
		check.call(
			(
				pressed
				and whole.strokes >= 2
				and Lockstep._state_tag(whole) == Lockstep._state_tag(split)
			),
			"Seeded return, line read and score agree at 60 and 120 Hz"
		)
		split.stats.totals[Game.Stats.Metric.LONG].x += 1
		check.call(
			Lockstep._state_tag(whole) != Lockstep._state_tag(split),
			"Lockstep detects different match totals"
		)


func _human_override(check: Callable) -> void:
	var game := Game.new(42, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.DOUBLES)
	game.human = Vector3(2.7, 0, 4.5)
	game.bird = Vector3(0, 2.5, -4)
	game.hit(1, 3.6, 5.6, 1.45)
	check.call(game.lineup.leaving, "CPU partner leaves a clear fault")
	for tick in 180:
		game.step(
			Game.MAX_INTERVAL, Vector2.ZERO, 0, &"clear" if game.reachable(game.human) else &""
		)
		if game.strokes > 1:
			break
	check.call(
		game.hitter == 0 and game.stats.totals[Game.Stats.Metric.MISREAD] == Vector2i.ZERO,
		"A deliberate human interception is legal and never counted as an AI mistake"
	)


func _deflection(check: Callable) -> void:
	var game := Game.new(27)
	game.bird = Vector3(0, 2.5, 4)
	game.hit(0, 0, 7.6, 1.5)
	check.call(game.lineup.leaving, "A projected long shot starts with a leave")
	# Substitute a grazing crossing to exercise the live replan after the cord.
	game.bird = Vector3(0, 1.53, 0.05)
	game.velocity = Vector3(0, 0, -12)
	game.step(Game.MAX_INTERVAL, Vector2.ZERO, 0, &"")
	check.call(
		game.clipped_tape and not game.lineup.leaving and game.lineup.target.landing.z < 0,
		"An in-bound deflection replaces a stale leave"
	)
