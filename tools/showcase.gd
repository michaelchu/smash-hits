extends SceneTree

## A reproducible, in-engine gameplay recording. Use --fixed-fps 60 and
## --write-movie from a source checkout. Never touch the player's saves.
const Scene := preload("res://scenes/game.tscn")
const Game := preload("res://src/app/game.gd")
const Keyboard := preload("res://tests/scene.gd")
const Report := preload("res://tools/doubles_report.gd")
const DT := 1.0 / 120.0

var app: Game
var court: Game.Court


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	app = Scene.instantiate()
	app.career_path = ""
	app.settings_path = ""
	# A fixed-fps headless dry run can finish long before a real audio mix.
	app.options.sound = DisplayServer.get_name() != "headless"
	root.add_child(app)
	app.set_process_input(false)
	court = app.court
	await _hold(77)
	await _setup(&"singles")
	await _singles()
	if court.simulation.score != [1, 0] or not court.start_replay():
		quit(1)
		return
	await _review()
	await _practice()
	if court.training.score != 1:
		quit(1)
		return
	await _setup(&"doubles")
	await _doubles()
	if court.simulation.score != [1, 0]:
		quit(1)
		return
	app._home()
	app.menu._select(3)
	await _hold(28)
	app._choose(&"tour", 1)
	await _hold(65)
	app._choose(&"bracket", 1)
	await _hold(80)
	app._home()
	app.menu._select(0)
	await _hold(82)
	court.sound.stop_all()
	await _hold(3)
	# SceneTree owns the final title frame until Movie Maker writes it.
	print("Showcase complete")
	quit()


func _hold(frames: int) -> void:
	for i in frames:
		await process_frame


func _setup(mode: StringName) -> void:
	if mode == &"doubles":
		app._home()
		app.menu._select(1)
		await _hold(30)
	app._choose(mode, 1)
	if mode == &"doubles":
		app._choose(&"format", -1)
	await _hold(38)
	app._choose(&"start", 1)
	court.set_physics_process(false)
	court.set_process_unhandled_input(false)
	await _hold(33)


func _singles() -> void:
	court.start(Keyboard.Game.new(Keyboard.RALLY_SEED))
	court.set_physics_process(false)
	var held := []
	var buttons := Game.Court.Human.Buttons.new()
	var shots := {KEY_SPACE: &"serve", KEY_J: &"clear", KEY_K: &"drop", KEY_L: &"smash"}
	for i in 1092 + Keyboard.SERVE_TICKS:
		if Keyboard.RALLY.has(i):
			var next: Array = Keyboard.RALLY[i]
			for key: Key in shots:
				if (key in held) != (key in next):
					buttons.capture(shots[key], key in next)
			held = next
		var action := buttons.take_action()
		var move := Vector2(
			int(KEY_D in held) - int(KEY_A in held), int(KEY_S in held) - int(KEY_W in held)
		)
		var aim := move.x
		court.simulation.step(
			DT,
			move.normalized(),
			aim,
			action,
			Game.Court.Human.auto_sprint(court.simulation.human_feet, move.normalized())
		)
		court._present(DT)
		if i % 2:
			await process_frame
	print("Singles  ", court.simulation.score, "  strokes ", court.frame.strokes)


func _review() -> void:
	var replay := court.replay
	var camera := court.view.camera
	replay.seek(4.6)
	while replay.active:
		if replay.position >= 972:
			camera.select(camera.Angle.OVERHEAD)
		elif replay.position >= 806:
			camera.select(camera.Angle.TRACKING)
			replay.slow = true
		for i in 2:
			if replay.active:
				court._physics_process(DT)
		await process_frame


func _practice() -> void:
	app._home()
	app.menu._select(2)
	await _hold(26)
	app._choose(&"training", 1)
	app.menu._select(4)
	app._choose(&"speed", -1)
	app.menu._select(2)
	await _hold(50)
	app._choose(&"drill", 1)
	court.set_physics_process(false)
	court.set_process_unhandled_input(false)
	await _hold(25)
	for i in 544:
		var action := &"serve" if i == 0 else (&"smash" if i == 338 else &"")
		court.training.step(DT, Vector2.ZERO, -1, action)
		court._present(DT)
		if i % 2:
			await process_frame
	print("Practice  ", court.training.summary())


func _doubles() -> void:
	var bot := Report.PairPlayer.new(120)
	var game := court.simulation
	for i in 1842:
		var action := bot.command(game)
		# Keep the right channel under pressure for the partner to finish.
		if action == &"hit":
			bot.aim = 1.0
		game.step(DT, bot.move, bot.aim, action, bot.sprint)
		court._present(DT)
		if i % 2:
			await process_frame
	print("Doubles  ", game.score, "  strokes ", court.frame.strokes)
