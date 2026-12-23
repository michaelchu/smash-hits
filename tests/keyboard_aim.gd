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
		"Gold aims deep toward the bottom of the screen"
	)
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
