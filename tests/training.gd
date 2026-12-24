extends RefCounted

const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Rules := preload("res://src/simulation/rules.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	for mode in Training.Drill.size():
		for hz: int in [60, 120]:
			for speed in Training.SPEEDS.size():
				check.call(
					_play_set(mode, hz, speed),
					(
						"%s scores 8/8 at %d Hz on %s"
						% [Training.LABELS[mode], hz, Training.SPEED_LABELS[speed]]
					)
				)
	_dive_held_direction(check)
	_corners(check)
	_running_smash(check)
	_meter(check)
	_feedback(check)
	_restart(check)
	_carry_position(check)
	return true


func _dive_held_direction(check: Callable) -> void:
	for hz in [60, 120]:
		var game := Simulation.new()
		var coach := Training.new(game, Training.Drill.DIVE)
		var dt := 1.0 / float(hz)
		coach.step(dt, Vector2.ZERO, 0, &"serve")
		for side: float in [-1.0, 1.0]:
			var before := coach.attempts
			var pressed := false
			for tick in range(5 * hz):
				var meter := coach.timing_meter()
				var tap := (
					not pressed
					and meter.x >= meter.y
					and meter.x <= meter.z
					and meter.x + dt / game.config.practice_dive_feed.y > meter.z
				)
				pressed = pressed or tap
				var move := Vector2(side, 0) if pressed else Vector2.ZERO
				coach.step(dt, move, move.x, &"serve" if tap else &"")
				if coach.attempts > before:
					break
			check.call(
				pressed and coach.score == before + 1,
				"Hold the dive direction through contact on the final green tick at %d Hz" % hz
			)


# Play with A/D aiming and one timed press. React 250 ms after the
# advance cue. Wide feeds also require movement and room to brake.
func _play_set(mode: int, hz: int, speed: int) -> bool:
	var game := Simulation.new()
	var coach := Training.new(game, mode, speed)
	if mode == Training.Drill.DIVE:
		coach.step(DT, Vector2.ZERO, 0, &"serve")
		for attempt in Training.TOTAL:
			var side := -1.0 if attempt % 2 == 0 else 1.0
			var pressed := false
			for tick in range(10 * hz):
				var cue := coach.hint()
				var tap := not pressed and cue.begins_with("NOW")
				if tap and not cue.contains("A +" if side < 0 else "D +"):
					return false
				pressed = pressed or tap
				coach.step(
					1.0 / hz,
					Vector2(side, 0) if tap else Vector2.ZERO,
					side if tap else 0.0,
					&"serve" if tap else &""
				)
				if coach.attempts > attempt:
					break
			if coach.score != attempt + 1:
				return false
		coach.restart()
		coach.step(3.0 / coach.speed, Vector2.ZERO, 0, &"serve")
		return coach.score == 0 and coach.attempts > 0
	var elapsed := -1.0
	var previous := 0
	var last_side := 0.0
	var now := false
	for tick in ceili(45 * hz / coach.speed):
		var aim := signf(coach.target.x)
		var move := Vector2.ZERO
		var action := &"serve" if tick == 0 else &""
		if (
			mode == Training.Drill.FOOTWORK
			and not game.waiting
			and game.receiver == Simulation.HUMAN
		):
			var dx := -aim * 2.07 - game.human.x
			if absf(dx) > 0.40:
				move = Vector2.RIGHT * signf(dx)
		if mode == Training.Drill.SMASH:
			move = _chase(game)
		var hint := coach.hint()
		if hint.begins_with("Get set") and elapsed < 0:
			elapsed = 0.0
		now = now or hint.begins_with("NOW")
		if elapsed >= 0:
			if is_equal_approx(elapsed, 0.25):
				action = Training.STROKES[mode]
			elapsed += coach.speed / hz
		if action == Training.STROKES[mode] or game.human_feet.swing != &"":
			move = Vector2.RIGHT * aim
		coach.step(1.0 / hz, move, move.x, action)
		if coach.attempts != previous:
			if (
				not now
				or aim == last_side
				or game.outcome != Rules.Outcome.DOWN
				or game.strokes != 2
			):
				return false
			if game.point_contact.distance_to(coach.target) > coach.radius:
				return false
			last_side = aim
			previous = coach.attempts
			elapsed = -1.0
			now = false
		if coach.complete:
			break
	return (
		coach.complete
		and coach.score == Training.TOTAL
		and coach.hits == Training.TOTAL
		and coach.timed == Training.TOTAL
		and coach.clean == Training.TOTAL
		and coach.summary().contains("8/8")
		and coach.hint().contains("Try again")
	)


func _meter(check: Callable) -> void:
	for speed in Training.SPEEDS.size():
		var game := Simulation.new()
		var coach := Training.new(game, Training.Drill.SMASH, speed)
		var previous := -1.0
		var valid := coach.timing_meter().x < 0
		var prep := 0
		var before_peak := false
		var grounded := false
		var window := 0
		for tick in ceili(2.5 / (DT * coach.speed)):
			coach.step(DT, _chase(game), -1.0, &"serve" if tick == 0 else &"")
			var bar := coach.timing_meter()
			if bar.x < 0:
				grounded = grounded or coach.hint().begins_with("Ground smash")
				continue
			valid = valid and bar.x >= previous and bar.y < bar.z
			previous = bar.x
			var open := bar.x >= bar.y and bar.x <= bar.z
			valid = valid and open == coach.hint().begins_with("NOW")
			before_peak = before_peak or (open and game.velocity.y > 0)
			prep += int(bar.x < bar.y)
			window += int(open)
		check.call(
			(
				valid
				and prep > 0
				and before_peak
				and grounded
				and coach.timing_meter().x < 0
				and window * DT * coach.speed >= 0.5
			),
			(
				"Jump prompt opens before the apex with a grounded fallback on "
				+ Training.SPEED_LABELS[speed]
			)
		)


func _first(
	game: Simulation, mode: int, action: StringName, height: float, aim := -1.0
) -> Training:
	var coach := Training.new(game, mode)
	coach.step(DT, Vector2.ZERO, 0, &"serve")
	for tick in 600:
		if game.velocity.y < 0 and game.bird.y < height and action != &"":
			coach.step(DT, Vector2.ZERO, aim, action)
			action = &""
		else:
			coach.step(DT, _chase(game) if mode == Training.Drill.SMASH else Vector2.ZERO, aim, &"")
		if coach.attempts > 0:
			break
	return coach


func _feedback(check: Callable) -> void:
	var game := Simulation.new()
	var coach := _first(game, Training.Drill.CLEAR, &"clear", 1.3)
	check.call(
		coach.hits == 1 and coach.timed == 0 and coach.score == 0 and coach.hint().contains("Lift"),
		"A late clear becomes a lift and earns coaching"
	)
	coach = _first(game, Training.Drill.SMASH, &"smash", 2.06)
	check.call(
		(
			coach.hits == 1
			and coach.clean == 0
			and game.outcome == Rules.Outcome.NET
			and coach.score == 0
			and coach.hint().contains("Net")
		),
		"A low smash hits the real net"
	)
	coach = _first(game, Training.Drill.DROP, &"drop", 2.5, 0.0)
	check.call(
		(
			coach.hits == 1
			and game.outcome == Rules.Outcome.DOWN
			and coach.score == 0
			and coach.hint().contains("ring")
		),
		"A legal central return misses the corner"
	)
	coach = _first(game, Training.Drill.CLEAR, &"smash", 2.5)
	check.call(
		(
			game.point_contact.distance_to(coach.target) <= coach.radius
			and coach.score == 0
			and coach.hint().contains("clear")
		),
		"The wrong stroke inside a ring earns no point"
	)
	coach = _first(game, Training.Drill.FOOTWORK, &"clear", 2.5)
	check.call(
		coach.hits == 0 and coach.hint().contains("closer"),
		"Standing still cannot reach a footwork feed"
	)
	coach = _first(game, Training.Drill.SMASH, &"smash", 4.0)
	check.call(
		coach.hits == 1 and game.human_feet.quality < 1.0,
		"Early in-circle smash connects at reduced quality"
	)
	# Sprint away from the feed then rush back to flick a very low drop.
	# The normal placement penalty carries it beyond the singles sideline.
	coach = Training.new(game, Training.Drill.DROP)
	coach.step(25 * DT, Vector2.RIGHT, -1, &"serve", true)
	coach.step(179 * DT, Vector2.ZERO, -1, &"")
	coach.step(6 * DT, Vector2.LEFT, -1, &"", true)
	coach.step(DT, Vector2.LEFT, -1, &"drop", true)
	coach.step(1.6, Vector2.ZERO, -1, &"")
	check.call(
		(
			game.point_contact.x < -game.config.half_width
			and game.outcome == Rules.Outcome.OUT
			and coach.score == 0
			and coach.hint().contains("Out")
		),
		"Singles line calls apply in practice"
	)


func _restart(check: Callable) -> void:
	var game := Simulation.new()
	game.board.award(0)
	game.config.practice_radius = 0.62
	var coach := Training.new(game)
	check.call(
		(
			game.server == Simulation.CPU
			and game.receiver == Simulation.HUMAN
			and game.lineup.assigned == game.receiver
			and game.score == [0, 0]
			and coach.radius == 0.62
		),
		"Practice resets the scoreboard before assigning the receiver"
	)
	coach.step(2.0, Vector2.RIGHT, 1, &"clear", true)
	check.call(
		game.waiting and coach.attempts == 0 and coach.hint().begins_with("Start"),
		"Practice waits for a deliberate start"
	)
	coach.step(0.25, Vector2.RIGHT, 0, &"serve", true)
	var flight := game.bird
	check.call(
		game.human.x > 0 and game.human_feet.energy < 1, "Sprint and energy use singles rules"
	)
	coach.step(DT, Vector2.ZERO, 0, &"restart")
	check.call(
		game.waiting and game.human_feet.energy == 1 and coach.score == 0, "Reset during a feed"
	)
	coach.step(0.25, Vector2.ZERO, 0, &"serve")
	check.call(game.bird.is_equal_approx(flight), "The feed is reproducible regardless of movement")
	coach.step(32, Vector2.ZERO, 0, &"")
	check.call(
		(
			coach.complete
			and coach.attempts == Training.TOTAL
			and coach.hits == 0
			and coach.score == 0
		),
		"An idle set settles exactly eight feeds then stops"
	)
	coach.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(
		not coach.complete and coach.attempts == 0 and game.strokes == 1 and not game.waiting,
		"Space repeats a finished set without another prompt"
	)


func _chase(game: Simulation) -> Vector2:
	if game.waiting or game.receiver != Simulation.HUMAN:
		return Vector2.ZERO
	var offset := game.lineup.target.center - game.human
	return (
		Vector2(signf(offset.x), signf(offset.z)).normalized()
		if offset.length() > 0.35
		else Vector2.ZERO
	)


func _corners(check: Callable) -> void:
	var game := Simulation.new()
	var coach := Training.new(game, Training.Drill.SMASH)
	coach.step(DT, Vector2.ZERO, 0, &"serve")
	for attempt in Training.TOTAL:
		var side := -1.0 if attempt % 2 == 0 else 1.0
		var landing := game.lineup.target.landing
		check.call(
			(
				landing.x * side > 2
				and absf(landing.x) < game.config.half_width
				and landing.z > game.config.long_service
				and landing.z < game.config.half_length
			),
			"Smash feed %d lands in the alternating rear corner" % (attempt + 1)
		)
		# Miss the first pair to verify the pattern advances regardless of score.
		for tick in 600:
			var move := Vector2.ZERO
			var action := &""
			if attempt >= 2 and not game.waiting and game.receiver == Simulation.HUMAN:
				move = _chase(game)
				if game.velocity.y <= 0 and game.human_feet.swing == &"":
					action = &"smash"
					move = Vector2.RIGHT * side
			coach.step(DT, move, move.x, action)
			if coach.attempts > attempt and (coach.complete or not game.waiting):
				break
	check.call(
		coach.complete and coach.hits == 6 and coach.score == 6,
		"Apex smashes score from either corner after two misses"
	)
	coach.restart()
	coach.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(
		game.lineup.target.landing.x < 0 and coach.attempts == 0, "Restart begins on the left"
	)


func _running_smash(check: Callable) -> void:
	for sprint in [false, true]:
		for hold in [4, 24]:
			var game := Simulation.new()
			var coach := Training.new(game, Training.Drill.SMASH)
			var run := Vector2(-1, 1).normalized()
			var feet := game.human_feet
			for tick in 69 if sprint else 84:
				coach.step(DT, run, -1, &"serve" if tick == 0 else &"", sprint)
			var at := game.human
			var braking := at + feet.velocity * (0.5 * feet.velocity.length() / game.config.braking)
			check.call(
				(
					feet.in_circle
					and braking.distance_to(feet.return_center) > game.config.return_radius
					and coach.hint().begins_with("NOW")
				),
				"The jump cue accepts an approach that would coast past the ring"
			)
			coach.step(DT, run, -1, &"charge_smash", sprint)
			check.call(
				game.human == at and feet.velocity == Vector3.ZERO,
				"L plants immediately inside the ring"
			)
			for tick in hold - 1:
				coach.step(DT, Vector2.LEFT, -1, &"hold")
			coach.step(DT, Vector2.LEFT, -1, &"release")
			check.call(
				feet.jump_pending and coach.timing_meter().x < 0,
				"Release keeps the jump queued and clears the prompt"
			)
			for tick in 180:
				coach.step(DT, Vector2.LEFT, -1, &"")
				if game.strokes == 2:
					break
			check.call(
				(
					feet.stroke == &"jump_smash"
					and game.human == at
					and feet.quality < 1
					and feet.plant_speed == 0
				),
				"A running smash trades quality for a planted jump and clears approach speed"
			)


func _carry_position(check: Callable) -> void:
	for mode in [Training.Drill.FOOTWORK, Training.Drill.CLEAR]:
		var game := Simulation.new()
		var coach := Training.new(game, mode)
		coach.step(0.3, Vector2.RIGHT, 0, &"serve")
		for tick in 400:
			if game.waiting:
				break
			coach.step(DT, Vector2.ZERO, 0, &"")
		var last := game.human
		check.call(
			game.waiting and last.x > 0 and coach.attempts == 1,
			"Practice stops for judging after one feed"
		)
		coach.step(game.pause + DT, Vector2.ZERO, 0, &"")
		var center := Vector3(0, 0, game.config.start_depth)
		var expected := last if mode == Training.Drill.FOOTWORK else center
		check.call(
			game.human == expected and game.strokes == 1 and not game.waiting,
			"Only footwork carries position through the rest interval"
		)
		coach.restart()
		check.call(
			(
				game.waiting
				and game.human == center
				and game.strokes == 0
				and game.lineup.assigned == Simulation.HUMAN
			),
			"A fresh set clears carried position and flight"
		)
