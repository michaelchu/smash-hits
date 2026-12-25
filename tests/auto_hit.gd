extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	_forecourt(check)
	_auto_tactics(check)
	_tape_margin(check)
	_windows(check)
	_defense(check)
	_reflex(check)
	_pickups(check)
	_serve_returns(check)
	_timing(check)
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	_cpu_drop(check, court)
	_standing(check, court)
	_singles(check, court)
	_shared(check, court)
	court.free()
	return true


# A one-second drop crosses the tape at about 0.58 s. A stationary receiver
# at 2.72 m first reaches it at about 0.91 s, just before it hits the floor.
func _drop(ticks: int, shared := false, side := 0) -> Game:
	var kind := Game.Kind.VERSUS if shared else Game.Kind.SINGLES
	var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, kind)
	game.cpu_enabled = false
	var direction := 1 - 2 * side
	game.lineup.players[side].position = Vector3(0, 0, direction * 2.72)
	game.bird = Vector3(0, 2.5, -5 * direction)
	game.hit(1 - side, 0, 1.65, 1.0, &"drop")
	game.step(ticks * DT, Vector2.ZERO, 0.0, &"")
	return game


func _return_drop(stride: int) -> Game:
	var game := _drop(84)
	for tick in range(0, 60, stride):
		game.step(stride * DT, Vector2.ZERO, 0.0, &"hit" if tick == 0 else &"")
	return game


func _windows(check: Callable) -> void:
	var game := Game.new()
	var feet := game.human_feet
	for kind: StringName in [&"clear", &"lift", &"drop", &"net", &"slice", &"block"]:
		var high := kind == &"clear"
		var ticks := 18 if high else (21 if kind == &"lift" else 30)
		var bird := Vector3(0, 3 if high else 1.2, 1)
		feet.prepare(&"hit", 0.0, bird, Vector2.ZERO, kind)
		check.call(
			feet.swing_active_at(ticks * DT) and not feet.swing_active_at(ticks * DT + 0.0001),
			"Hit against %s lasts exactly %d ticks" % [kind, ticks]
		)
	# Start a step near the end of a pending tap. Even if the physical
	# lunge continues, it cannot carry Hit past 275 ms from the press.
	feet.preview(Vector2.ZERO, 24 * DT)
	feet.commit()
	feet.try_rescue(feet.position + Vector3(0, 1, -1.6), Vector2.UP)
	check.call(
		feet.lunging() and feet.swing_active_at(9 * DT) and not feet.swing_active_at(10 * DT),
		"A delayed lunge extends Hit to 33 total ticks without restarting the clock"
	)


func _cpu_drop(check: Callable, court: Court) -> void:
	court.start(Game.new(Keys.RALLY_SEED))
	var keys := Keys.new()
	var held := []
	for tick in 675 + Keys.SERVE_TICKS:
		if tick <= 635 + Keys.SERVE_TICKS and Keys.RALLY.has(tick):
			keys._keys(held, false)
			held = Keys.RALLY[tick]
			keys._keys(held, true)
		if tick == 625 + Keys.SERVE_TICKS:
			check.call(
				court.simulation.cpu_feet.stroke == &"drop" and court.frame.auto_shot == &"drive",
				"The guide predicts a running drive above the tape"
			)
			keys._tap(court, KEY_SPACE)
		else:
			court._physics_process(DT)
		if court.simulation.strokes == 5 and court.simulation.bird.z < 0:
			break
	keys._keys(held, false)
	var game := court.simulation
	check.call(
		(
			game.strokes == 5
			and game.human_feet.stroke == &"drive"
			and game.human_feet.contact.y >= game.config.lift_height
			and game.bird.z < 0
		),
		"Space during the approach saves the short CPU return"
	)
	keys._tap(court, KEY_R)


