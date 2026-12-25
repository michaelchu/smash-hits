extends RefCounted

## Touch gestures on Hit: tap to place, hold to smash, swipe up to clear, down to
## drop and sideways to drive. The movement stick aims.
const Game := preload("res://src/simulation/match.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Human := preload("res://src/controllers/human.gd")
const Practice := preload("res://src/simulation/practice_court.gd")
const Training := preload("res://src/progression/training.gd")
const FrameBuilder := preload("res://src/app/frame_builder.gd")
const MatchFrame := preload("res://src/presentation/match_frame.gd")
const Touch := Game.Command.Gesture  # gdlint:ignore=constant-name
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	_drags(check)
	_strokes(check)
	_low_hold(check)
	_play(check)
	_defense(check)
	_serves(check)
	_steering(check)
	_defense_steering(check)
	_labels(check)
	_drills(check)
	return true


func _drags(check: Callable) -> void:
	check.call(Human.swipe(Vector2(0.1, 0.4)) == Touch.HIT, "A small wobble keeps the tap")
	check.call(Human.swipe(Vector2(0, 0.6)) == Touch.CLEAR, "Swipe up to clear")
	check.call(Human.swipe(Vector2(0, -0.6)) == Touch.DROP, "Swipe down to drop")
	check.call(Human.swipe(Vector2(-0.6, 0.1)) == Touch.DRIVE, "Swipe left to drive")
	check.call(Human.swipe(Vector2(0.6, -0.1)) == Touch.DRIVE, "Swipe right to drive")
	check.call(Human.swipe(Vector2(0.6, 0.6)) == Touch.CLEAR, "A drifting swipe up still clears")
	var corner := Game.Command.square(Vector2.ONE.normalized())
	check.call(corner.is_equal_approx(Vector2.ONE), "A diagonal stick reaches the corner")
	check.call(Game.Command.square(Vector2.LEFT * 0.5) == Vector2.LEFT * 0.5, "Aim is gradual")


func _resolve(game: Game, point: Vector3, intent: Feet.Intent) -> StringName:
	var feet := game.human_feet
	feet.position = Vector3(point.x, 0, point.z)
	feet.intent = intent
	return Game.Shots.resolve(&"hit", 0, point, feet, game.config).kind


func _strokes(check: Callable) -> void:
	var game := Game.new()
	for z: float in [0.9, 2.5, 3.4, 4.5, 6.0]:
		var point := Vector3(0, 2.6, z)
		var smash := _resolve(game, point, Feet.Intent.SMASH)
		check.call(game.config.is_smash(smash), "Holding smashes a high shuttle at %.1f m" % z)
		var tap := _resolve(game, point, Feet.Intent.PLACE)
		check.call(not game.config.is_smash(tap), "A tap never smashes at %.1f m" % z)
		check.call(_resolve(game, point, Feet.Intent.CLEAR) == &"clear", "Up clears at %.1f m" % z)
		check.call(
			_resolve(game, point, Feet.Intent.DROP) in [&"drop", &"net"], "Down drops at %.1f m" % z
		)
		check.call(_resolve(game, point, Feet.Intent.DRIVE) == &"drive", "Drives at %.1f m" % z)
	var any := _resolve(game, Vector3(0, 2.6, 4.5), Feet.Intent.ANY)
	check.call(game.config.is_smash(any), "Space still attacks on its own")


func _low_hold(check: Callable) -> void:
	var game := Game.new()
	for z: float in [0.9, 3.0, 5.0]:
		var point := Vector3(0, 0.6, z)
		check.call(
			_resolve(game, point, Feet.Intent.SMASH) == _resolve(game, point, Feet.Intent.ANY),
			"A low shuttle turns a hold into the usual pick at %.1f m" % z
		)
		check.call(
			_resolve(game, point, Feet.Intent.DRIVE) == _resolve(game, point, Feet.Intent.PLACE),
			"A shuttle too low to drive gets the usual pick at %.1f m" % z
		)


func _feed() -> Game:
	var game := Game.new()
	game.cpu_enabled = false
	var court := Practice.new(game)
	court.prepare_feed(false, true)
	court.launch_feed(Practice.Feed.new(0, game.config.clear.x, game.config.clear.y))
	while game.velocity.y > 0:
		game.step(DT, Vector2.ZERO, 0, &"")
	return game


## Press well before contact, hold, then finish with a swipe.
func _stroke(seconds: float, first: Touch, last: Touch) -> StringName:
	var game := _feed()
	var feet := game.human_feet
	feet.position = game.lineup.target.center
	# The feed falls at about 6 m/s, so this releases near racket height.
	var lead := 2.75 + 6.0 * seconds
	var held := -1.0
	for tick in 600:
		var action := &""
		var swipe := last
		if held < 0.0 and game.bird.y < lead:
			action = &"serve"
			swipe = first
			held = 0.0
		elif held >= 0.0 and held < seconds:
			action = &"hold"
			swipe = first
			held += DT
		elif held >= seconds and held < INF:
			action = &"release"
			held = INF
		game.step(DT, Vector2.ZERO, 0, action, false, false, swipe)
		if feet.stroke != &"" and game.receiver == Game.CPU:
			return feet.stroke
	return &""


func _play(check: Callable) -> void:
	var tap := _stroke(0.05, Touch.HIT, Touch.HIT)
	var smash := _stroke(0.3, Touch.HIT, Touch.HIT)
	check.call(tap not in [&"", &"smash", &"jump_smash", &"half_smash"], "Tap places: %s" % tap)
	check.call(smash in [&"smash", &"jump_smash"], "Hold and release smashes: %s" % smash)
	check.call(_stroke(0.05, Touch.CLEAR, Touch.CLEAR) == &"clear", "A quick flick up clears")
	check.call(_stroke(0.3, Touch.CLEAR, Touch.CLEAR) == &"clear", "A held swipe up clears")
	check.call(_stroke(0.3, Touch.HIT, Touch.DROP) == &"drop", "A late swipe down disguises a drop")
	check.call(_stroke(0.05, Touch.HIT, Touch.DRIVE) == &"drive", "A sideways flick drives")
	check.call(_stroke(0.3, Touch.DRIVE, Touch.DRIVE) == &"drive", "A held sideways swipe drives")


func _defense(check: Callable) -> void:
	for gesture: Touch in [Touch.HIT, Touch.CLEAR]:
		var feet := Feet.new(Game.new().config, 1, 6)
		feet.position = Vector3(0, 0, 4)
		feet.begin_charge(Vector2.ZERO, &"hit", Vector3(0, 1, 3), &"smash", true)
		check.call(feet.swing == &"hit" and not feet.charging, "Defense starts on press")
		var command := Game.Command.new(Vector2.RIGHT * 0.5, 0.5, &"hold")
		command.gesture = gesture
		var target := Game.new().lineup.target
		Game.Lineup.ReturnInput.prepare(
			feet, command, 0, target, Vector3(0, 1, 3), &"smash", DT, false
		)
		check.call(feet.swing_aim == 0.5, "A defensive swing still follows the stick")
		var expected := Feet.Intent.CLEAR if gesture == Touch.CLEAR else Feet.Intent.PLACE
		check.call(feet.intent == expected, "Swipe up lifts a smash even while defending")


func _serves(check: Callable) -> void:
	var game := Game.new()
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.HIT)
	check.call(game.flicking(), "A touch serve starts as a flick")
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.DROP)
	check.call(game.serve_short and not game.flicking(), "Swipe down for a short serve")
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.HIT)
	check.call(game.flicking(), "Move back to return to the flick")
	for tick in 70:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.HIT)
	check.call(not game.serve_short, "Hold for a high serve")
	game.step(DT, Vector2.ZERO, 0, &"release", false, false, Touch.DROP)
	check.call(game.serve_short and not game.flicking(), "A late swipe down shortens the serve")
	for tick in 60:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(game.strokes == 1 and game.hitter == Game.HUMAN, "The short serve is played")
	game.restart()
	check.call(game.human_feet.intent == Feet.Intent.ANY, "A restart clears the last gesture")


