extends RefCounted

const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Match := preload("res://src/simulation/match.gd")


func run(check: Callable, _root: Window) -> bool:
	var c := Config.new()
	var flight := Flight.new(c)
	var state := Flight.State.new()
	var terminal := sqrt(c.gravity * c.aerodynamic_length)
	state.reset(Vector3.ZERO, Vector3.ZERO)
	flight.advance(state, 2.0)
	var t := 2.0 * terminal / c.aerodynamic_length
	check.call(absf(state.velocity.y + terminal * tanh(t)) < 0.0001, "Vertical drop velocity")
	check.call(
		absf(state.position.y + c.aerodynamic_length * log(cosh(t))) < 0.0001,
		"Vertical drop distance"
	)
	flight.advance(state, 5.0)
	check.call(absf(state.velocity.y + 6.7179) < 0.001, "Terminal speed in still air")
	check.call(
		flight.acceleration(Vector3(30, 40, 0)).is_equal_approx(
			Vector3.DOWN * c.gravity - Vector3(30, 40, 0) * (50.0 / 4.6)
		),
		"Drag uses full speed"
	)

	# Cohen et al., Fig. 10 initial conditions. Coordinates are independent
	# numerical reference solutions of the model, not experimental samples.
	for case: Vector4 in [
		Vector4(37.6, 38, 5.999660, 3.878777), Vector4(32.3, 12, 6.808025, 0.631749)
	]:
		var angle := deg_to_rad(case.y)
		var initial := Vector3(cos(angle), sin(angle), 0) * case.x
		for hz: int in [60, 120]:
			state.reset(Vector3.ZERO, initial)
			for tick in hz / 2:
				flight.advance(state, 1.0 / hz)
			check.call(
				state.position.distance_to(Vector3(case.z, case.w, 0)) < 0.0002,
				"Reference flight at %.1f m/s, %d Hz" % [case.x, hz]
			)

	# A level smash without gravity loses half its speed after L * log(2).
	c.gravity = 0.0
	state.reset(Vector3.ZERO, Vector3.RIGHT * 100.0)
	flight.advance(state, c.aerodynamic_length / 100.0)
	check.call(
		(
			absf(state.position.x - c.aerodynamic_length * log(2.0)) < 0.0001
			and absf(state.velocity.x - 50.0) < 0.001
		),
		"Analytic drag-only half speed"
	)
	c.gravity = 9.81
	var mirror := Vector3(-1, 1, -1)
	for length: float in [3.5, 4.6, 6.0]:
		c.aerodynamic_length = length
		var origin := Vector3(2.2, 2.7, 5.9)
		var target := Vector3(-2.2, 0.0, -5.8)
		var velocity := flight.launch(origin, target, 1.75)
		state.reset(origin, velocity)
		for tick in 210:
			flight.advance(state, 1.0 / 120.0)
		check.call(
			state.position.distance_to(target) < 0.001, "Crosscourt solve at L=%.1f" % length
		)
		check.call(
			flight.launch(origin * mirror, target * mirror, 1.75).is_equal_approx(
				velocity * mirror
			),
			"Mirrored launch at L=%.1f" % length
		)
	for duration: float in [0.0, NAN, 1850.0]:
		check.call(
			flight.launch(Vector3.UP, Vector3.ZERO, duration) == Vector3.ZERO,
			"Invalid shot duration fails safely"
		)

	# Expected values are apex, crossing height, floor depth and duration.
	for rate: int in [60, 120]:
		if not _trajectory(check, rate, &"serve", Vector4(4.69277, 3.87204, 5.6, 1.85)):
			return false
		if not _trajectory(check, rate, &"clear", Vector4(6.1047, 5.5830, 6.25, 2.05)):
			return false
		if not _trajectory(check, rate, &"drop", Vector4(2.5793, 1.7179, 1.65, 1.0)):
			return false
		if not _trajectory(check, rate, &"smash", Vector4(2.5, 1.7138, 5.9, 0.59512)):
			return false
	return true


func _trajectory(check: Callable, hz: int, action: StringName, expected: Vector4) -> bool:
	var settings := Config.new()
	settings.cpu_speed = 0.0
	var game := Match.new(27, settings)
	# Take the defender out of reach so we can measure the entire shot.
	game.cpu.x = 3.3
	if action != &"serve":
		game.waiting = false
		game.receiver = Match.HUMAN
		game.human = Vector3(0, 0, 5.5)
		game.bird = game.human + Vector3.UP * 2.5
	var label := "%s at %d Hz" % [action, hz]
	var apex := game.bird.y
	var net := -1.0
	var ticks := 0
	while not game.waiting or ticks == 0:
		var previous := game.bird
		game.step(1.0 / hz, Vector2.ZERO, 0.0, action if ticks == 0 else &"")
		apex = maxf(apex, game.bird.y)
		if previous.z > 0.0 and game.bird.z <= 0.0:
			net = previous.lerp(game.bird, previous.z / (previous.z - game.bird.z)).y
		ticks += 1
		if ticks > hz * 3:
			break
	check.call(absf(apex - expected.x) < 0.002, label + " apex")
	check.call(absf(net - expected.y) < 0.002, label + " crossing")
	var x := -0.9 if action == &"serve" else 0.0
	check.call(
		game.score == [1, 0] and game.point_contact.distance_to(Vector3(x, 0, -expected.z)) < 0.001,
		label + " touchdown"
	)
	var preparation := settings.service_windup.x if action == &"serve" else 0.0
	check.call(
		absf(float(ticks) / hz - preparation - expected.w) <= 1.0 / hz + 0.0001, label + " duration"
	)
	return true