func _timing(check: Callable) -> void:
	var fast := _return_drop(1)
	var slow := _return_drop(2)
	check.call(
		(
			fast.strokes == 2
			and fast.human_feet.stroke == &"lift"
			and fast.bird.z < 0
			and not fast.waiting
		),
		"A single early Hit lifts a low drop back over the net"
	)
	check.call(
		(
			fast.bird == slow.bird
			and fast.velocity == slow.velocity
			and fast.human_feet.contact == slow.human_feet.contact
		),
		"60 and 120 Hz callers get the same contact and return flight"
	)
	var manual := _drop(84)
	manual.step(0.4, Vector2.ZERO, 0.0, &"clear")
	check.call(
		manual.strokes == 2 and manual.human_feet.stroke == &"lift" and manual.bird.z < 0,
		"Manual clear also picks up a low drop from a stop"
	)
	var distant := _drop(84)
	distant.human = Vector3(0, 0, 4.1)
	distant.step(0.4, Vector2.ZERO, 0.0, &"hit")
	check.call(distant.score == [0, 1], "Hit cannot save a drop beyond racket reach")

	var chase := _drop(90)
	chase.step(DT, Vector2.UP, 0.0, &"hit")
	check.call(chase.human_feet.lunging(), "Hit starts a lunge when moving toward a low drop")
	chase.step(0.2, Vector2.ZERO, 0.0, &"")
	check.call(
		chase.strokes == 2 and chase.human_feet.stroke == &"lift" and chase.human.z < 2.5,
		"The lunge closes the gap and converts the tap to a defensive lift"
	)


func _singles(check: Callable, court: Court) -> void:
	var keys := Keys.new()
	var game := _drop(60)
	court.start(game)
	keys._keys([KEY_SPACE], true)
	court._physics_process(DT)
	check.call(
		(
			game.human_feet.charging
			and game.human_feet.swing == &""
			and not game.human_feet.airborne()
		),
		"Space prepares a Hit without swinging until release"
	)
	var repeat := InputEventKey.new()
	repeat.physical_keycode = KEY_SPACE
	repeat.pressed = true
	repeat.echo = true
	for tick in 65:
		if tick == 30:
			court._unhandled_input(repeat)
		court._physics_process(DT)
	keys._keys([KEY_SPACE], false)
	check.call(
		game.score == [0, 1], "Holding Space through the entire flight never swings automatically"
	)

	game = _drop(84)
	court.start(game)
	keys._tap(court, KEY_U)
	check.call(not game.human_feet.airborne() and game.human_feet.swing == &"", "U is unbound")

	var expected := _return_drop(1)
	for enabled: bool in [true, false]:
		game = _drop(84)
		court.view.guide.enabled = enabled
		court.start(game)
		check.call(court.view.guide.visible == enabled, "Guide toggle applies to incoming drops")
		keys._tap(court, KEY_SPACE)
		for tick in 59:
			court._physics_process(DT)
		check.call(
			game.bird == expected.bird and game.velocity == expected.velocity and game.hitter == 0,
			"Space returns the same drop with guide enabled = %s" % enabled
		)
	keys._tap(court, KEY_R)
	check.call(game.waiting and game.strokes == 0, "Restart resets the rally after Hit")


func _shared(check: Callable, court: Court) -> void:
	var keys := Keys.new()
	for side in 2:
		var game := _drop(84, true, side)
		court.start(game)
		keys._tap(court, KEY_V if side == 0 else KEY_B)
		check.call(
			(
				not game.lineup.players[side].airborne()
				and not game.lineup.players[1 - side].airborne()
			),
			"No shared jump key for side %d" % side
		)
		game = _drop(84, true, side)
		court.start(game)
		keys._tap(court, KEY_SPACE if side == 0 else KEY_ENTER)
		for tick in 35:
			court._physics_process(DT)
		check.call(
			game.hitter == side and game.lineup.players[side].stroke == &"lift",
			"Shared serve key returns a live drop on side %d" % side
		)


