extends RefCounted

const Match := preload("res://src/simulation/match.gd")
const DT := 1.0 / 60.0


func run(check: Callable, _root: Window) -> bool:
	var game := Match.new(42)
	check.call(game.waiting and game.score == [0, 0], "New match awaits serve")
	game.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(not game.waiting and game.receiver == 1, "Human serves")
	# Quadratic-drag reference at t=0.5 s. See docs/physics.md.
	for tick in 29 + roundi(game.config.service_windup.x / DT):
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		game.bird.distance_to(Vector3(0.001432, 4.566901, -1.495423)) < 0.001,
		"Serve follows calibrated trajectory"
	)
	check.call(
		game.cpu.x < 0 and game.cpu.z < -game.config.start_depth - 0.2,
		"CPU moves back and reads the diagonal high serve"
	)
	var returned := false
	for tick in 300:
		game.step(DT, Vector2.ZERO, 0, &"")
		if not game.waiting and game.receiver == 0:
			returned = true
		if game.waiting:
			break
	check.call(returned, "CPU intercepts serve")
	check.call(game.score == [0, 1] and game.server == 1, "Miss hands serve to CPU")
	for tick in 70:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(game.waiting and game.score == [0, 1], "Score awarded once")
	game.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(not game.waiting and game.receiver == 0, "CPU serves")
	game.step(DT, Vector2.ZERO, 0, &"restart")
	check.call(game.score == [0, 0] and game.server == 0 and game.waiting, "Restart clears match")

	game.hit(0, 0, 5, 0.25)
	for tick in 20:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(game.score == [0, 1] and game.waiting, "Low shot loses point at net")

	for shot: StringName in [&"clear", &"drop", &"smash"]:
		game = Match.new()
		game.hit(1, 0, 5, 2)
		game.bird = game.human + Vector3.UP * 2.5
		game.step(DT, Vector2.ZERO, -1, shot)
		check.call(
			game.receiver == 1 and game.velocity.x < 0 and game.velocity.z < 0,
			"%s sends shuttle left and across" % shot
		)

	var a := Match.new(73)
	var b := Match.new(73)
	var identical := true
	for tick in 1000:
		var action: StringName = &"serve" if a.waiting else &""
		a.step(DT, Vector2.ONE, 0, action)
		b.step(DT, Vector2.ONE, 0, action)
		identical = identical and a.bird == b.bird and a.cpu == b.cpu and a.score == b.score
	check.call(identical, "Same seed and commands reproduce rallies")
	a.restart()
	a.step(DT, Vector2.ONE, 0, &"serve")
	for tick in 72 + roundi(a.config.service_windup.x / DT):
		a.step(DT, Vector2.ONE, 0, &"")
	check.call(a.human.is_equal_approx(Vector3(3.4, 0, 7.3)), "Movement stays bounded")
	return true
