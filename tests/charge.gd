extends RefCounted

const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := Game.MAX_INTERVAL
var _keys := Keys.new()


func run(check: Callable, root: Window) -> bool:
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	root.add_child(court)
	court.set_sound(false)
	_backcourt(check, court)
	_cancel(check, court)
	court.free()
	_compare(check)
	return true


func _feed() -> Game:
	var game := Game.new()
	game.cpu_enabled = false
	game.human = Vector3(0, 0, 5.35)
	game.bird = Vector3(0, 2.5, -5)
	game.hit(1, 0, 6.25, 2.05)
	game.step(100 * DT, Vector2.ZERO, 0, &"")
	return game


func _backcourt(check: Callable, court: Court) -> void:
	var game := _feed()
	court.start(game)
	court.view.guide.enabled = false
	var planted := game.human
	_keys._keys([KEY_SPACE, KEY_A, KEY_S, KEY_SHIFT], true)
	for tick in 24:
		court._physics_process(DT)
	var first := court.frame.charge_target
	check.call(
		(
			court.frame.charging
			and court.frame.charge > 0
			and court.frame.charge < 1
			and first.x < 0
			and not court.frame.charge_ready
		),
		"Holding Space shows a charging left target even with the return guide off"
	)
	_keys._keys([KEY_A, KEY_S], false)
	_keys._keys([KEY_D], true)
	for tick in 70:
		court._physics_process(DT)
		if court.frame.charge_ready:
			break
	var target := court.frame.charge_target
	check.call(
		court.frame.charge_ready and court.frame.charge == 1 and target.x > 0 and target.z < 0,
		"Right aim moves the marker and the release cue opens before contact"
	)
	check.call(
		court.view._hud.charge_point.is_equal_approx(court.view.camera.unproject_position(target)),
		"HUD projects the estimated landing through the match camera"
	)
	check.call(
		game.human == planted and game.human_feet.energy == 1 and game.strokes == 1,
		"Aiming and sprinting while planted cannot move the player or spend stamina"
	)
	_keys._keys([KEY_SPACE], false)
	court._physics_process(DT)
	check.call(
		(
			game.human_feet.charge_armed
			and not court.frame.charging
			and not court.view._hud.charge_point.is_finite()
		),
		"Early release queues exactly one return and hides the marker"
	)
	for tick in 36:
		court._physics_process(DT)
		if game.strokes == 2:
			break
	check.call(
		game.human_feet.stroke == &"smash" and not game.human_feet.charge_armed,
		"Continuing to hold the aiming direction cannot pull a queued smash out of reach"
	)
	court._physics_process(DT)
	check.call(game.human.x > planted.x, "Movement resumes after the strike")
	_keys._keys([KEY_SHIFT, KEY_D], false)
	for tick in 180:
		court._physics_process(DT)
		if game.waiting:
			break
	check.call(
		game.strokes == 2 and game.point_contact.distance_to(target) < 0.01,
		"A full charged backcourt return lands within a centimetre of the preview"
	)


func _cancel(check: Callable, court: Court) -> void:
	var game := _feed()
	court.start(game)
	_keys._keys([KEY_SPACE], true)
	for tick in 20:
		court._physics_process(DT)
	check.call(
		court.start_replay() and not court.view._hud.charge_point.is_finite(),
		"Replay hides the charge indicator"
	)
	_keys._keys([KEY_SPACE], false)
	court.stop_replay()
	court._physics_process(DT)
	check.call(
		not game.human_feet.charging and game.human_feet.swing == &"",
		"Releasing in replay cannot trigger a shot on resume"
	)
	_keys._keys([KEY_SPACE], true)
	for tick in 20:
		court._physics_process(DT)
	court.restart()
	_keys._keys([KEY_SPACE], false)
	court._physics_process(DT)
	check.call(
		(
			game.waiting
			and game.strokes == 0
			and game.human_feet.charge_time == 0
			and not court.frame.charging
		),
		"Restart discards a held charge and its release"
	)


func _compare(check: Callable) -> void:
	var fast := _feed()
	var slow := _feed()
	for tick in range(0, 110, 2):
		var action: StringName = (
			&"serve"
			if tick == 0
			else (&"hold" if tick < 70 else (&"release" if tick == 70 else &""))
		)
		fast.step(DT, Vector2.ZERO, 0, action)
		fast.step(DT, Vector2.ZERO, 0, &"hold" if tick < 70 else &"")
		slow.step(DT * 2, Vector2.ZERO, 0, action)
	check.call(
		fast.strokes == 2 and fast.bird == slow.bird and fast.velocity == slow.velocity,
		"Held and released returns agree at 60 and 120 Hz"
	)
	var tap := _feed()
	tap.step(DT * 85, Vector2.ZERO, 0, &"")
	tap.step(DT * 25, Vector2.ZERO, 0, &"hit")
	check.call(
		fast.launch_speed > tap.launch_speed and fast.human_feet.contact == tap.human_feet.contact,
		"Balanced preparation adds pace at identical contact"
	)