func _reflex(check: Callable) -> void:
	for x: float in [-1.2, 0.0, 1.2, 1.8]:
		var game := Game.new()
		game.cpu_enabled = false
		game.human = Vector3(0, 0, 3.5)
		game.bird = Vector3(x, 2.65, -4)
		game.hit(1, x, 5.9, 0.48, &"smash")
		game.step(30 * DT, Vector2.ZERO, 0, &"")
		game.step(DT, Vector2.ZERO, 0, &"serve")
		if x == 1.8:
			game.step(0.4, Vector2.ZERO, 0, &"hold")
			check.call(game.strokes == 1, "A stationary block cannot reach a wide smash")
			continue
		check.call(
			game.strokes == 2 and game.human_feet.stroke == &"block",
			"Block on press as the smash passes at x=%s" % x
		)
		game.step(12 * DT, Vector2.ZERO, 0, &"hold")
		game.step(DT, Vector2.ZERO, 0, &"release")
		check.call(
			game.strokes == 2 and game.human_feet.swing == &"",
			"Releasing a reflex block cannot swing again"
		)


func _defense(check: Callable) -> void:
	var game := Game.new()
	var feet := game.human_feet
	var low := feet.position + Vector3(0, 1, 0)
	for kind: StringName in [&"smash", &"jump_smash", &"kill", &"half_smash"]:
		feet.begin_charge(Vector2.ZERO, &"hit", low, kind)
		check.call(
			(
				feet.swing == &"hit"
				and not feet.charging
				and feet.swing_active_at(0.31)
				and not feet.swing_active_at(0.311)
			),
			"Space guards against %s from key-down for 310 ms" % kind
		)
		feet.cancel_swing()
	feet.prepare(&"hit", 0, low, Vector2.ZERO, &"drive")
	check.call(
		feet.swing_active_at(0.235) and not feet.swing_active_at(0.236),
		"Quick defense against drives lasts 235 ms"
	)
	feet.preview(Vector2.ZERO, 0.2)
	feet.commit()
	feet.try_rescue(low + Vector3.RIGHT * 2.1, Vector2.RIGHT, &"drive")
	check.call(
		feet.lunging() and feet.swing_active_at(0.11) and not feet.swing_active_at(0.111),
		"Delayed defensive step preserves the 310 ms deadline"
	)
	feet.reset(Vector3(0, 0, 3.5))
	low = feet.position + Vector3.UP
	feet.prepare(&"hit", 0, low + Vector3.FORWARD * 2.1, Vector2.UP, &"smash")
	check.call(not feet.lunging(), "Defense does not extend a forward lunge")
	feet.prepare(&"hit", 0, low + Vector3.RIGHT * 2.1, Vector2.LEFT, &"drive")
	check.call(not feet.lunging(), "Defense requires steering toward the line")
	feet.prepare(&"clear", 0, low + Vector3.RIGHT * 2.1, Vector2.RIGHT, &"smash")
	check.call(
		not feet.lunging() and not feet.swing_active_at(0.13),
		"Manual clear retains its own step and window"
	)
	feet.cancel_swing()
	feet.begin_charge(Vector2.RIGHT, &"hit")
	feet.charge_time = 0.15
	feet.release_charge(low + Vector3.RIGHT * 2.1, &"smash")
	check.call(
		not feet.lunging() and feet.charge_armed and not feet.swing_active_at(0.231),
		"Planted return stays planted with its 230 ms window"
	)
	for kind: StringName in [&"smash", &"drive"]:
		var near := _sideline(kind, 1, 1)
		var mirror := _sideline(kind, -1, 2)
		check.call(
			(
				near.score == [1, 0]
				and mirror.score == [1, 0]
				and near.strokes == 2
				and mirror.strokes == 2
			),
			"Sprint and quick Space return a wide %s on both lines" % kind
		)
		check.call(
			near.human_feet.contact.is_equal_approx(
				mirror.human_feet.contact.bounce(Vector3.RIGHT)
			),
			"Mirrored %s contact agrees at 60 and 120 Hz" % kind
		)
		if kind == &"smash":
			check.call(
				(
					near.human_feet.stroke == &"block"
					and near.point_contact.z < 0
					and near.point_contact.z > -2.5
				),
				"Reflex block clears tape and lands short"
			)
	var shoulder := Vector3(0, 1.65, 3.5)
	feet.reset(Vector3(0, 0, 3.5))
	var drive := Game.Shots.resolve(&"hit", 2.25, shoulder, feet, game.config, 0, 0, &"drive")
	check.call(
		drive.kind == &"drive" and drive.target_x == 2.25, "Balanced counter-drive keeps full aim"
	)


