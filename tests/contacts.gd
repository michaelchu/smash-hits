extends RefCounted

const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Match := preload("res://src/simulation/match.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Rules := preload("res://src/simulation/rules.gd")


func run(check: Callable, _root: Window) -> bool:
	var config := Config.new()
	check.call(
		(
			is_equal_approx(config.tape_height(0), 1.524)
			and is_equal_approx(config.tape_height(-3.05), 1.55)
			and is_equal_approx(config.tape_height(3.05), 1.55)
		),
		"Net rises towards both posts"
	)
	var trace := Contacts.new(Flight.new(config))
	var duration := trace.trace(Vector3(0, 0.02, 0.1), Vector3(0, -10, -10), 0.02)
	check.call(
		(
			trace.surface == Contacts.Surface.FLOOR
			and trace.end.position.z > 0.0
			and trace.end.position.y == 0.0
			and duration < 0.003
		),
		"Floor before net within one step"
	)
	trace.trace(Vector3(0, 0.1, 0.02), Vector3(0, -10, -10), 0.02)
	check.call(
		(
			trace.surface == Contacts.Surface.NET_PLANE
			and trace.end.position.y > 0.0
			and trace.end.position.z == 0.0
		),
		"Net before floor within one step"
	)

	for side: int in [-1, 1]:
		var fault := _cross(side, 0.0, 1.51)
		var receiver := Match.CPU if side == 1 else Match.HUMAN
		check.call(
			(
				fault.outcome == Rules.Outcome.NET
				and fault.score[receiver] == 1
				and fault.point_contact.z == 0.0
			),
			"Fast low crossing stopped on side %d" % side
		)
		for tick in 118:
			fault.step(1.0 / 120.0, Vector2.ZERO, 0.0, &"clear")
		check.call(
			(
				fault.landing.settled
				and fault.bird.y == 0.0
				and fault.bird.z * side > 0.0
				and fault.score[receiver] == 1
			),
			"Dead shuttle falls back without a second point from side %d" % side
		)
		check.call(
			not _cross(side, 3.5, 1.0).waiting, "No invisible mesh beyond post on side %d" % side
		)
		var clean := _cross(side, 0.0, 1.54)
		var clipped := _cross(side, 0.0, 1.53)
		check.call(
			not clean.waiting and not clean.clipped_tape and clean.bird.z * side < 0.0,
			"Fast crossing clears centre from side %d" % side
		)
		check.call(
			(
				not clipped.waiting
				and clipped.clipped_tape
				and clipped.bird.z * side < 0.0
				and clipped.velocity.length() < clean.velocity.length()
			),
			"Cord slows shot from side %d" % side
		)
		for tick in 120:
			clipped.step(1.0 / 120.0, Vector2.ZERO, 0, &"")
			if clipped.waiting:
				break
		check.call(
			(
				clipped.outcome == Rules.Outcome.OUT
				and clipped.score[receiver] == 1
				and absf(clipped.point_contact.z) > config.half_length
			),
			"Clip stays live and is called out after landing long from side %d" % side
		)
		check.call(
			_cross(side, 2.5, 1.54).outcome == Rules.Outcome.NET,
			"Same height fails near post from side %d" % side
		)
		check.call(
			Rules.landing(side, receiver) == Rules.Outcome.SHORT,
			"Landing on striker's side loses the point"
		)

	_landing(check)
	# Isolate exact thresholds from gravitational drop.
	config.gravity = 0.0
	for x: float in [0.0, 1.5, -2.2]:
		trace.trace(Vector3(x, config.tape_height(x), 0.1), Vector3.FORWARD * 60, 0.01)
		check.call(trace.clearance() == 0.0, "Cork centre level at x=%.1f" % x)
		var y := config.tape_height(x) + config.cork_radius
		trace.trace(Vector3(x, y, 0.1), Vector3.FORWARD * 60, 0.01)
		check.call(trace.clearance() == config.cork_radius, "Lower edge clears at x=%.1f" % x)
	return _rackets(check)


func _landing(check: Callable) -> void:
	var resting := Vector3.ZERO
	for hz: int in [60, 120]:
		var game := Match.new()
		game.waiting = false
		game.receiver = Match.CPU
		game.bird = Vector3(2.56, 0.01, -4)
		game.velocity = Vector3(5, -7, -1)
		var dt := 1.0 / hz
		game.step(dt, Vector2.ZERO, 0, &"")
		var first := game.point_contact
		check.call(
			first.y == 0 and game.velocity.y > 0 and game.bird.y > 0,
			"The remainder of the landing tick starts the bounce"
		)
		var peak := game.bird.y
		var sliding := false
		var above := true
		for tick in int(0.8 * hz):
			game.step(dt, Vector2.ZERO, 0, &"serve")
			peak = maxf(peak, game.bird.y)
			above = above and game.bird.y >= 0
			sliding = sliding or (game.bird.y == 0 and game.velocity.x > 0)
		check.call(
			above and peak > 0.05 and peak < 0.12 and sliding, "Damped hop and skid at %d Hz" % hz
		)
		check.call(
			game.landing.settled and game.velocity == Vector3.ZERO and game.landing.skirt.y < 0.3,
			"Feathers settle on their side"
		)
		check.call(
			(
				first == game.point_contact
				and first.x < game.config.half_width
				and game.bird.x > game.config.half_width
				and game.score == [1, 0]
				and game.outcome == Rules.Outcome.DOWN
			),
			"A skid out of bounds cannot change the first call"
		)
		if hz == 120:
			check.call(
				resting.is_equal_approx(game.bird), "Identical final position at both tick rates"
			)
		resting = game.bird
		game.step(dt, Vector2.ZERO, 0, &"")
		check.call(game.bird == resting, "No creeping at rest")
		game.restart()
		check.call(
			not game.landing and game.velocity == Vector3.ZERO and game.bird.y > 0,
			"Restart clears the landing"
		)
	var soft := Match.Landing.new(Config.new(), Vector3.ZERO, Vector3(0.5, -0.4, 0))
	check.call(soft.velocity.y == 0.0 and soft.velocity.x > 0, "Soft contacts slide without jitter")


func _cross(side: int, x: float, y: float) -> Match:
	var settings := Config.new()
	settings.cpu_speed = 0.0
	var game := Match.new(27, settings)
	game.waiting = false
	game.receiver = Match.CPU if side == 1 else Match.HUMAN
	game.cpu.x = 3.3
	game.bird = Vector3(x, y, side * 0.25)
	game.velocity = Vector3(0, 0, -side * 90.0)
	game.step(1.0 / 120.0, Vector2.ZERO, 0.0, &"")
	return game


func _rackets(check: Callable) -> bool:
	var body := Vector3(0, 0, 2)
	var start := Vector3(-2, 1, 2)
	var finish := Vector3(2, 1, 2)
	var fraction := Movement.contact_fraction(body, body, start, finish, 1.0, 0.25, 2.95)
	check.call(is_equal_approx(fraction, 0.25), "Swept contact with both endpoints out of reach")
	check.call(
		Movement.contact_fraction(body, Vector3(1, 0, 2), finish, finish, 1.35, 0.25, 2.95) > 0.6,
		"Player crosses into reach during swing"
	)
	check.call(
		(
			Movement.contact_fraction(
				body, body, Vector3(-2, 2, 2), Vector3(2, 5, 2), 1.0, 0.25, 2.5
			)
			< 0.0
		),
		"Height and radius must overlap at the same instant"
	)
	check.call(
		(
			Movement.contact_fraction(
				body, body, Vector3(1.35, 1, 1), Vector3(1.35, 1, 3), 1.35, 0.25, 2.95
			)
			>= 0.0
		),
		"Tangent at configured reach"
	)
	check.call(
		Movement.reachable(body, Vector3(0, 2.65, 2), Config.new()),
		"Configured contact ceiling is inclusive"
	)
	check.call(
		not Movement.reachable(body, Vector3(1.2, 2.6, 2), Config.new()),
		"Full overhead and lateral extension cannot be combined"
	)
	check.call(
		not Movement.reachable(Vector3(0, 0, 0.4), Vector3(0, 2, -0.25), Config.new()),
		"Cannot hit through the net"
	)

	# The swept interval near a tangent lasts less than one physics tick.
	var game := Match.new()
	game.waiting = false
	game.receiver = Match.HUMAN
	game.human = body
	game.bird = Vector3(-0.30, 1.2, 3.34)
	game.velocity = Vector3(85, -1, 0)
	game.step(1.0 / 120, Vector2.ZERO, 0, &"clear")
	check.call(
		game.receiver == Match.CPU and game.velocity.z < 0.0,
		"Human intercepts a fast passing shot between frames"
	)
	game.restart()
	game.waiting = false
	game.receiver = Match.CPU
	game.cpu = -body
	game.bird = Vector3(-0.30, 1.2, -3.34)
	game.cpu_feet.prepare(&"clear", 0.0, game.bird, Vector2.ZERO)
	game.velocity = Vector3(85, -1, 0)
	game.step(1.0 / 120, Vector2.ZERO, 0, &"")
	check.call(
		game.receiver == Match.HUMAN and game.velocity.z > 0.0,
		"CPU intercepts a fast passing shot between frames"
	)
	return true
