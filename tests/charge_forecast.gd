extends RefCounted

const Game := preload("res://src/simulation/match.gd")
const Forecast := preload("res://src/presentation/charge_forecast.gd")
const Command := preload("res://src/simulation/player_command.gd")
const DT := Game.MAX_INTERVAL


func run(check: Callable, _root: Window) -> bool:
	_height(check)
	for side in 2:
		_preview(check, side)
		_preview(check, side, PackedInt32Array([7, 3]))
	return true


func _preview(check: Callable, side: int, ids := PackedInt32Array()) -> void:
	var game := Game.new(
		11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.VERSUS, Game.Lineup.Pair.OPEN, ids
	)
	var preview := Forecast.new(game.config)
	var feet := game.lineup.players[side]
	var direction := 1 - 2 * side
	game.waiting = false
	game.receiver = side
	feet.position = Vector3(0, 0, 4 * direction)
	game.bird = feet.position + Vector3.UP * 3.5
	game.velocity = Vector3.DOWN * 6
	check.call(preview.predict(game, side) == Vector3.INF, "Idle players have no shot marker")
	feet.charging = true
	feet.charge_time = 1.0
	feet.swing_aim = -1
	feet.velocity = Vector3.RIGHT * 2
	var original := feet.position
	var bird := game.bird
	var left := preview.predict(game, side)
	check.call(
		left.x < 0 and left.z * direction < 0 and left.y == 0 and preview.seconds > 0,
		"Predict the first high contact on the opposite court"
	)
	feet.swing_aim = 1
	var right := preview.predict(game, side)
	check.call(right.is_finite() and right.x > 0, "Aim changes the projection on the same tick")
	check.call(
		(
			feet.position == original
			and feet.velocity == Vector3.RIGHT * 2
			and feet.charge_time == 1.0
			and game.bird == bird
			and game.strokes == 0
		),
		"The projected shot never advances live motion or consumes a swing"
	)
	feet.position.x = 2.5
	check.call(
		preview.predict(game, side) == Vector3.INF and is_inf(preview.seconds),
		"A shuttle outside planted reach has no predicted landing"
	)
	feet.position = original
	feet.release_charge(game.bird, &"clear")
	var idle := Command.new()
	var aim := Command.new(Vector2.ZERO, 1.0)
	for tick in 360:
		game.step_pair(DT, aim if side == 0 else idle, aim if side == 1 else idle)
		if game.waiting:
			break
	check.call(
		game.waiting and game.strokes == 1 and game.point_contact.distance_to(right) < 0.01,
		"Projected landing matches the released shot after braking"
	)
	game.restart()
	check.call(preview.predict(game, side) == Vector3.INF, "Restart clears the landing estimate")


func _height(check: Callable) -> void:
	var game := Game.new()
	game.waiting = false
	game.receiver = 0
	game.bird = game.human + Vector3.UP * 1.3
	game.velocity = Vector3.DOWN
	var preview := Forecast.new(game.config)
	game.step(DT, Vector2.ZERO, 0, &"charge_smash")
	check.call(
		not preview.predict(game, 0).is_finite(), "A low shuttle cannot advertise a charged smash"
	)
	game.step(DT, Vector2.ZERO, 0, &"charge_clear")
	check.call(
		preview.predict(game, 0).is_finite(), "Switching to clear previews the available lift"
	)
