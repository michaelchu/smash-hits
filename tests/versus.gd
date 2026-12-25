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
	for dual: bool in [false, true]:
		for together: bool in [false, true]:
			_doubles(check, root, dual, together)
	return true


func _inputs(check: Callable) -> void:
	var keys := Keyboard.new()
	for key: Key in [KEY_D, KEY_W, KEY_C, KEY_N, KEY_LEFT, KEY_DOWN, KEY_Q, KEY_P, KEY_T, KEY_L]:
		keys.capture(_key(key))
	var a := keys.command(0)
	var b := keys.command(1)
	check.call(
		(
			not a.sprint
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
	var left := _key(KEY_SHIFT)
	left.location = KEY_LOCATION_LEFT
	var right := _key(KEY_SHIFT)
	right.location = KEY_LOCATION_RIGHT
	keys.capture(left)
	check.call(keys.command(0).fine and not keys.command(1).fine, "Left Shift belongs to WASD")
	keys.capture(right)
	check.call(keys.command(0).fine and keys.command(1).fine, "Simultaneous shared fine steps")
	left.pressed = false
	keys.capture(left)
	check.call(not keys.command(0).fine and keys.command(1).fine, "Right Shift belongs to arrows")
	keys.clear()
	check.call(not keys.command(1).fine, "Pause clears held modifiers")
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
		"Player 1 can release while Player 2 keeps charging"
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
	check.call(game.waiting, "Player 2 cannot serve on Player 1's turn")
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
		"Player 2 can return a serve without tactical AI"
	)
	for tick in 450:
		game.step_pair(DT, idle, idle)
	check.call(
		game.score == [0, 1] and game.server == 1,
		"An unreturned clear by Player 2 transfers service"
	)
	game.step_pair(DT, serve, idle)
	check.call(game.waiting, "Player 1 cannot serve on Player 2's turn")
	game.step_pair(game.config.service_windup.y, idle, Command.new(Vector2.ZERO, 0, &"drop"))
	check.call(
		game.serving and game.hitter == 1 and game.launch_speed < 20,
		"Player 2 can choose short service"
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
	app._choose(&"locals", 1)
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
		"Player 1 can hold service beyond the windup"
	)
	var release := _key(KEY_SPACE)
	release.pressed = false
	court._unhandled_input(release)
	for tick in roundi(court.simulation.serve_remaining / DT):
		court._physics_process(DT)
	check.call(court.frame.live and court.frame.strokes == 1, "Player 1 starts a local match")
	court._unhandled_input(_key(KEY_W))
	court._unhandled_input(_key(KEY_DOWN))
	court._physics_process(DT)
	var near := court.simulation.human_feet
	var far := court.simulation.cpu_feet
	check.call(near.energy == 1 and far.energy == 1, "Small steps preserve energy")
	for tick in 25:
		court._physics_process(DT)
	check.call(near.energy < 1 and far.energy < 1, "Both players sprint automatically on long runs")
	check.call(
		not App.Court.Human.auto_sprint(near, Vector2.DOWN), "Reversing direction stops sprinting"
	)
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
			(
				cmd.fine
				and not cmd.sprint
				and cmd.movement == Vector2.UP
				and cmd.action == &"charge_smash"
			),
			"Both keyboards use Shift for fine steps while holding W and L"
		)
	keys.receive(0x95)
	keys.receive(0x84)
	check.call(keys.command(0).fine, "Other Shift on the same device stays held")
	keys.receive(0x85)
	check.call(not keys.command(0).fine and keys.command(1).fine, "Independent Shift releases")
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
	keys.state = App.Dual.State.PLAYER_1
	court.dual = keys
	app._pair_page()
	app._input(_key(KEY_SPACE))
	check.call(app.menu.page == &"pairing", "Space does not cancel pairing")
	keys.status = 1
	app._physics_process(DT)
	check.call(
		app.menu.paired_count == 1 and app.menu.rows[0].id == &"back",
		"Show Player 2's turn before offering Start"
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
		"Player 1 serves and Player 2 clears on separate keyboards"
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


func _doubles(check: Callable, root: Window, dual: bool, together: bool) -> void:
	var app := Main.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	var court := app.court
	app._choose(&"play", 1)
	app._choose(&"locals", 1)
	app._choose(&"together" if together else &"versus", 1)
	if dual:
		app._choose(&"dual", 1)
	check.call(app.menu.page == (&"dual" if dual else &"local"), "Correct keyboard setup")
	for label: String in ["Men’s Doubles", "Mixed Doubles", "Women’s Doubles", "Open"]:
		check.call(app.menu.rows[1].value == label, "Local lineup " + label)
		if label != "Open":
			app._choose(&"first_keys", 1)
			app._choose(&"second_keys", 1)
			var expected := {
				"Men’s Doubles": [2, 5], "Mixed Doubles": [2, 1], "Women’s Doubles": [1, 3]
			}
			check.call(
				app.lobby.local_profiles == PackedInt32Array(expected[label]),
				"Eligible players for " + label
			)
			app._choose(&"local_lineup", 1)
	app._choose(&"first_keys", 1)
	app._choose(&"second_keys", 1)
	app.menu.handle(_key(KEY_X))
	check.call(
		(
			app.menu.cards.roles[0].to_upper().ends_with("KEYBOARD 2" if dual else "ARROWS")
			and app.menu.cards.ids[0] == 1
		),
		"Swap keyboards preserves distinct player choices"
	)
	var second := 2 if together else 1
	check.call(
		(
			app.menu.cards.roles[second].to_upper().ends_with("KEYBOARD 1" if dual else "WASD")
			and app.menu.cards.ids[second] == 2
		),
		"Court places Player 2 on the correct team"
	)
	if dual:
		court.dual = TestKeys.new()
		court.dual.receive(1)
		court.dual.receive(2)
		app._pair_page()
		check.call(
			app.menu.pair_labels[0].begins_with("Player 2"),
			"Pairing order follows swapped controls"
		)
	app._choose(&"start_local", 1)
	var game := court.simulation
	check.call(
		court.frame.doubles and court.frame.local_second == second and not court.link,
		"Local doubles starts offline"
	)
	court.frame.ally_pose.energy = 0.27
	court.frame.rival_pose.energy = 0.62
	check.call(
		court.frame.energy(2) == 0.27 and court.frame.energy(3) == 0.62,
		"Stamina follows the individual doubles seat"
	)
	court._present(0.0)
	for id in 4:
		var feet := game.lineup.players[id]
		check.call(
			(
				feet.human_controlled == (id in [0, second])
				and feet.stats.id == (1 if id == 0 else (2 if id == second else 0))
			),
			"Only selected seats are human"
		)
	# First device controls Player 2 after the swap.
	if dual:
		court.dual.receive(0x96)
	else:
		court._unhandled_input(_key(KEY_SPACE))
	court._physics_process(DT)
	check.call(game.waiting, "Only the designated server may start")
	if dual:
		court.dual.receive(0x86)
		court.dual.receive(0xb6)
	else:
		var release := _key(KEY_SPACE)
		release.pressed = false
		court._unhandled_input(release)
		court._unhandled_input(_key(KEY_ENTER))
	for tick in 6:
		court._physics_process(DT)
	check.call(
		court.frame.aiming_serve and court.frame.charge_key == ("SPACE" if dual else "ENTER"),
		"Swapped serve uses the correct keyboard"
	)
	if dual:
		court.dual.receive(0xa6)
	else:
		var release := _key(KEY_ENTER)
		release.pressed = false
		court._unhandled_input(release)
	for tick in 160:
		court._physics_process(DT)
		if game.strokes > 0:
			break
	check.call(
		game.hitter == 0 and court.view.guide.visible == (not together),
		"Guide follows the human receiver only"
	)
	if dual:
		court.dual.receive(0x91)
		court.dual.receive(0xb0)
	else:
		court._unhandled_input(_key(KEY_D))
		court._unhandled_input(_key(KEY_LEFT))
	for tick in 5:
		court._physics_process(DT)
	check.call(
		game.human_feet.velocity.x < 0 and game.lineup.players[second].velocity.x > 0,
		"Both humans move independently"
	)
	court.restart()
	check.call(
		court.frame.ready and court.swapped_keys and game.local_second == second,
		"Restart retains local seats and devices"
	)
	game.board.award(1)
	game.board.award(0)
	if not together:
		game.board.award(1)
	game.reset_point()
	check.call(game.server_id == second, "Service rotates to Player 2")
	if dual:
		court.dual.receive(0x96)
	else:
		court._unhandled_input(_key(KEY_SPACE))
	for tick in 4:
		court._physics_process(DT)
	check.call(
		court.frame.aiming_serve and court.frame.charge_key == "SPACE",
		"Player 2 can aim a serve from either team"
	)
	app.free()
