extends RefCounted

const Feet := preload("res://src/simulation/footwork.gd")
const Court := preload("res://src/app/match_controller.gd")
const Game := preload("res://src/simulation/match.gd")
const Keys := preload("res://tests/scene.gd")
const DT := Game.MAX_INTERVAL
var _keys := Keys.new()


func run(check: Callable, root: Window) -> bool:
	_swipe(check)
	var court := preload("res://scenes/matches/singles.tscn").instantiate() as Court
	root.add_child(court)
	court.set_sound(false)
	_fine_steps(check, court)
	_backcourt(check, court)
	for key: Key in [KEY_J, KEY_K, KEY_L, KEY_I, KEY_O, KEY_SPACE]:
		_manual(check, court, key)
	for key: Key in [KEY_L, KEY_SPACE]:
		_jump_while_charging(check, court, key)
		_jump_aim(check, court, key)
	_assisted_jump(check, court)
	_peak_timing(check)
	_jump_limits(check, court)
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


func _jump_while_charging(check: Callable, court: Court, key: Key) -> void:
	var game := _feed()
	game.human = game.lineup.target.center
	court.start(game)
	var feet := game.human_feet
	var selected := &"hit" if key == KEY_SPACE else &"smash"
	_keys._keys([key, KEY_D], true)
	for tick in 48:
		court._physics_process(DT)
	var marker := court.frame.charge_target
	check.call(
		(
			not feet.airborne()
			and feet.charging
			and feet.charge_shot == selected
			and feet.swing_aim == 1
		),
		"Aiming alone does not launch a jump"
	)
	_keys._keys([key, KEY_D], false)
	for tick in 240:
		court._physics_process(DT)
		if game.waiting:
			break
	check.call(
		(
			game.strokes == 2
			and feet.stroke == &"jump_smash"
			and game.point_contact.distance_to(marker) < 0.01
		),
		"Charged %s jumps and lands at its marker" % selected
	)


func _fine_steps(check: Callable, court: Court) -> void:
	var game := _feed()
	court.start(game)
	_keys._keys([KEY_SHIFT, KEY_D], true)
	var sample := court.controls.command()
	check.call(
		sample.fine and sample.aim == 1 and sample.movement == Vector2.RIGHT,
		"Shift preserves full aim"
	)
	for tick in 30:
		court._physics_process(DT)
	var feet := game.human_feet
	var pace := feet.top_speed * game.config.fine_speed_ratio
	check.call(is_equal_approx(feet.velocity.x, pace), "Shift sets fine positioning speed")
	_keys._keys([KEY_SHIFT], false)
	for tick in 24:
		court._physics_process(DT)
	check.call(feet.velocity.x > feet.top_speed, "Release Shift resumes automatic sprint")
	_keys._keys([KEY_SHIFT], true)
	for tick in 20:
		court._physics_process(DT)
	check.call(is_equal_approx(feet.velocity.x, pace), "Shift brakes out of sprint")
	_keys._keys([KEY_D, KEY_SHIFT], false)
	court.restart()