## Run left into the shuttle, press Hit and optionally steer. Return the game.
func _run_in(ticks: int, stick: Vector2, gesture := Touch.HIT) -> Game:
	var game := _feed()
	var feet := game.human_feet
	feet.position = game.lineup.target.center + Vector3.RIGHT
	for tick in 24:
		game.step(DT, Vector2.LEFT, -1, &"")
	game.step(DT, Vector2.LEFT, -1, &"serve", false, false, Touch.HIT)
	for tick in ticks:
		game.step(DT, stick, Game.Command.square(stick).x, &"hold", false, false, gesture)
	return game


func _steering(check: Callable) -> void:
	var feet := _run_in(6, Vector2.LEFT).human_feet
	check.call(feet.velocity.x < -1.0 and feet.swing_aim == 0.0, "A quick press keeps running")
	feet = _run_in(6, Vector2.LEFT, Touch.CLEAR).human_feet
	var swiped := feet.velocity.length()
	check.call(
		swiped < _run_in(6, Vector2.LEFT).human_feet.velocity.length(), "A swipe plants at once"
	)
	feet = _run_in(60, Vector2(-0.9, 0.2)).human_feet
	check.call(feet.velocity == Vector3.ZERO, "A hold plants the feet")
	check.call(
		feet.swing_aim == 0.0 and feet.swing_depth == 0.0, "The run into a shot is not an aim"
	)
	feet = _run_in(60, Vector2(0, -1)).human_feet
	check.call(feet.swing_aim == 0.0 and feet.swing_depth == 1.0, "A new direction aims")
	var game := _run_in(60, Vector2.ZERO)
	game.step(DT, Vector2.LEFT, -1, &"hold", false, false, Touch.HIT)
	feet = game.human_feet
	check.call(feet.swing_aim == -1.0, "Centring the stick frees the old direction to aim")
	_follow_through(check)
	_flick(check)
	_serve_grace(check)


