extends RefCounted

const Match := preload("res://src/simulation/match.gd")
const Shots := preload("res://src/simulation/shots.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	var game := Match.new()
	var c := game.config
	var high := game.human + Vector3.UP * 2.5
	var low := Vector3(0, 0.8, 1.2)
	var feet := game.human_feet
	check.call(Shots.classify(&"clear", low, 0, c) == &"lift", "Low clear becomes a lift")
	check.call(Shots.classify(&"drop", low, 0, c) == &"net", "Low short touch becomes a net shot")
	check.call(
		Shots.classify(&"smash", Vector3(1, 2.2, 1), 0, c) == &"kill",
		"High shot near net becomes a kill"
	)
	var stationary := Shots.resolve(&"clear", 0.0, high, feet, c)
	feet.velocity = Vector3.RIGHT * c.human_speed
	var rushed := Shots.resolve(&"clear", 0.0, high, feet, c)
	check.call(
		(
			stationary.quality == 1
			and rushed.quality < stationary.quality
			and rushed.target_x > 0.0
			and rushed.path.x < stationary.path.x
		),
		"Momentum drags a running clear right and short"
	)
	feet.velocity = Vector3.ZERO
	var wide := Shots.resolve(&"clear", 0, high + Vector3.LEFT * c.reach, feet, c)
	check.call(wide.backhand and wide.quality < stationary.quality, "Wide return uses backhand")
	var late := Shots.resolve(&"smash", 0, Vector3(0, 2, 4.1), feet, c)
	check.call(late.quality < stationary.quality, "A low smash loses power")
	feet.energy = 0
	var tired := Shots.resolve(&"clear", 0, high, feet, c)
	check.call(
		tired.quality < stationary.quality and not feet.jump(), "Fatigue affects control and jump"
	)

	for action: StringName in [&"drive", &"slice"]:
		game.restart()
		game.receiver = Match.HUMAN
		game.waiting = false
		game.bird = game.human + Vector3.UP * 0.8
		game.step(DT, Vector2.ZERO, 0.0, action)
		check.call(game.receiver == Match.HUMAN, "%s rejects too-low contact" % action)
		game.bird = high
		game.step(DT, Vector2.ZERO, 0.0, action)
		check.call(
			game.receiver == Match.CPU and feet.stroke == action, "%s executes at height" % action
		)
		for i in 150:
			game.step(DT, Vector2.ZERO, 0.0, &"")
			if game.bird.z < 0.0 or game.waiting:
				break
		check.call(game.bird.z < 0.0 and not game.waiting, "%s can clear the tape" % action)
	return _jump(check, game)


func _jump(check: Callable, game: Match) -> bool:
	game.restart()
	game.waiting = false
	game.receiver = Match.HUMAN
	game.bird = game.human + Vector3.UP * 3.35
	game.velocity = Vector3.UP * 0.2
	var feet := game.human_feet
	game.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(feet.airborne() and not feet.jump(), "One jump per take-off")
	for tick in 35:
		game.step(DT, Vector2.RIGHT, 0, &"")
	check.call(
		absf(feet.jump_height - game.config.jump_height) < 0.001, "Jump follows a gravity-based arc"
	)
	check.call(absf(game.human.x - game.config.service_stance) < 0.0001, "Cannot steer in midair")
	check.call(
		game.bird.y > game.config.max_contact and game.reachable(game.human),
		"Jump opens a higher contact window"
	)
	game.step(DT, Vector2.ZERO, -1.0, &"smash")
	check.call(
		feet.stroke == &"jump_smash" and game.receiver == Match.CPU,
		"High interception produces a jump smash"
	)
	for i in 37:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		not feet.airborne() and feet.jump_height == 0 and feet.recovery > 0.0,
		"Landing requires a recovery step"
	)
	return true
