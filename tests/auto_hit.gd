extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	_windows(check)
	_timing(check)
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	_cpu_drop(check, court)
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
	for kind: StringName in [&"clear", &"drive", &"drop", &"net", &"slice"]:
		var high := kind == &"clear"
		var ticks := 18 if high else (21 if kind == &"drive" else 30)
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
	for tick in 675:
		if tick <= 635 and Keys.RALLY.has(tick):
			keys._keys(held, false)
			held = Keys.RALLY[tick]
			keys._keys(held, true)
		if tick == 625:
			check.call(
				court.simulation.cpu_feet.stroke == &"drop" and court.frame.auto_shot == &"lift",
				"The guide predicts a defensive return while sprinting toward a CPU drop"
			)
			keys._tap(court, KEY_SPACE)
		else:
			court._physics_process(DT)
	keys._keys(held, false)
	var game := court.simulation
	check.call(
		game.strokes == 5 and game.human_feet.stroke == &"lift" and game.bird.z < 0,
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
	check.call(manual.score == [0, 1], "Manual clear keeps its shorter timing window")
	var distant := _drop(84)
	distant.human = Vector3(0, 0, 3.2)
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
	check.call(
		game.human_feet.airborne() and game.human_feet.swing == &"", "U jumps without swinging"
	)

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
			game.lineup.players[side].airborne() and not game.lineup.players[1 - side].airborne(),
			"Shared jump belongs to side %d" % side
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
