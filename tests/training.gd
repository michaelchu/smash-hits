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
	_meter(check)
	_feedback(check)
	_restart(check)
	return true


# Play with A/D aiming and one timed press. React 250 ms after the
# advance cue. Footwork also needs A/D movement and room to brake.
func _play_set(mode: int, hz: int, speed: int) -> bool:
	var game := Simulation.new()
	var coach := Training.new(game, mode, speed)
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
		and coach.hint().contains("SPACE")
	)


func _meter(check: Callable) -> void:
	for speed in Training.SPEEDS.size():
		var coach := Training.new(Simulation.new(), Training.Drill.SMASH, speed)
		var previous := -1.0
		var valid := coach.timing_meter().x < 0
		var prep := 0
		var window := 0
		for tick in ceili(2.0 / (DT * coach.speed)):
			coach.step(DT, Vector2.ZERO, -1.0, &"serve" if tick == 0 else &"")
			var bar := coach.timing_meter()
			if bar.x < 0:
				continue
			valid = valid and bar.x >= previous and bar.y < bar.z
			previous = bar.x
			var open := bar.x >= bar.y and bar.x <= bar.z
			valid = valid and open == coach.hint().begins_with("NOW")
			prep += int(bar.x < bar.y)
			window += int(open)
		check.call(
			(
				valid
				and prep * DT * coach.speed > 0.40
				and coach.timing_meter().x < 0
				and window * DT * coach.speed >= 0.06
			),
			"Timing bar tracks smash height on " + Training.SPEED_LABELS[speed]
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
			coach.step(DT, Vector2.ZERO, aim, &"")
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
	var coach := Training.new(game)
	coach.step(2.0, Vector2.RIGHT, 1, &"clear", true)
	check.call(
		game.waiting and coach.attempts == 0 and coach.hint().contains("SPACE"),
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