func _sideline(kind: StringName, side: int, stride: int) -> Game:
	var game := Game.new()
	game.cpu_enabled = false
	game.human = Vector3(0, 0, 3.5)
	var x := side * 2.25
	var move := Vector2(side, 0)
	game.bird = Vector3(x, 2.65 if kind == &"smash" else 1.75, -4)
	game.hit(1, x, 5.9, 0.48 if kind == &"smash" else 0.72, kind)
	game.step(18 * DT, move, side, &"", true)
	game.step(DT, move, side, &"serve")
	game.step(DT, move, side, &"release")
	for tick in range(0, 360, stride):
		if game.waiting:
			break
		game.step(stride * DT, move, side, &"")
	return game


func _serve_returns(check: Callable) -> void:
	var idle := Game.Command.new()
	for short in [true, false]:
		var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.VERSUS)
		game.board.restart(1)
		game.reset_point()
		game.step_pair(DT, idle, Game.Command.new(Vector2.ZERO, 0, &"drop" if short else &"serve"))
		game.step_pair(game.serve_remaining, idle, idle)
		game.step_pair(83 * DT, idle, idle)
		game.step_pair(12 * DT, Game.Command.new(Vector2.UP), idle)
		var feet := game.human_feet
		var before := feet.velocity.z
		game.step_pair(DT, Game.Command.new(Vector2.UP, 0, &"serve"), idle)
		if not short:
			check.call(
				feet.charging and not feet.pickup, "A high serve still allows a charged return"
			)
			continue
		check.call(
			feet.lunging() and feet.velocity.z < before,
			"Hit accelerates into a short serve on press"
		)
		game.step_pair(11 * DT, Game.Command.new(Vector2.UP, 0, &"hold"), idle)
		game.step_pair(DT, Game.Command.new(Vector2.UP, 0, &"release"), idle)
		game.step_pair(0.5, idle, idle)
		check.call(
			game.strokes == 2 and game.bird.z < 0,
			"A running 100 ms tap returns a short serve across the net"
		)
	for kind: StringName in [&"drop", &"fast_drop", &"slice", &"net", &"block", &"clear"]:
		var drop := Game.new()
		drop.cpu_enabled = false
		drop.human = Vector3(0, 0, 4.5)
		# Same low flight, including a mishit clear with no soft-shot tag.
		drop.bird = Vector3(0, 1, -4)
		drop.hit(1, 0, 2.25, 1.0, kind)
		drop.step(65 * DT, Vector2.ZERO, 0, &"")
		drop.step(10 * DT, Vector2.UP, 0, &"")
		var speed := drop.human_feet.velocity.z
		drop.step(DT, Vector2.UP, 0, &"serve")
		check.call(
			drop.human_feet.pickup and drop.human_feet.velocity.z < speed,
			"Forward Hit keeps running at a low %s" % kind
		)
		drop.step(0.6, Vector2.UP, 0, &"hold")
		check.call(drop.strokes == 2, "Running Hit returns a low %s" % kind)