# Release a planted clear and keep the stick on the aim through contact.
func _follow_through(check: Callable) -> void:
	for turn in [false, true]:
		var game := _feed()
		var feet := game.human_feet
		feet.position = game.lineup.target.center
		while game.bird.y > 4.2:
			game.step(DT, Vector2.ZERO, 0, &"")
		game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
		for tick in 20:
			game.step(DT, Vector2.RIGHT, 1, &"hold", false, false, Touch.CLEAR)
		game.step(DT, Vector2.RIGHT, 1, &"release", false, false, Touch.CLEAR)
		var planted := feet.position
		for tick in 240:
			if game.receiver == Game.CPU:
				break
			game.step(DT, Vector2(0.95, 0.1), 1, &"", false, false, Touch.CLEAR)
		check.call(
			feet.stroke == &"clear" and feet.position == planted and game.velocity.x > 0,
			"A held aim cannot pull the player away before contact"
		)
		var stick := Vector2.LEFT if turn else Vector2.RIGHT
		for tick in 12:
			game.step(DT, stick, stick.x, &"", false, false, Touch.CLEAR)
		check.call(
			(feet.position == planted) != turn, "Aim lingers after contact unless the stick turns"
		)
		for tick in 24:
			game.step(DT, stick, stick.x, &"", false, false, Touch.CLEAR)
		check.call(
			signf(feet.position.x - planted.x) == stick.x, "The stick moves the player again"
		)


