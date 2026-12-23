extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := 1.0 / 120.0
var _keys := Keys.new()


func run(check: Callable, root: Window) -> bool:
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	court.set_sound(false)
	root.add_child(court)
	var neutral := _return(court, [], KEY_J)
	var arrows := _return(court, [KEY_RIGHT], KEY_J)
	var deep := _return(court, [KEY_D, KEY_W], KEY_J)
	var short := _return(court, [KEY_A, KEY_S], KEY_J)
	check.call(
		neutral == arrows and is_zero_approx(neutral.x),
		"Release centres the swing and arrows have no effect"
	)
	check.call(
		deep.x > 0 and short.x < 0 and deep.y > neutral.y and short.y < neutral.y,
		"WASD diagonals change both placement axes"
	)
	var auto := _return(court, [KEY_D], KEY_SPACE)
	check.call(
		auto.x > 0 and court.simulation.human_feet.stroke == &"smash",
		"Space takes late aim and chooses the stroke at contact"
	)
	var far := _return(court, [KEY_RIGHT, KEY_DOWN], KEY_J, true)
	check.call(
		far.is_equal_approx(Vector3(deep.x, deep.y, -deep.z)),
		"Player 2 aims deep toward the bottom of the screen"
	)
	_serve_aim(check, court)
	_recover(check, court)
	court.free()
	return true


func _return(court: Court, aim: Array, shot: Key, far := false) -> Vector3:
	var mode := Game.Kind.VERSUS if far else Game.Kind.SINGLES
	var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, mode)
	game.waiting = false
	game.receiver = 1 if far else 0
	var feet := game.lineup.players[game.receiver]
	feet.position = Vector3(0, 0, -4 if far else 4)
	game.bird = feet.position + Vector3.UP * 3.3
	game.velocity = Vector3.DOWN * 6
	court.start(game)
	var first := [KEY_LEFT if far else KEY_A, shot]
	_keys._keys(first, true)
	court._physics_process(DT)
	_keys._keys(first, false)
	_keys._keys(aim, true)
	for tick in 20:
		court._physics_process(DT)
		if game.strokes > 0:
			break
	_keys._keys(aim, false)
	return game.velocity


func _recover(check: Callable, court: Court) -> void:
	var game := Game.new()
	court.start(game)
	_keys._keys([KEY_A], true)
	_keys._tap(court, KEY_SPACE)
	_keys._keys([KEY_A], false)
	for tick in roundi(game.serve_remaining / DT):
		court._physics_process(DT)
	check.call(game.velocity.x < 0 and game.serving, "Serve retains lateral aim after release")
	game.receiver = 0
	game.bird = Vector3(0, 6, 2)
	game.velocity = Vector3.ZERO
	game.human_feet.stroke_age = INF
	game.human_feet.velocity = Vector3.LEFT * 3
	_keys._keys([KEY_D], true)
	_keys._tap(court, KEY_J)
	check.call(
		game.human_feet.velocity.x < 0 and game.human_feet.velocity.x > -3,
		"Changing aim brakes existing momentum"
	)
	for tick in 15:
		court._physics_process(DT)
	check.call(
		game.human_feet.velocity.is_zero_approx(), "Aim cannot accelerate the player during a swing"
	)
	court._physics_process(DT)
	_keys._keys([KEY_D], false)
	check.call(
		game.human_feet.velocity.x > 0, "Held direction resumes movement when the swing expires"
	)


func _serve_aim(check: Callable, court: Court) -> void:
	for sample: Vector2i in [
		Vector2i(KEY_SPACE, 1),
		Vector2i(KEY_SPACE, 30),
		Vector2i(KEY_SPACE, 65),
		Vector2i(KEY_K, 65)
	]:
		var key := sample.x
		var duration := sample.y
		var game := Game.new()
		game.cpu_enabled = false
		court.start(game)
		var start := game.human
		_keys._keys([key], true)
		for tick in duration:
			court._physics_process(DT)
			if key == KEY_SPACE and tick in [58, 59]:
				check.call(
					court.frame.flick_serve == (tick == 58) and court.frame.charge_ready,
					"Space switches from flick to high at half a second"
				)
		if duration == 1:
			_keys._keys([key], false)
			court._physics_process(DT)
			check.call(
				game.flicking() and game.serve_shot().path == game.config.flick_serve,
				"A Space tap commits a flick"
			)
			continue
		if duration == 30:
			check.call(
				court.frame.flick_serve and court.frame.charge_key == "SPACE",
				"Flick preview names the primary key"
			)
		var neutral := court.frame.charge_target
		check.call(
			(
				game.strokes == 0
				and game.human == start
				and court.frame.aiming_serve
				and court.frame.charge_ready
				and court.view._hud.charge_point.is_finite()
			),
			"Held serve shows the landing marker without launching"
		)
		_keys._keys([KEY_D, KEY_S], true)
		court._physics_process(DT)
		var shallow := court.frame.charge_target
		_keys._keys([KEY_D, KEY_S], false)
		_keys._keys([KEY_A, KEY_W], true)
		court._physics_process(DT)
		var deep := court.frame.charge_target
		if key == KEY_K:
			check.call(
				not court.frame.flick_serve and -deep.z < game.config.serve.x, "K and W stays short"
			)
		check.call(
			(
				deep.x < neutral.x
				and shallow.x > neutral.x
				and deep.z < neutral.z
				and shallow.z > neutral.z
			),
			"WASD adjusts either serve in both axes"
		)
		_keys._keys([key, KEY_A, KEY_W], false)
		court._physics_process(DT)
		check.call(
			not court.frame.charging and not court.view._hud.charge_point.is_finite(),
			"Release commits the preview and clears the marker"
		)
		for tick in 320:
			court._physics_process(DT)
			if game.waiting:
				break
		check.call(
			(
				game.strokes == 1
				and game.outcome == Game.Rules.Outcome.DOWN
				and game.point_contact.distance_to(deep) < 0.002
			),
			"Released serve lands at the last marker"
		)