func _pickups(check: Callable) -> void:
	var inside := Game.new().human_feet
	inside.reset(Vector3(0, 0, 2.8))
	inside.return_center = inside.position
	inside.begin_charge(Vector2.UP, &"hit", Vector3(0, 1, 1), &"net")
	check.call(
		inside.lunging() and inside.pickup and inside.queue_age < 0,
		"A forward Hit inside the circle lunges for a nearby net shot"
	)
	for action: StringName in [&"serve", &"charge_clear", &"charge_drop"]:
		var early := _drop(12)
		early.human = Vector3(0, 0, 5.7)
		early.step(20 * DT, Vector2.UP, 0, &"")
		early.step(DT, Vector2.UP, 0, action)
		early.step(6 * DT, Vector2.UP, 0, &"hold")
		early.step(DT, Vector2.UP, 0, &"release")
		early.step(0.4, Vector2.UP, 0, &"")
		check.call(
			early.strokes == 1 and early.human_feet.pickup,
			"Early %s stays armed during the approach" % action
		)
		early.step(0.2, Vector2.UP, 0, &"")
		check.call(
			early.strokes == 2 and early.human_feet.contact.y > 0,
			"Early %s returns the drop before it lands" % action
		)

	for action: StringName in [&"serve", &"charge_clear"]:
		for depth: float in [3.5, 4.9, 5.7]:
			var game := Game.new()
			game.cpu_enabled = false
			game.human = Vector3(0, 0, depth)
			game.bird = Vector3(0, 2.5, -5)
			game.hit(1, 0, 1.65, 1.0, &"drop")
			game.step(40 * DT, Vector2.ZERO, 0, &"")
			game.step(28 * DT, Vector2.UP, 0, &"")
			game.step(DT, Vector2.UP, 0, action)
			game.step(6 * DT, Vector2.UP, 0, &"hold")
			game.step(DT, Vector2.UP, 0, &"release")
			game.step(0.9, Vector2.ZERO, 0, &"")
			check.call(
				game.strokes == 2 and game.bird.z < 0 and not game.human_feet.pickup,
				"Forward %s reaches the drop from %.1f m without Shift" % [action, depth]
			)
			if action == &"charge_clear" and depth == 5.7:
				check.call(game.human_feet.stroke == &"lift", "J lifts the low backcourt rescue")
	var feet := Game.new().human_feet
	feet.reset(Vector3(0, 0, 3.0))
	feet.prepare(&"hit", 0, Vector3(0, 1, 1), Vector2.ZERO, &"drop")
	check.call(
		feet.pickup and feet.swing_active_at(0.4) and not feet.swing_active_at(0.401),
		"Standing pickups keep their shorter deadline"
	)
	feet.reset(Vector3(0, 0, 4.5))
	var bird := Vector3(0, 1, 1)
	feet.begin_charge(Vector2.UP, &"clear", bird, &"net")
	feet.charge_time = 0.12
	feet.release_charge(bird, &"net")
	check.call(
		feet.pickup and feet.swing_active_at(0.6) and not feet.swing_active_at(0.601),
		"A 120 ms forward tap queues one 600 ms pickup"
	)
	feet.cancel_swing()
	feet.begin_charge(Vector2.UP, &"clear", bird, &"net")
	feet.charge_time = 0.16
	feet.release_charge(bird, &"net")
	check.call(
		feet.charge_armed and not feet.pickup, "A held forward shot still plants for a charge"
	)
	feet.prepare(&"hit", 0, bird, Vector2.DOWN, &"drop")
	check.call(not feet.pickup, "Moving away never starts a chase")


func _standing(check: Callable, court: Court) -> void:
	var keys := Keys.new()
	for key in [KEY_SPACE, KEY_J]:
		var game := _drop(116)
		game.human = Vector3(0, 0, 2.2)
		court.start(game)
		check.call(
			(
				game.bird.y < game.config.min_contact
				and game.bird.y > 0
				and court.frame.auto_shot == &"lift"
			),
			"The guide recognizes a last-second lift above the floor"
		)
		keys._keys([key], true)
		court._physics_process(DT)
		check.call(
			(
				game.strokes == 2
				and game.human_feet.stroke == &"lift"
				and game.human_feet.contact.y > 0
			),
			"An in-reach press connects before key-up"
		)
		for i in 12:
			court._physics_process(DT)
		keys._keys([key], false)
		for i in 85:
			court._physics_process(DT)
		check.call(
			game.strokes == 2 and game.bird.z < 0,
			"Holding through contact then releasing launches just one legal return"
		)
		game = _drop(85)
		game.human = Vector3(0, 0, 3.1)
		court.start(game)
		keys._tap(court, key)
		for i in 75:
			court._physics_process(DT)
		check.call(
			game.strokes == 2 and game.human.z < 3.1 and game.bird.z < 0,
			"A stopped receiver takes a step to intercept a reachable drop"
		)
	keys._tap(court, KEY_R)