# A flick shorter than the charge threshold still commits a steered shot.
func _flick(check: Callable) -> void:
	for gesture: Touch in [Touch.CLEAR, Touch.DROP, Touch.DRIVE]:
		var game := _feed()
		var feet := game.human_feet
		feet.position = game.lineup.target.center
		while game.bird.y > 3.4:
			game.step(DT, Vector2.ZERO, 0, &"")
		game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
		for tick in 3:
			game.step(DT, Vector2.RIGHT, 1, &"hold", false, false, gesture)
		game.step(DT, Vector2.RIGHT, 1, &"release", false, false, gesture)
		var planted := feet.position
		check.call(feet.swing == &"hit" and not feet.charge_armed, "A flick is not a charge")
		game.step(DT, Vector2.RIGHT, 1, &"", false, false, gesture)
		check.call(feet.position == planted, "A flicked aim does not move the player")
		var ticks := 0
		while game.receiver == Game.HUMAN and ticks < 240:
			game.step(DT, Vector2.RIGHT, 1, &"", false, false, gesture)
			ticks += 1
		check.call(feet.stroke != &"" and feet.position == planted, "A flick plants to contact")
		for tick in 12:
			game.step(DT, Vector2.RIGHT, 1, &"", false, false, gesture)
		check.call(feet.position == planted, "A flicked aim lingers after contact")
	var center := _feed()
	center.human_feet.position = center.lineup.target.center
	center.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	center.step(DT, Vector2.RIGHT, 1, &"release", false, false, Touch.CLEAR)
	for tick in 3:
		center.step(DT, Vector2.ZERO, 0, &"", false, false, Touch.CLEAR)
	check.call(center.human_feet.swing_aim == 1.0, "Letting go after a flick keeps its aim")
	var runner := _run_in(3, Vector2.LEFT, Touch.CLEAR)
	runner.step(DT, Vector2.LEFT, -1, &"release", false, false, Touch.CLEAR)
	var start := runner.human_feet.position.x
	for tick in 6:
		runner.step(DT, Vector2.LEFT, -1, &"", false, false, Touch.CLEAR)
	check.call(runner.human_feet.position.x < start, "A flick on the run keeps running")


# The stick can first move on the release, or on a tap with no hold sample.
func _serve_grace(check: Callable) -> void:
	for holds: int in [0, 20]:
		var game := Game.new()
		var feet := game.human_feet
		game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
		for tick in holds:
			game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.HIT)
		game.step(DT, Vector2.RIGHT, 1, &"release", false, false, Touch.HIT)
		var ticks := 0
		while game.strokes == 0 and ticks < 240:
			game.step(DT, Vector2.RIGHT, 1, &"", false, false, Touch.HIT)
			ticks += 1
		var stand := feet.position
		for tick in 12:
			game.step(DT, Vector2.RIGHT, 1, &"", false, false, Touch.HIT)
		check.call(game.strokes == 1 and feet.position == stand, "Serve aim lingers: %d" % holds)
		for tick in 24:
			game.step(DT, Vector2.RIGHT, 1, &"", false, false, Touch.HIT)
		check.call(feet.position.x > stand.x, "The stick moves the server again")


# Against a smash the reply is already swinging, so the feet stay free.
func _defense_steering(check: Callable) -> void:
	var feet := Feet.new(Game.new().config, 1, 6)
	feet.position = Vector3(0, 0, 4)
	var target := Game.new().lineup.target
	for action: StringName in [&"serve", &"hold"]:
		var command := Game.Command.new(Vector2.LEFT, -1, action)
		command.gesture = Touch.HIT if action == &"serve" else Touch.CLEAR
		Game.Lineup.ReturnInput.prepare(
			feet, command, 0, target, Vector3(0, 1, 3), &"smash", DT, true
		)
		check.call(
			command.movement == Vector2.LEFT and feet.swing_aim == 0.0,
			"Defending on %s keeps the feet moving" % action
		)
		check.call(feet.swing == &"hit" and not feet.steering, "The stick still reads Move")


func _labels(check: Callable) -> void:
	var game := _feed()
	game.human_feet.position = game.lineup.target.center
	var builder := FrameBuilder.new(game)
	var replay := FrameBuilder.Replay.new()
	var names := {
		Touch.HIT: "Smash", Touch.CLEAR: "Clear", Touch.DROP: "Drop", Touch.DRIVE: "Drive"
	}
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	check.call(
		builder.capture(replay, null, null, false, true).stroke == "",
		"A fresh press does not promise a smash"
	)
	for tick in 26:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, Touch.HIT)
	for gesture: Touch in names:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, gesture)
		var label := builder.capture(replay, null, null, false, true).stroke
		check.call(label == names[gesture], "Hit shows %s: %s" % [names[gesture], label])
	_fresh_labels(check)
	_serve_labels(check)
	_other_serve(check)


