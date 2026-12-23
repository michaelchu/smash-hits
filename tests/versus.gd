extends RefCounted

const App := preload("res://src/app/game.gd")
const Main := preload("res://scenes/game.tscn")
const Game := preload("res://src/simulation/match.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const DT := 1.0 / 120.0


class TestKeys:
	extends App.Dual
	var status := 0

	func poll() -> void:
		if status:
			receive(status)
			status = 0


func run(check: Callable, root: Window) -> bool:
	_inputs(check)
	_dual(check, root)
	_charge(check)
	_duel(check)
	_menus(check, root)
	return true


func _inputs(check: Callable) -> void:
	var keys := Keyboard.new()
	for key: Key in [KEY_D, KEY_W, KEY_C, KEY_LEFT, KEY_DOWN, KEY_Q, KEY_P, KEY_T, KEY_L]:
		keys.capture(_key(key))
	var a := keys.command(0)
	var b := keys.command(1)
	check.call(
		(
			a.sprint
			and not b.sprint
			and a.movement.is_equal_approx(Vector2(1, -1).normalized())
			and b.movement == -a.movement
		),
		"Two players can move independently and diagonally"
	)
	check.call(
		a.action == &"charge_slice" and b.action == &"charge_smash" and a.aim == 1 and b.aim == -1,
		"Each player aims with movement, ignoring the old aim keys"
	)
	check.call(
		keys.command(0).action == &"hold" and keys.command(1).action == &"hold",
		"Each keyboard consumes only one press"
	)
	keys.clear()
	check.call(keys.command(0).movement == Vector2.ZERO, "Pause clears held local movement")


func _charge(check: Callable) -> void:
	var human := Keyboard.Human.new()
	var down := _key(KEY_SPACE)
	var up := _key(KEY_SPACE)
	up.pressed = false
	human.capture(down)
	check.call(human.command().action == &"serve", "Space sends one initial press")
	var repeated := _key(KEY_SPACE)
	repeated.echo = true
	human.capture(repeated)
	check.call(
		human.take_action() == &"hold" and human.take_action() == &"hold",
		"Holding Space never repeats the press"
	)
	human.capture(up)
	check.call(
		human.take_action() == &"release" and human.take_action() == &"", "Space releases once"
	)
	human.capture(down)
	human.capture(up)
	check.call(
		human.take_action() == &"serve" and human.take_action() == &"release",
		"A quick tap preserves both edges"
	)
	human.capture(down)
	human.clear()
	human.capture(up)
	check.call(human.take_action() == &"", "Clearing input discards the press and stray release")
	var shared := Keyboard.new()
	shared.capture(down)
	shared.capture(_key(KEY_ENTER))
	check.call(
		shared.command(0).action == &"serve" and shared.command(1).action == &"serve",
		"Both local players can press Hit"
	)
	shared.capture(up)
	check.call(
		shared.command(0).action == &"release" and shared.command(1).action == &"hold",
		"Mint can release while Gold keeps charging"
	)
	shared.capture(_key(KEY_F))
	shared.capture(_key(KEY_L))
	check.call(
		shared.command(0).action == &"charge_clear" and shared.command(1).action == &"charge_smash",
		"Both players can switch to their own manual shot"
	)
	var release := _key(KEY_ENTER)
	release.pressed = false
	shared.capture(release)
	check.call(
		shared.command(1).action == &"hold", "Releasing the old key cannot release the new charge"
	)
	release.physical_keycode = KEY_L
	shared.capture(release)
	check.call(
		shared.command(1).action == &"release" and shared.command(0).action == &"hold",
		"Only the selected manual key releases its shot"
	)
	shared.clear()
	check.call(shared.command(1).action == &"", "Clearing local play discards the held charge")


func _duel(check: Callable) -> void:
	var game := Game.new(11, null, Game.Board.Format.QUICK, 1, 0, Game.Kind.VERSUS)
	var idle := Command.new()
	var serve := Command.new(Vector2.ZERO, 0.0, &"serve")
	game.step_pair(DT, idle, serve)
	check.call(game.waiting, "Gold cannot serve on Mint's turn")
	game.step_pair(DT, serve, idle)
	var hit := false
	for tick in 260:
		var action: StringName = &""
		if game.reachable(game.cpu) and game.receiver == 1 and game.velocity.y < 0:
			action = &"clear"
			hit = true
		game.step_pair(DT, idle, Command.new(Vector2.ZERO, -1, action))
		if hit:
			break
	check.call(
		hit and game.hitter == 1 and game.velocity.x < 0 and game.velocity.z > 0,
		"Gold can return a serve without tactical AI"
	)
	for tick in 450:
		game.step_pair(DT, idle, idle)
	check.call(game.score == [0, 1] and game.server == 1, "Unreturned Gold clear transfers service")
	game.step_pair(DT, serve, idle)
	check.call(game.waiting, "Mint cannot serve on Gold's turn")
	game.step_pair(game.config.service_windup.y, idle, Command.new(Vector2.ZERO, 0, &"drop"))
	check.call(
		game.serving and game.hitter == 1 and game.launch_speed < 20,
		"Gold can choose short service"
	)
	var a := game.human
	var b := game.cpu
	var moving := Command.new(Vector2.RIGHT, 0.0, &"", true)
	for tick in 34:
		game.step_pair(DT, moving, moving)
	check.call(
		is_equal_approx((game.human - a).length(), (game.cpu - b).length()),
		"Both human players use equal speed"
	)


func _menus(check: Callable, root: Window) -> void:
	var app := Main.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	app._choose(&"multiplayer", 1)
	check.call(app.menu.page == &"multiplayer" and not app.lobby.link, "Menu stays offline")
	app._choose(&"join", 1)
	for digit in "192.168.5.12":
		var input := _key(KEY_0)
		input.unicode = digit.unicode_at(0)
		app._input(input)
	check.call(
		app.lobby.address == "192.168.5.12" and not app.lobby.link,
		"Enter a private address offline"
	)
	app._input(_key(KEY_ESCAPE))
	app._input(_key(KEY_ENTER))
	app._input(_key(KEY_ENTER))
	var court := app.court
	check.call(
		app.mode == &"local" and court.frame.ready and court.frame.versus and not court.link,
		"Enter shared keyboard mode"
	)
	court._unhandled_input(_key(KEY_SPACE))
	court._physics_process(DT)
	for tick in 70:
		court._physics_process(DT)
	check.call(
		court.frame.aiming_serve and court.frame.charge_key == "SPACE" and court.frame.strokes == 0,
		"Mint can hold service beyond the windup"
	)
	var release := _key(KEY_SPACE)
	release.pressed = false
	court._unhandled_input(release)
	for tick in roundi(court.simulation.serve_remaining / DT):
		court._physics_process(DT)
	check.call(court.frame.live and court.frame.strokes == 1, "Mint starts a local match")
	app._input(_key(KEY_ESCAPE))
	check.call(
		app.menu.page == &"pause" and not court.is_physics_processing(), "Local match can pause"
	)
	app.free()


func _key(key: Key) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = true
	return event


func _dual(check: Callable, root: Window) -> void:
	var keys := TestKeys.new()
	keys.receive(1)
	keys.receive(2)
	for code in [0x92, 0xb2, 0x94, 0xb5, 0x99, 0xb9]:
		keys.receive(code)
	for side in 2:
		var cmd := keys.command(side)
		check.call(
			cmd.sprint and cmd.movement == Vector2.UP and cmd.action == &"charge_smash",
			"Both keyboards hold W, Shift and L"
		)
	keys.receive(0x82)
	keys.receive(0x89)
	var mint := keys.command(0)
	var gold := keys.command(1)
	check.call(
		(
			mint.movement == Vector2.ZERO
			and mint.action == &"release"
			and gold.movement == Vector2.UP
			and gold.action == &"hold"
		),
		"One keyboard releases independently"
	)
	keys.clear()
	var app := Main.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	var court := app.court
	keys.state = App.Dual.State.MINT
	court.dual = keys
	app._pair_page()
	app._input(_key(KEY_SPACE))
	check.call(app.menu.page == &"pairing", "Space does not cancel pairing")
	keys.status = 1
	app._physics_process(DT)
	check.call(
		app.menu.paired_count == 1 and app.menu.rows[0].id == &"back",
		"Show Gold's turn before offering Start"
	)
	keys.status = 2
	app._physics_process(DT)
	app._input(_key(KEY_SPACE))
	check.call(
		app.menu.paired_count == 2 and app.menu.rows[0].id == &"start_local" and app.menu.visible,
		"Wait for Start after both keyboards join"
	)
	app._input(_key(KEY_ENTER))
	court._unhandled_input(_key(KEY_SPACE))
	court._physics_process(DT)
	check.call(court.frame.dual and court.simulation.waiting, "Ignore merged keyboard input")
	keys.receive(0x96)
	keys.receive(0x86)
	var game := court.simulation
	var returned := false
	for tick in 320:
		if not returned and game.receiver == 1 and game.velocity.y < 0 and game.reachable(game.cpu):
			returned = true
			keys.receive(0xb7)
			keys.receive(0xa7)
		court._physics_process(DT)
		if court.frame.strokes >= 2:
			break
	check.call(
		court.frame.strokes >= 2 and game.hitter == 1,
		"Mint serves and Gold clears on separate keyboards"
	)
	app._input(_key(KEY_ESCAPE))
	app._choose(&"restart", 1)
	check.call(
		court.frame.ready and court.frame.dual and court.frame.strokes == 0 and court.dual == keys,
		"Restart keeps the keyboard assignment"
	)
	keys.status = 4
	app._physics_process(DT)
	check.call(
		app.menu.page == &"pairing" and not court.is_physics_processing(),
		"Keyboard removal pauses play"
	)
	keys.status = 1
	app._physics_process(DT)
	keys.status = 2
	app._physics_process(DT)
	check.call(
		app.menu.rows[0].id == &"resume" and not court.is_physics_processing(),
		"Wait for Resume after reconnect"
	)
	app._input(_key(KEY_ENTER))
	check.call(
		court.is_physics_processing() and court.simulation == game, "Re-pair resumes the same match"
	)
	app.free()