func _forecourt(check: Callable) -> void:
	for profile: int in [0, 1, 3, 4, 5]:
		var game := Game.new(
			11,
			null,
			Game.Board.Format.QUICK,
			1,
			0,
			Game.Kind.SINGLES,
			Game.Lineup.Pair.OPEN,
			PackedInt32Array([profile, 0])
		)
		game.cpu_enabled = false
		game.waiting = false
		game.receiver = 0
		game.cpu = Vector3(0, 0, -4)
		game.human = Vector3(0, 0, 1.6)
		var heights := {0: 0.86, 1: 0.86, 3: 0.66, 4: 0.76, 5: 1.51}
		var expected: StringName = {0: &"net", 1: &"lift", 3: &"net", 4: &"net", 5: &"drive"}[profile]
		game.bird = Vector3(0, heights[profile], 1)
		game.velocity = Vector3.DOWN
		var forecast := preload("res://src/simulation/charge_forecast.gd").new(game.config)
		var guide := preload("res://src/simulation/stroke_availability.gd").new(game, forecast)
		guide.evaluate(game, 0, 0)
		check.call(guide.auto_shot == expected, "Forecourt suggestion for profile %d" % profile)
		game.step(DT, Vector2.ZERO, 0, &"hit")
		check.call(game.human_feet.stroke == expected, "Forecourt choice for profile %d" % profile)
		for tick in 180:
			game.step(DT, Vector2.ZERO, 0, &"")
			if game.bird.z < 0 or game.waiting:
				break
		check.call(
			game.bird.z < 0 and not game.clipped_tape,
			"Forecourt reply clears tape for profile %d" % profile
		)
	for seat in 4:
		for scenario in 3:
			var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.DOUBLES)
			var side := 1 - 2 * (seat % 2)
			game.waiting = false
			game.receiver = seat % 2
			var players := game.lineup.players
			players[seat].position = Vector3(0, 0, side * 1.6)
			players[seat ^ 2].position = Vector3(1, 0, side * (2.5 if scenario == 0 else 4.5))
			players[seat ^ 1].position = Vector3(-1, 0, -side * 4)
			players[seat ^ 3].position = Vector3(1, 0, -side * (1 if scenario == 2 else 4))
			game.bird = Vector3(0, 0.76, side)
			game.velocity = Vector3.DOWN
			var inputs: Array[Game.Command] = []
			for id in 4:
				inputs.append(Game.Command.new())
			inputs[seat].action = &"hit"
			game.step_four(DT, inputs)
			check.call(
				players[seat].stroke == (&"net" if scenario == 1 else &"lift"),
				"Partner cover and net guard for seat %d scenario %d" % [seat, scenario]
			)


func _tape_margin(check: Callable) -> void:
	for h: float in [1.70, 1.75, 1.80, 1.90]:
		var game := Game.new()
		game.cpu_enabled = false
		game.waiting = false
		game.receiver = 0
		game.cpu = Vector3(0, 0, -4)
		game.human = Vector3(0, 0, 0.9)
		game.bird = Vector3(0, h, 0.45)
		game.velocity = Vector3.DOWN
		game.step(DT, Vector2.ZERO, 0, &"hit")
		check.call(
			game.human_feet.stroke == (&"drive" if h < 1.9 else &"kill"),
			"Automatic kill checks tape at %.2f m" % h
		)
		for tick in 160:
			game.step(DT, Vector2.ZERO, 0, &"")
			if game.waiting:
				break
		check.call(
			game.score == [1, 0] and not game.clipped_tape,
			"Unopposed automatic finish clears the tape"
		)
	var game := Game.new()
	game.human = Vector3(0, 0, 1.6)
	for h: float in [1.50, 1.56, 1.70, 1.90]:
		var shot := Game.Shots.resolve(&"hit", 0, Vector3(0, h, 0.55), game.human_feet, game.config)
		check.call(
			shot.kind in [&"net", &"drive", &"kill"], "Higher reachable contact keeps initiative"
		)


