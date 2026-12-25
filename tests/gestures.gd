extends RefCounted

## Touch gestures on Hit: tap to place, hold to smash, swipe up to clear and
## down to drop.
const Game := preload("res://src/simulation/match.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Human := preload("res://src/controllers/human.gd")
const Practice := preload("res://src/simulation/practice_court.gd")
const Training := preload("res://src/progression/training.gd")
const FrameBuilder := preload("res://src/app/frame_builder.gd")
const DT := 1.0 / 120.0


func run(check: Callable, _root: Window) -> bool:
	_drags(check)
	_strokes(check)
	_low_hold(check)
	_play(check)
	_defense(check)
	_serves(check)
	_labels(check)
	_drills(check)
	return true


func _drags(check: Callable) -> void:
	check.call(Human.swipe(Vector2(0.05, 0.1)) == Vector2.ZERO, "A resting thumb stays neutral")
	check.call(Human.swipe(Vector2(0, 0.4)).y == 0.0, "A small wobble keeps the automatic shot")
	check.call(Human.swipe(Vector2(0, 0.6)).y == 1.0, "Swipe up to clear")
	check.call(Human.swipe(Vector2(0, -0.6)).y == -1.0, "Swipe down to drop")
	check.call(Human.swipe(Vector2(-2, 0.7)) == Vector2(-1, 0), "A long sideways swipe only aims")
	check.call(Human.swipe(Vector2(1, -1)) == Vector2(1, -1), "A diagonal swipe reaches the corner")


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
func _stroke(seconds: float, depth: float, last: float) -> StringName:
	var game := _feed()
	var feet := game.human_feet
	feet.position = game.lineup.target.center
	# The feed falls at about 6 m/s, so this releases near racket height.
	var lead := 2.75 + 6.0 * seconds
	var held := -1.0
	for tick in 600:
		var action := &""
		var swipe := INF
		if held < 0.0 and game.bird.y < lead:
			action = &"serve"
			swipe = depth
			held = 0.0
		elif held >= 0.0 and held < seconds:
			action = &"hold"
			swipe = depth
			held += DT
		elif held >= seconds and held < INF:
			action = &"release"
			swipe = last
			held = INF
		game.step(DT, Vector2.ZERO, 0, action, false, false, swipe)
		if feet.stroke != &"" and game.receiver == Game.CPU:
			return feet.stroke
	return &""


func _play(check: Callable) -> void:
	var tap := _stroke(0.05, 0, 0)
	var smash := _stroke(0.3, 0, 0)
	check.call(tap not in [&"", &"smash", &"jump_smash", &"half_smash"], "Tap places: %s" % tap)
	check.call(smash in [&"smash", &"jump_smash"], "Hold and release smashes: %s" % smash)
	check.call(_stroke(0.05, 1, 1) == &"clear", "A quick flick up clears")
	check.call(_stroke(0.3, 1, 1) == &"clear", "A held swipe up clears")
	check.call(_stroke(0.3, 0, -1) == &"drop", "A late swipe down disguises a drop")


func _defense(check: Callable) -> void:
	for depth: float in [0.0, 1.0]:
		var feet := Feet.new(Game.new().config, 1, 6)
		feet.position = Vector3(0, 0, 4)
		feet.begin_charge(Vector2.ZERO, &"hit", Vector3(0, 1, 3), &"smash", true)
		check.call(feet.swing == &"hit" and not feet.charging, "Defense starts on press")
		var command := Game.Command.new(Vector2.ZERO, 0.5, &"hold")
		command.swipe_depth = depth
		var target := Game.new().lineup.target
		Game.Lineup.ReturnInput.prepare(
			feet, command, 0, target, Vector3(0, 1, 3), &"smash", DT, false
		)
		check.call(feet.swing_aim == 0.5, "A defensive swing still follows the thumb")
		var expected := Feet.Intent.CLEAR if depth > 0 else Feet.Intent.PLACE
		check.call(feet.intent == expected, "Swipe up lifts a smash even while defending")


func _serves(check: Callable) -> void:
	var game := Game.new()
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, 0)
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, 0)
	check.call(game.flicking(), "A touch serve starts as a flick")
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, -1)
	check.call(game.serve_short and not game.flicking(), "Swipe down for a short serve")
	game.step(DT, Vector2.ZERO, 0, &"hold", false, false, 0)
	check.call(game.flicking(), "Move back to return to the flick")
	for tick in 70:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, 0)
	check.call(not game.serve_short, "Hold for a high serve")
	game.step(DT, Vector2.ZERO, 0, &"release", false, false, -1)
	check.call(game.serve_short and not game.flicking(), "A late swipe down shortens the serve")
	for tick in 60:
		game.step(DT, Vector2.ZERO, 0, &"")
	check.call(game.strokes == 1 and game.hitter == Game.HUMAN, "The short serve is played")
	game.restart()
	check.call(game.human_feet.intent == Feet.Intent.ANY, "A restart clears the last gesture")


func _labels(check: Callable) -> void:
	var game := _feed()
	game.human_feet.position = game.lineup.target.center
	var builder := FrameBuilder.new(game)
	var replay := FrameBuilder.Replay.new()
	var names := {0.0: "Smash", 1.0: "Clear", -1.0: "Drop"}
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, 0)
	check.call(
		builder.capture(replay, null, null, false, true).stroke == "",
		"A fresh press does not promise a smash"
	)
	for tick in 26:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, 0)
	for depth: float in names:
		game.step(DT, Vector2.ZERO, 0, &"hold", false, false, depth)
		var label := builder.capture(replay, null, null, false, true).stroke
		check.call(label == names[depth], "Hit shows %s: %s" % [names[depth], label])
	var serving := FrameBuilder.new(Game.new())
	check.call(
		serving.capture(replay, null, null, false, true).can_serve, "Hit is labelled for serving"
	)


# Every placement drill must be passable with one thumb on Hit.
func _drills(check: Callable) -> void:
	for drill in 4:
		var best := 0
		for height: float in [2.4, 2.7]:
			best = maxi(best, _drill(drill, height))
		check.call(best >= 6, "%s work by touch: %d of 8" % [Training.LABELS[drill], best])


func _drill(drill: int, height: float) -> int:
	var game := Game.new(11)
	var training := Training.new(game, drill)
	var depth: float = [1, -1, 0, 1][drill]
	training.step(DT, Vector2.ZERO, 0, &"serve", false, false, depth)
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
			elif stage == 1:
				action = &"release" if go else &"hold"
				stage = 2 if go else 1
		else:
			stage = 0
		training.step(DT, move, signf(training.target.x), action, false, false, depth)
	return training.score