func _backcourt(check: Callable, court: Court) -> void:
	var game := _feed()
	court.start(game)
	court.view.guide.enabled = false
	var planted := game.human
	_keys._keys([KEY_SPACE, KEY_A, KEY_S], true)
	for tick in 24:
		court._physics_process(DT)
	_keys._keys([KEY_SHIFT], true)
	var first := court.frame.charge_target
	check.call(
		(
			court.frame.charging
			and court.frame.charge > 0
			and court.frame.charge < 1
			and first.x < 0
			and court.frame.charge_ready
			and court.frame.jump_available
		),
		"Holding Space shows a charging left target even with the return guide off"
	)
	_keys._keys([KEY_A, KEY_S], false)
	_keys._keys([KEY_D], true)
	for tick in 70:
		court._physics_process(DT)
		if court.frame.charge_ready and not court.frame.jump_available:
			break
	_keys._keys([KEY_SHIFT], false)
	var target := court.frame.charge_target
	check.call(
		court.frame.charge_ready and court.frame.charge == 1 and target.x > 0 and target.z < 0,
		"Waiting past takeoff previews the right-aimed grounded smash"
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
	_keys._keys([KEY_D], false)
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


func _manual(check: Callable, court: Court, key: Key) -> void:
	var game := _feed()
	var name := "SPACE" if key == KEY_SPACE else "%c" % key
	var expected: StringName = Court.Keyboard.ACTIONS[1].get(key, &"smash")
	court.start(game)
	var start := game.human
	_keys._keys([key, KEY_A], true)
	for tick in 24:
		court._physics_process(DT)
	check.call(
		court.frame.charge_key == name and court.frame.charge_target.x < 0,
		"%s previews its shot on the left" % name
	)
	_keys._keys([KEY_A], false)
	_keys._keys([KEY_W, KEY_D], true)
	for tick in 54:
		court._physics_process(DT)
	var marker := court.frame.charge_target
	check.call(
		game.human == start and game.strokes == 1 and court.frame.charge_ready and marker.x > 0,
		"%s plants the feet and allows a diagonal adjustment" % name
	)
	_keys._keys([key, KEY_W, KEY_D], false)
	court._physics_process(DT)
	check.call(
		(
			game.human_feet.charge_armed
			and game.human_feet.swing_depth == 1
			and game.human_feet.swing_aim == 1
		),
		"%s release locks depth and lateral aim" % name
	)
	for tick in 330:
		court._physics_process(DT)
		if game.waiting:
			break
	check.call(
		game.human_feet.stroke == expected and game.strokes == 2,
		"%s keeps the selected stroke" % name
	)
	check.call(
		game.waiting and game.point_contact.distance_to(marker) < 0.01,
		"%s lands at the projected spot" % name
	)


func _assisted_jump(check: Callable, court: Court) -> void:
	for key: Key in [KEY_L, KEY_SPACE]:
		var game := _feed()
		game.human = game.lineup.target.center
		court.start(game)
		court.view.guide.enabled = true
		var feet := game.human_feet
		court._physics_process(DT)
		check.call(
			court.frame.jump_available and not court.frame.jump_queued and feet.in_circle,
			"A high return offers the jump smash"
		)
		_keys._tap(court, key)
		court._physics_process(DT)
		check.call(
			(
				court.frame.jump_queued
				and not court.frame.jump_available
				and not feet.airborne()
				and feet.energy == 1
			),
			"A tap schedules a single takeoff without spending energy early"
		)
		for tick in 140:
			court._physics_process(DT)
			if game.strokes == 2:
				break
		check.call(
			(
				feet.stroke == &"jump_smash"
				and feet.jump_height > 0.98 * feet.stats.motion.jump_height
				and not feet.jump_pending
				and is_equal_approx(
					feet.energy, 1.0 - game.config.jump_cost - game.config.smash_cost
				)
			),
			"Apex contact costs one jump and one smash"
		)
		check.call(
			not court.frame.jump_available and not court.frame.jump_queued,
			"Jump cues clear after contact"
		)
	# Along the edge of the circle, a sub-tick change in contact can put
	# the attack just outside the ordinary automatic selection threshold.
	var wide := Game.new()
	wide.cpu_enabled = false
	wide.bird = Vector3(-2, 2.5, -5)
	wide.hit(1, -2.25, 4.5, 2.05)
	wide.human = wide.lineup.target.center + Vector3.BACK * 0.7
	wide.step(DT, Vector2.ZERO, 0, &"hit")
	wide.step(1.9, Vector2.ZERO, 0, &"")
	check.call(
		wide.human_feet.stroke == &"jump_smash",
		"An accepted jump smash stays an attack at the edge of the ring"
	)


func _jump_limits(check: Callable, court: Court) -> void:
	var game := _feed()
	game.human = game.lineup.target.center
	court.start(game)
	game.step(DT, Vector2.ZERO, 0, &"smash")
	game.human_feet.energy = 0
	court._present(DT)
	check.call(not court.frame.jump_available, "An exhausted receiver gets no jump prompt")
	game.step(DT, Vector2.ZERO, 0, &"")
	check.call(
		not game.human_feet.jump_pending and not game.human_feet.airborne(),
		"A smash cannot schedule an unaffordable jump"
	)
	game.human_feet.energy = 1
	game.step(DT, Vector2.ZERO, 0, &"")
	check.call(game.human_feet.jump_pending, "An available takeoff can be scheduled")
	court.restart()
	check.call(
		not game.human_feet.jump_pending and not court.frame.jump_queued,
		"Restart clears the scheduled jump"
	)
	game.cpu_enabled = false
	game.bird = Vector3(0, 2.5, -5)
	game.hit(1, 0, 1.65, 1.0, &"drop")
	game.human = game.lineup.target.center
	game.step(DT, Vector2.ZERO, 0, &"hit")
	court._present(DT)
	check.call(not court.frame.jump_available, "A short drop does not offer an overhead attack")
	game.step(DT, Vector2.ZERO, 0, &"")
	game.step(0.8, Vector2.ZERO, 0, &"")
	check.call(
		game.strokes == 2 and game.human_feet.energy == 1 and not game.human_feet.airborne(),
		"A low queued Hit preserves the grounded return"
	)


func _peak_timing(check: Callable) -> void:
	var early := Game.new()
	var peak := Game.new()
	for game in [early, peak]:
		game.cpu_enabled = false
		game.bird = Vector3(0, 2.5, -5)
		game.hit(1, 0, 6.25, 2.05)
		game.human = game.lineup.target.center
		if game == peak:
			for tick in 180:
				if game.velocity.y <= 0:
					break
				game.step(DT, Vector2.ZERO, 0, &"")
		game.step(DT, Vector2.ZERO, 0, &"smash")
		for tick in 240:
			game.step(DT, Vector2.ZERO, 0, &"")
			if game.strokes == 2:
				break
		check.call(game.human_feet.stroke == &"jump_smash", "A high smash schedules one jump")
	check.call(
		(
			peak.human_feet.quality > early.human_feet.quality
			and peak.launch_speed > early.launch_speed
		),
		"Timing L at the shuttle apex rewards quality and pace"
	)


func _jump_aim(check: Callable, court: Court, key: Key) -> void:
	for charged in [false, true]:
		var game := _feed()
		var start := game.lineup.target.center
		game.human = start
		court.start(game)
		var feet := game.human_feet
		_keys._keys([key, KEY_A, KEY_S], true)
		for tick in 18 if charged else 3:
			court._physics_process(DT)
		_keys._keys([key, KEY_A, KEY_S], false)
		court._physics_process(DT)
		check.call(
			feet.jump_pending and feet.swing_aim == -1 and feet.swing_depth == -1,
			"A jump keeps diagonal aim on release"
		)
		if charged:
			_keys._keys([KEY_W, KEY_D], true)
			for tick in 60:
				court._physics_process(DT)
				if feet.airborne():
					break
			check.call(
				(
					feet.airborne()
					and game.human == start
					and feet.swing_aim == 1
					and feet.swing_depth == 1
				),
				"Steering a queued charge cannot run out of the circle"
			)
			_keys._keys([KEY_W, KEY_D], false)
			_keys._keys([KEY_A], true)
			court._physics_process(DT)
			_keys._keys([KEY_A], false)
			check.call(
				feet.swing_aim == -1 and feet.swing_depth == 0,
				"Airborne steering replaces the queued aim"
			)
		for tick in 110:
			court._physics_process(DT)
			if game.strokes == 2:
				break
		check.call(
			feet.stroke == &"jump_smash" and game.velocity.x < 0 and game.human == start,
			"The jump smash follows the last direction through contact"
		)


func _swipe(check: Callable) -> void:
	const Touch := Game.Command.Gesture  # gdlint:ignore=constant-name
	var game := _feed()
	var feet := game.human_feet
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	var start := feet.position
	for tick in 26:
		game.step(DT, Vector2(0.5, -0.5), 0.5, &"hold", false, false, Touch.CLEAR)
	check.call(
		(
			feet.charging
			and feet.swing == &""
			and feet.position == start
			and feet.swing_aim == 0.5
			and feet.swing_depth > 0.5
			and feet.intent == Feet.Intent.CLEAR
		),
		"The stick aims a held clear without moving the feet"
	)
	game.step(DT, Vector2(-0.6, 0), -0.6, &"release", false, false, Touch.DROP)
	check.call(
		(
			not feet.charging
			and feet.charge_armed
			and feet.swing == &"hit"
			and feet.swing_aim == -0.6
			and feet.intent == Feet.Intent.DROP
		),
		"Touch release commits the final swipe and aim"
	)
	game = Game.new()
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	game.step(DT, Vector2(0.4, 0), 0.4, &"hold", false, false, Touch.HIT)
	game.step(DT, Vector2(-0.5, -0.5), -0.7, &"release", false, false, Touch.HIT)
	check.call(
		game.serve_aim == -0.7 and game.serve_depth > 0.7,
		"Serve accepts a final aim change on release"
	)
	game.reset_point()
	game.step(DT, Vector2.ZERO, 0, &"serve", false, false, Touch.HIT)
	game.step(DT, Vector2.ZERO, 0, &"", false, false, Touch.HIT)
	check.call(game.waiting and game.strokes == 0, "Cancelled touch cannot launch a serve")
	feet = game.human_feet
	feet.begin_charge(Vector2.ZERO, &"hit", game.bird, &"smash", true)
	check.call(
		not feet.charging and feet.swing == &"hit",
		"Defending a smash starts on press, so holding cannot delay it"
	)