func _auto_tactics(check: Callable) -> void:
	for kind: int in [Game.Kind.SINGLES, Game.Kind.DOUBLES]:
		for profile: int in [0, 1, 3, 4, 5]:
			var game := Game.new(
				11,
				null,
				Game.Board.Format.QUICK,
				1,
				0,
				kind,
				Game.Lineup.Pair.OPEN,
				PackedInt32Array([profile, 0, 0, 0])
			)
			var players := game.lineup.players
			game.human = Vector3(0, 0, 3.9)
			game.cpu = Vector3(-1, 0, -3)
			if kind == Game.Kind.DOUBLES:
				players[2].position = Vector3(1, 0, 3)
				players[3].position = Vector3(-2, 0, -3)
			var expected: StringName = {
				0: &"drive", 1: &"clear", 3: &"fast_drop", 4: &"half_smash", 5: &"half_smash"
			}[profile]
			var choice := _choice(game, 2.25)
			check.call(
				choice.kind == expected, "Style selects a midcourt reply %d/%d" % [kind, profile]
			)
			check.call(
				choice.target_x > 0 and _choice(game, 2.25, -1).target_x < 0,
				"Neutral aim finds space and steering overrides it"
			)
			if kind == Game.Kind.DOUBLES:
				players[2].position.z = 1
				players[3].position.x = 1
				check.call(
					(
						_choice(game, 2.25).kind == &"half_smash"
						and is_zero_approx(_choice(game, 2.25).target_x)
					),
					"Front partner covers the block and both lanes are defended"
				)
				game.human_feet.stroke = &"smash"
				check.call(
					_choice(game, 2.5).kind == &"half_smash",
					"Vary the pace behind a ready net partner"
				)
				game.human_feet.stroke = &""
				players[2].position.z = 3
			for id in range(1, players.size(), 2):
				players[id].velocity = Vector3(0, 0, -3)
			var soft: StringName = {
				0: &"drop", 1: &"drop", 3: &"slice", 4: &"fast_drop", 5: &"fast_drop"
			}[profile]
			check.call(_choice(game, 2.25).kind == soft, "Draw retreating opponents forward")
			for id in range(1, players.size(), 2):
				players[id].recovery = 0.5
			check.call(_choice(game, 2.5).kind == &"smash", "Finish against recovering opponents")
			for id in range(1, players.size(), 2):
				players[id].recovery = 0
			game.human_feet.stroke = soft
			check.call(_choice(game, 2.25).kind != soft, "Avoid repeating a soft setup")
			for id in range(1, players.size(), 2):
				players[id].velocity = Vector3(0, 0, 3)
				players[id].position.z = -2.5
			check.call(
				_choice(game, 2.25).kind == &"attack_clear",
				"Catch advancing opponents with a flat clear"
			)
			check.call(
				_choice(game, 2.25, 0, &"drop").kind == &"drop",
				"Explicit manual stroke takes priority"
			)


func _choice(
	game: Game, height: float, aim := 0.0, action: StringName = &"hit"
) -> Game.Shots.Result:
	return Game.Shots.resolve(
		action,
		aim,
		game.human + Vector3.UP * height,
		game.human_feet,
		game.human_feet.stats.motion,
		0,
		0,
		&"",
		Vector2.ZERO,
		game.lineup.auto_plan(0)
	)