func _show(builder: FrameBuilder, game: Game, action: StringName, touch: Touch) -> MatchFrame:
	game.step(DT, Vector2.ZERO, 0, action, false, false, touch)
	return builder.capture(FrameBuilder.Replay.new(), null, null, false, true)


# A serve is named even when a tap or a late swipe decides it on release.
func _serve_labels(check: Callable) -> void:
	for late: bool in [false, true]:
		var game := Game.new()
		var builder := FrameBuilder.new(game)
		_show(builder, game, &"serve", Touch.HIT)
		for tick in 70 if late else 0:
			_show(builder, game, &"hold", Touch.HIT)
		var touch := Touch.DROP if late else Touch.HIT
		var label := _show(builder, game, &"release", touch).stroke
		check.call(
			label == ("Short" if late else "Flick"), "The released serve is named: %s" % label
		)


func _other_serve(check: Callable) -> void:
	var game := Game.new()
	game.board.server = Game.CPU
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	var frame := FrameBuilder.new(game).capture(FrameBuilder.Replay.new(), null, null, false, true)
	check.call(game.serve_remaining > 0.0, "The opponent winds up to serve")
	check.call(frame.stroke == "", "The opponent's serve is not named on Hit: %s" % frame.stroke)


# The name follows this press, not the last one, and includes its release.
func _fresh_labels(check: Callable) -> void:
	var game := _feed()
	var feet := game.human_feet
	feet.position = game.lineup.target.center
	var builder := FrameBuilder.new(game)
	_show(builder, game, &"serve", Touch.HIT)
	for tick in 20:
		_show(builder, game, &"hold", Touch.CLEAR)
	feet.cancel_swing()
	check.call(not _show(builder, game, &"serve", Touch.HIT).steering, "A press still moves")
	var frame := _show(builder, game, &"hold", Touch.DRIVE)
	check.call(
		frame.stroke == "Drive" and frame.steering, "A new swipe is named: %s" % frame.stroke
	)
	frame = _show(builder, game, &"release", Touch.DROP)
	check.call(frame.stroke == "Drop", "A swipe on release is named: %s" % frame.stroke)
	feet.cancel_swing()
	_show(builder, game, &"serve", Touch.HIT)
	frame = _show(builder, game, &"release", Touch.DRIVE)
	check.call(frame.stroke == "Drive", "A flick between ticks is named: %s" % frame.stroke)


# Every placement drill must be passable with a stroke on Hit and aim on the stick.
func _drills(check: Callable) -> void:
	for drill in 4:
		var best := 0
		for height: float in [2.4, 2.7]:
			best = maxi(best, _drill(drill, height))
		check.call(best >= 6, "%s work by touch: %d of 8" % [Training.LABELS[drill], best])


func _drill(drill: int, height: float) -> int:
	var game := Game.new(11)
	var training := Training.new(game, drill)
	var gesture: Touch = [Touch.CLEAR, Touch.DROP, Touch.HIT, Touch.CLEAR][drill]
	training.step(DT, Vector2.ZERO, 0, &"serve", false, false, gesture)
	var stage := 0
	for tick in 12000:
		if training.complete:
			break
		var action := &""
		var move := Vector2.ZERO
		if not game.waiting and game.receiver == Game.HUMAN:
			var offset := game.lineup.target.center - game.human
			if Vector2(offset.x, offset.z).length() > 0.1:
				move = Vector2(offset.x, offset.z).limit_length()
			var go := game.velocity.y < 0 and game.bird.y < height
			if stage == 0 and game.velocity.y < 0 and game.bird.y < height + 2.0:
				action = &"serve"
				stage = 1
				move = Vector2.ZERO
			elif stage == 1:
				move = Vector2(signf(training.target.x), 0)
				action = &"release" if go else &"hold"
				stage = 2 if go else 1
		else:
			stage = 0
		training.step(DT, move, move.x, action, false, false, gesture)
	return training.score
