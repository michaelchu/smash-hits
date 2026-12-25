extends RefCounted

const Match := preload("res://src/simulation/match.gd")
const Rules := preload("res://src/simulation/rules.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	var early := Match.new()
	early.waiting = false
	early.receiver = Match.HUMAN
	early.bird = early.human + Vector3.UP * 3.6
	early.velocity = Vector3.DOWN * 6
	early.step(DT, Vector2.ZERO, 0, &"clear")
	check.call(
		early.feedback.is_empty() and early.human_feet.swing == &"clear",
		"A waiting tap is not reported as a miss"
	)
	early.step(14 * DT, Vector2.ZERO, 0, &"")
	check.call(
		(
			not early.feedback.is_empty()
			and early.receiver == Match.HUMAN
			and early.human_feet.swing == &""
		),
		"A tap more than 125 ms early expires"
	)
	for tick in 10:
		early.step(DT, Vector2.ZERO, 0, &"")
		if early.reachable(early.human):
			break
	check.call(
		(
			early.feedback.is_empty()
			and early.reachable(early.human)
			and early.receiver == Match.HUMAN
		),
		"Early swing feedback clears upon entering the hit window"
	)

	var timed := Match.new()
	timed.waiting = false
	timed.receiver = Match.HUMAN
	timed.bird = timed.human + Vector3.UP * 3.3
	timed.velocity = Vector3.DOWN * 6
	timed.step(DT, Vector2.LEFT, -1, &"smash")
	for tick in 7:
		timed.step(DT, Vector2.RIGHT, 1, &"")
	check.call(
		(
			timed.receiver == Match.HUMAN
			and timed.feedback.is_empty()
			and timed.human_feet.swing == &"smash"
		),
		"The tap survives the old eight-tick deadline"
	)
	timed.step(7 * DT, Vector2.RIGHT, 1, &"")
	check.call(
		timed.receiver == Match.CPU and timed.velocity.x > 0 and timed.human_feet.swing == &"",
		"A swing uses the updated direction at contact, then clears"
	)

	var low := Match.new()
	low.waiting = false
	low.receiver = Match.HUMAN
	low.bird = low.human + Vector3(0, 1.5, -1.37)
	low.velocity = Vector3.BACK * 6
	low.step(DT, Vector2.ZERO, 0, &"smash")
	check.call(
		(
			low.receiver == Match.CPU
			and low.human_feet.stroke == &"lift"
			and low.human_feet.quality <= 0.6
		),
		"A reachable low smash becomes a pressured automatic return"
	)
	for action: StringName in [&"drive", &"slice", &"smash", &"hit"]:
		var save := Match.new()
		save.waiting = false
		save.receiver = Match.HUMAN
		save.bird = save.human + Vector3.UP * 0.8
		save.velocity = Vector3.DOWN
		save.step(DT, Vector2.ZERO, 0, action)
		var expected := 1.0 if action == &"hit" else 0.6
		check.call(
			(
				save.receiver == Match.CPU
				and save.human_feet.stroke == &"lift"
				and is_equal_approx(save.human_feet.quality, expected)
			),
			"Low return quality for " + action
		)

	_low_retry(check)
	var short := Match.new()
	short.config.max_launch_speed = 1.0
	short.step(DT, Vector2.ZERO, 0, &"serve")
	check.call(short.velocity.length() < 1.0, "The launch cap applies before flight")
	for tick in 120:
		short.step(DT, Vector2.ZERO, 0, &"")
		if short.waiting:
			break
	check.call(
		short.outcome == Rules.Outcome.SHORT and short.score == [0, 1],
		"An underpowered serve falling on the human side loses the point"
	)

	for shot: StringName in [&"clear", &"drop", &"smash"]:
		for seed_value in [0, 1, 2, 27, 42]:
			check.call(
				_same_rally(shot, seed_value),
				"60 and 120 Hz agree on %s rally, seed %d" % [shot, seed_value]
			)
	return true


func _same_rally(shot: StringName, seed_value: int) -> bool:
	var slow := Match.new(seed_value)
	var fast := Match.new(seed_value)
	var returns := 0
	for tick in 1200:
		var action: StringName = &"serve" if tick == 0 else &""
		var move := Vector2.ZERO
		# Recover towards the centre after serving before chasing a smash.
		if tick >= 56 and tick < 65 and slow.receiver == Match.CPU:
			move = Vector2.LEFT
		if slow.receiver == Match.HUMAN:
			var offset := slow.bird - slow.human
			move = Vector2(offset.x, offset.z).limit_length()
			if slow.reachable(slow.human) and slow.velocity.y < 0.0:
				action = shot
				if shot == &"smash" and slow.bird.y < slow.config.smash_height:
					action = &"drop"
				returns += 1
		var aim := -signf(slow.cpu.x)
		slow.step(2.0 * DT, move, aim, action)
		fast.step(DT, move, aim, action)
		fast.step(DT, move, aim, &"")
		if (
			slow.score != fast.score
			or slow.receiver != fast.receiver
			or slow.waiting != fast.waiting
		):
			return false
		if (
			slow.bird.distance_to(fast.bird) > 0.001
			or slow.velocity.distance_to(fast.velocity) > 0.001
		):
			return false
		if slow.waiting or returns == 4:
			return returns > 0
	return false


## An early smash can expire before the shuttle arrives. Once it is within
## reach, no hint may claim it is too low while the same key still returns it.
func _low_retry(check: Callable) -> void:
	for action: StringName in [&"smash", &"drive", &"slice"]:
		var game := Match.new()
		game.waiting = false
		game.receiver = Match.HUMAN
		game.bird = game.human + Vector3(0, 1.5, -2.7)
		game.velocity = Vector3.BACK * 9
		game.step(DT, Vector2.ZERO, 0, action)
		var missed := false
		for tick in 60:
			game.step(DT, Vector2.ZERO, 0, &"")
			missed = missed or not game.feedback.is_empty()
			if game.human_feet.swing == &"" and game.reachable(game.human):
				break
		check.call(
			missed and game.receiver == Match.HUMAN and game.reachable(game.human),
			"An early %s expires before the shuttle arrives" % action
		)
		check.call(game.feedback.is_empty(), "No false height hint after an early %s" % action)
		game.step(DT, Vector2.ZERO, 0, action)
		check.call(game.receiver == Match.CPU, "The same key still returns a low %s" % action)
