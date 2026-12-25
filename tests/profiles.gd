extends RefCounted

const Athlete := preload("res://src/presentation/athlete.gd")
const Game := preload("res://src/simulation/match.gd")
const Roster := preload("res://src/players/roster.gd")
const App := preload("res://src/app/game.gd")
const Lockstep := preload("res://src/network/lockstep.gd")
const RelayRoster := preload("res://tools/relay/generate_roster.gd")
const Selection := preload("res://src/players/selection.gd")
const Scene := preload("res://scenes/game.tscn")


func run(check: Callable, root: Window) -> bool:
	var women := 0
	for id in Roster.ALL.size():
		var who := Roster.player(id)
		check.call(
			who.ratings.size() == 8 and who.overall() >= 70, "Complete profile for " + who.title
		)
		for rating in who.ratings:
			check.call(rating >= 1 and rating <= 100, "Ratings in bounds")
		if id < App.Tour.NAMES.size() and id:
			check.call(
				who.title == App.Tour.NAMES[id] and who.style == App.Tour.STYLES[id],
				"Stable tour identity"
			)
		if who.woman:
			women += 1
	check.call(women == 4 and Roster.ALL.size() == 9, "Eight players and Default")
	_international(check, root)
	_career_slots(check, root)
	_trophy_cabinet(check, root)
	_partnerships(check, root)
	_eligibility(check)
	_attributes(check)
	_pairs(check)
	_protocol(check)
	_season(check)
	_hands(check, root)
	_portraits(check, root)
	_menu(check, root)
	return true


func _eligibility(check: Callable) -> void:
	check.call(
		FileAccess.get_file_as_string(RelayRoster.OUTPUT) == RelayRoster.source(),
		"Regenerate relay roster with godot --headless --script tools/relay/generate_roster.gd"
	)
	for seat in 4:
		for id in Roster.ALL.size():
			var classic := id == Roster.CLASSIC
			var woman := Roster.player(id).woman
			check.call(
				(
					Selection.allowed(&"doubles", seat, id)
					and Selection.allowed(&"men", seat, id) == (classic or not woman)
					and Selection.allowed(&"women", seat, id) == (classic or woman)
					and (
						Selection.allowed(&"mixed_man", seat, id)
						== (classic or woman == (seat in [1, 2]))
					)
					and (
						Selection.allowed(&"mixed_woman", seat, id)
						== (classic or woman == (seat in [0, 1]))
					)
				),
				"Open and mixed eligibility for seat %d and profile %d" % [seat, id]
			)


func _game(id: int, other := 0) -> Game:
	return Game.new(
		11,
		null,
		Game.Board.Format.QUICK,
		1,
		0,
		Game.Kind.SINGLES,
		Game.Lineup.Pair.OPEN,
		PackedInt32Array([id, other])
	)


func _shot(game: Game, action: StringName, offset: Vector3) -> Game.Shots.Result:
	var feet := game.human_feet
	return Game.Shots.resolve(action, 0, feet.position + offset, feet, feet.stats.motion)


func _attributes(check: Callable) -> void:
	var classic := _game(0)
	var kit := _game(5)
	var eli := _game(7)
	var rin := _game(1)
	var jae := _game(3)
	var speed := kit.human_feet.stats.motion
	check.call(
		(
			speed.human_speed > classic.config.human_speed
			and speed.braking > classic.config.braking
			and speed.acceleration > classic.config.acceleration
		),
		"Speed and agility affect motion"
	)
	check.call(
		(
			kit.config.human_speed == Game.DEFAULTS.human_speed
			and kit.cpu_feet.stats.motion == kit.config
		),
		"No roster changes leak into shared settings"
	)
	check.call(
		eli.human_feet.stats.motion.jump_height > speed.jump_height, "Jump height is per player"
	)
	var high := Vector3.UP * 2.6
	var clean := _shot(eli, &"smash", high)
	var late := _shot(eli, &"smash", Vector3(1.25, 1.95, 0))
	check.call(
		clean.pace > _shot(rin, &"smash", high).pace and clean.pace > late.pace,
		"Power rewards high balanced smashes"
	)
	var stretch := Vector3(1.2, 1.2, 0)
	check.call(
		_shot(rin, &"clear", stretch).quality > _shot(eli, &"clear", stretch).quality,
		"Defense protects a stretched lift"
	)
	var drift := Vector3(0.6, 1.7, 0)
	for game: Game in [classic, jae]:
		game.human_feet.velocity = Vector3.RIGHT * 4
		game.human_feet.position.z = 1.25
	check.call(
		_shot(jae, &"clear", drift).target_x < _shot(classic, &"clear", drift).target_x,
		"Accuracy reduces running error"
	)
	check.call(
		_shot(jae, &"drop", drift).path.x < _shot(classic, &"drop", drift).path.x,
		"Net play keeps the shuttle tight"
	)
	for game: Game in [classic, rin, eli]:
		var feet := game.human_feet
		feet.exertion = 1.0
		game._finish(Game.Rules.Outcome.DOWN)
		game.reset_point()
	check.call(
		(
			is_equal_approx(classic.human_feet.energy, 0.985)
			and classic.cpu_feet.energy == 1.0
			and rin.human_feet.energy > eli.human_feet.energy
			and is_equal_approx(rin.human_feet.energy, 0.95 + 0.035 * rin.human_feet.stats.recovery)
		),
		"Rest after a demanding point respects stamina"
	)
	check.call(
		rin.human_feet.stats.motion.sprint_drain < eli.human_feet.stats.motion.sprint_drain,
		"Sprint drain varies by athlete"
	)
	classic.human_feet.exertion = 10.0
	classic.lineup.rest(false)
	classic.reset_point()
	check.call(
		classic.human_feet.energy == classic.config.endurance_floor, "Default fatigue has a floor"
	)
	classic.lineup.rest(true)
	classic.reset_point()
	check.call(
		is_equal_approx(classic.human_feet.energy, 0.77), "Default game break restores endurance"
	)
	classic.restart()
	check.call(classic.human_feet.energy == 1.0, "Default restart clears fatigue")
	eli.human_feet.endurance = 0.6
	eli.lineup.rest(true)
	check.call(eli.human_feet.endurance > 0.75, "Game break restores more energy")
	eli.restart()
	check.call(
		eli.human_feet.energy == 1.0 and eli.human_feet.stats.id == 7, "Restart resets fatigue only"
	)
	var rival := _game(5, 1)
	check.call(
		rival.style == Game.Tactics.Style.DEFENDER and rival.difficulty == 1,
		"Named rival style does not alter difficulty"
	)


func _pairs(check: Callable) -> void:
	var ids := PackedInt32Array([3, 4, 7, 6])
	var game := Game.new(
		11,
		null,
		Game.Board.Format.QUICK,
		2,
		0,
		Game.Kind.DOUBLES,
		Game.Lineup.Pair.MIXED_WOMAN,
		ids
	)
	check.call(
		game.lineup.net_specialist(0) == 0 and game.lineup.net_specialist(1) == 3,
		"Skills can reverse mixed front-court preference"
	)
	for i in 4:
		check.call(game.lineup.players[i].stats.id == ids[i], "Independent profiles on both teams")
	game.board.award(1)
	game.reset_point()
	check.call(
		game.server_id == 3 and game.lineup.assigned == 2,
		"Player preferences preserve service rotation"
	)


func _protocol(check: Callable) -> void:
	var hello := Lockstep.hello(27, 0, 2, 7)
	check.call(
		Lockstep.valid_hello(hello) and hello[18] == 2 and hello[19] == 7,
		"Handshake carries profiles"
	)
	hello[19] = 255
	check.call(
		not Lockstep.valid_hello(hello) and Lockstep.hello(27, 0, -1).is_empty(),
		"Unknown profiles rejected"
	)
	var a := _game(1)
	var b := _game(1)
	var swapped := _game(1 | Roster.LEFT)
	check.call(
		Lockstep._state_tag(a) != Lockstep._state_tag(swapped), "Hand is part of the state tag"
	)
	var side := Vector3(0.6, 1.5, 0)
	check.call(
		not _shot(a, &"drive", side).backhand and _shot(swapped, &"drive", side).backhand,
		"Same reach reverses stroke side"
	)
	check.call(
		not Lockstep.valid_hello(Lockstep.hello(27, 0, Roster.LEFT | Roster.RIGHT)),
		"Reject conflicting hands"
	)
	b.human_feet.endurance = 0.8
	check.call(Lockstep._state_tag(a) != Lockstep._state_tag(b), "Fatigue is in comparison state")


func _hands(check: Callable, root: Window) -> void:
	var app := Scene.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	app._choose(&"doubles", 1)
	app._choose(&"lineup", 1)
	_keys(app, [KEY_TAB, KEY_ENTER, KEY_RIGHT, KEY_ENTER])
	var kit := app.menu.cards.portraits.actors[0].kit
	var mesh := kit.skin.mesh
	_keys(app, [KEY_H])
	check.call(
		app.menu.cards.ids[0] == (2 | Roster.LEFT) and kit._off_hand == 1 and kit.skin.mesh == mesh,
		"H changes racket hand without changing the mesh"
	)
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = app.menu.cards._hand_rect(1).get_center()
	app.menu.handle(click)
	check.call(app.menu.cards.ids[1] == Roster.RIGHT, "Click toggles far Default")
	var config := ConfigFile.new()
	app.options.selection.write(config)
	var loaded := Selection.new()
	loaded.read(config)
	check.call(loaded.players(&"mixed_man") == app.menu.cards.ids, "Remember per-seat hands")
	check.call(
		not Selection.allowed(&"mixed_man", 3, 2, app.menu.cards.ids),
		"Hand cannot bypass duplicate check"
	)
	app._choose(&"start", 1)
	var game := app.court.simulation
	check.call(
		game.human_feet.stats.left and not game.cpu_feet.stats.left, "Both hands reach match"
	)
	var replay_kit := app.court.view._actors._human.kit
	var snapshot := app.court.frame.near_pose
	replay_kit.equip(2)
	replay_kit.display(snapshot)
	check.call(
		replay_kit._off_hand == 1 and replay_kit.profile_id == 2,
		"Replay restores hand and identity"
	)
	var offset := Vector3.RIGHT
	check.call(game.service_point(offset).x < game.human_feet.position.x, "Left service point")
	app.court.restart()
	check.call(game.human_feet.stats.left and not game.cpu_feet.stats.left, "Hands survive restart")
	app.free()


func _portraits(check: Callable, root: Window) -> void:
	var app := Scene.instantiate() as App
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	# Cover every uniform, both mixed roles and all eight named profiles.
	var named := [[2, 5, 6, 7], [2, 1, 3, 5], [1, 3, 4, 8], [8, 7, 6, 4], [3, 1, 2, 7]]
	for pair in Roster.KEYS.size():
		app.options.division = (
			Roster.Pair.MIXED_MAN if pair == Roster.Pair.MIXED_WOMAN else pair as Roster.Pair
		)
		app.options.play_as_woman = pair == Roster.Pair.MIXED_WOMAN
		var switched := []
		var defaults := []
		for i in 4:
			switched.append(Roster.toggle(named[pair][i], i))
			defaults.append(Roster.toggle(0, i))
		for ids in [[0, 0, 0, 0], named[pair], switched, defaults]:
			app.options.selection.saved[Roster.KEYS[pair]] = PackedInt32Array(ids)
			app._choose(&"doubles", 1)
			var portraits := app.menu.cards.portraits
			app._choose(&"start", 1)
			var court := app.court.view._actors
			var players: Array[Athlete] = [court._human, court._cpu, court._ally, court._rival]
			for i in 4:
				var live := players[i].kit
				var card := portraits.actors[i].kit
				var label := "%s seat %d" % [Roster.KEYS[pair], i]
				check.call(
					(
						card.profile_id == live.profile_id
						and card._off_hand == live._off_hand
						and card.skin.mesh == live.skin.mesh
					),
					"Portrait model " + label
				)
				check.call(card._jersey == live._original, "Portrait uniform " + label)
				if live._paint and card._paint and (ids[i] or live._classic_model >= 0):
					for key: StringName in [&"jersey", &"complexion", &"hair"]:
						check.call(
							(
								card._paint.get_shader_parameter(key)
								== live._paint.get_shader_parameter(key)
							),
							"Portrait " + String(key) + " " + label
						)
			app._home()
	app.free()


func _keys(app: App, keys: Array[Key]) -> void:
	for code in keys:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = true
		app.menu.handle(event)


func _menu(check: Callable, root: Window) -> void:
	var temp := DirAccess.create_temp("smash-profiles")
	var app := Scene.instantiate() as App
	app.career_path = ""
	app.settings_path = temp.get_current_dir().path_join("profiles.cfg")
	app.options.sound = false
	root.add_child(app)
	app._choose(&"singles", 1)
	_keys(app, [KEY_RIGHT, KEY_ENTER, KEY_RIGHT, KEY_ENTER, KEY_UP])
	check.call(app.menu.cards.seat == 1 and app.menu.page == &"singles", "Navigate singles cards")
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = app.menu.cards.bounds(1).end - Vector2(14, 52)
	app.menu.handle(click)
	_keys(app, [KEY_ESCAPE, KEY_ESCAPE])
	check.call(app.menu.cards.seat == -1 and app.menu.page == &"singles", "Return to settings")
	var restored := App.Options.new()
	restored.restore(app.settings_path)
	check.call(
		restored.lineup(&"singles") == PackedInt32Array([1, 2]),
		"Profiles save per mode and skip duplicates"
	)
	app._choose(&"start", 1)
	check.call(
		app.court.frame.near_pose.profile_id == 1 and app.court.frame.far_pose.profile_id == 2,
		"Both profile IDs reach the view"
	)
	app._home()
	app._choose(&"doubles", 1)
	app._choose(&"lineup", 1)
	_keys(app, [KEY_TAB])
	for key: Key in [KEY_RIGHT, KEY_UP, KEY_LEFT, KEY_TAB]:
		_keys(app, [KEY_ENTER, KEY_RIGHT, KEY_ENTER, key])
	check.call(app.menu.cards.seat == -1, "Tab leaves the court")
	app._choose(&"start", 1)
	check.call(
		app.options.lineup(&"doubles") == PackedInt32Array([2, 3, 1, 5]),
		"Mixed slots filter players on both teams"
	)
	app._home()
	app._choose(&"together", 1)
	app._choose(&"local_lineup", 1)
	app._choose(&"swap_keys", 1)
	_keys(
		app,
		[
			KEY_TAB,
			KEY_RIGHT,
			KEY_ENTER,
			KEY_RIGHT,
			KEY_ENTER,
			KEY_LEFT,
			KEY_UP,
			KEY_ENTER,
			KEY_RIGHT
		]
	)
	check.call(app.menu.cards.ids == PackedInt32Array([0, 3, 1, 0]), "Edit local partner and CPU")
	restored.restore(app.settings_path)
	check.call(
		restored.lineup(&"local_mixed") == PackedInt32Array([0, 1, 3, 0]), "Save local roles"
	)
	app._choose(&"start_local", 1)
	check.call(
		(
			app.court.simulation.lineup.players[2].stats.id == 1
			and app.court.simulation.cpu_feet.stats.id == 3
		),
		"Local cards reach both sides"
	)
	app._home()
	for page: StringName in [&"training", &"tour", &"multiplayer"]:
		app._choose(page, 1)
		if page == &"multiplayer":
			app._choose(&"online_singles", 1)
			app._choose(&"online_player", -1)
		elif page == &"training":
			app._choose(&"players", 1)
			app._choose(&"athlete", -1)
			app._choose(&"confirm_players", 1)
		if page == &"training":
			app._choose(&"drill", 1)
		elif page == &"tour":
			for i in 7:
				_keys(app, [KEY_ENTER])
			app._choose(&"fixture", 1)
			check.call(
				app.court.simulation.cpu_feet.stats.id == app._tour.fixture.athlete_id,
				"Tour assigns the drawn player"
			)
		else:
			app._choose(&"local_singles", 1)
			app._choose(&"start_local", 1)
		check.call(
			(
				app.court.simulation.human_feet.stats.id
				== (Roster.World.choice(0) if page == &"tour" else 8)
			),
			"Profile active in " + String(page)
		)
		app._home()
	app.free()


func _season(check: Callable) -> void:
	var directory := DirAccess.create_temp("profile-season")
	var path := directory.get_current_dir().path_join("season.json")
	var tour := App.Tour.new(27, path)
	var opening := tour.next_match()
	var selected := Roster.World.choice(129)
	check.call(
		not tour.select_player(8) and tour.select_player(selected),
		"Only international entries can start a season"
	)
	check.call(
		(
			tour.record_result(opening.seed_value, 0) == OK
			and not tour.select_player(Roster.World.choice(0))
		),
		"First result locks athlete"
	)
	var saved := App.Tour.new(27, path)
	check.call(
		(
			saved.restore() == OK
			and saved.athlete == selected
			and saved.bracket_lines() == tour.bracket_lines()
		),
		"Saved lineup restores consistently"
	)


func _international(check: Callable, root: Window) -> void:
	const WORLD := Roster.World
	var names := {}
	check.call(WORLD.players.size() == 256, "Two singles divisions")
	for i in WORLD.players.size():
		var p := WORLD.players[i]
		check.call(p.woman == (i >= 128) and not names.has(p.title), "Unique singles identity")
		names[p.title] = true
		check.call(
			p.age >= 18 and p.age <= 34 and p.overall() <= p.potential and p.potential <= 100,
			"Career bounds"
		)
		check.call(
			ResourceLoader.exists("res://assets/flags/%s.svg" % p.association), "Flag supplied"
		)
		check.call(not Roster.valid(WORLD.choice(i)), "No international IDs on the network")
		var field := WORLD.rivals(WORLD.choice(i), 1, 27)
		for id in field:
			check.call(
				field.count(id) == 1 and Roster.player(id).woman == p.woman,
				"Distinct division entrants"
			)
	var temp := DirAccess.create_temp("world-roster")
	var app := Scene.instantiate() as App
	app.career_path = temp.get_current_dir().path_join("world.json")
	app.settings_path = temp.get_current_dir().path_join("profiles.cfg")
	app.options.sound = false
	root.add_child(app)
	app._choose(&"tour", 1)
	for action: StringName in [&"new", &"slot_0", &"division_1", &"country_INA"]:
		app._choose(action, 1)
	_keys(app, [KEY_DOWN, KEY_ENTER, KEY_ENTER, KEY_ENTER])
	var chosen := app.career.athlete
	check.call(Roster.player(chosen).title == "Putri Wulandari", "Browse women's Indonesian roster")
	app._choose(&"bracket", 1)
	var draw := app.menu.draw_view
	var original := draw.matchup
	check.call(
		draw.stage == 0 and original == app.career.path_position(0, 0), "Draw opens on your match"
	)
	_keys(app, [KEY_RIGHT])
	check.call(draw.stage == 1 and draw.matchup == original >> 1, "Follow winner to next round")
	_keys(app, [KEY_LEFT, KEY_DOWN])
	check.call(draw.matchup == (original + 1) % 32, "Browse neighbouring match")
	_keys(app, [KEY_M])
	var opponent_side := draw.side
	_keys(app, [KEY_TAB])
	check.call(draw.side != opponent_side, "Switch players in the bracket")
	_keys(app, [KEY_TAB, KEY_ENTER])
	check.call(
		(
			app.menu.page == &"international"
			and app.menu.athlete_id == app.career.next_match().athlete_id
		),
		"Scout opponent from my path"
	)
	_keys(app, [KEY_ESCAPE])
	check.call(
		app.menu.draw_view == draw and draw.matchup == original, "Return to same draw branch"
	)
	_keys(app, [KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT, KEY_RIGHT])
	check.call(
		draw.first == 2 and draw.stage == 5 and draw.matchup == 0, "Scroll through to the final"
	)
	var wide := Vector2(1733, 900)
	var slot := wide.x / draw.FOOT.size()
	var click := InputEventMouseButton.new()
	click.pressed = true
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = Vector2(slot * 1.25, wide.y - 25)
	draw.input(click, wide)
	check.call(draw.stage == 4, "Wide footer steps back a round")
	click.position = Vector2(slot * 4.5, wide.y - 25)
	draw.input(click, wide)
	check.call(draw.matchup == original, "Wide footer returns to my path")
	click.position = Vector2(wide.x - 20, wide.y - 25)
	check.call(draw.input(click, wide) == &"back", "Wide footer reaches the right edge")
	_keys(app, [KEY_ESCAPE])
	app._choose(&"standings", 1)
	check.call(
		app.menu.tour_panel.choices[4].headline == Roster.player(chosen).title,
		"Highlighted ranking matches the selected player"
	)
	check.call(app.menu.rows[4].title.contains("128 "), "Standings open at rank 128")
	check.call(
		app.menu.rows.size() == 6 and app.menu.rows[5].id == &"back", "Rankings omit the page row"
	)
	var wheel := InputEventMouseButton.new()
	wheel.pressed = true
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	app.menu.handle(wheel)
	check.call(app.menu.rows[2].title.begins_with("1 "), "Scrolling wraps to leaders")
	_keys(app, [KEY_DOWN, KEY_DOWN, KEY_LEFT])
	check.call(app.menu.rows[4].title.contains("128 "), "Keyboard scroll returns to last rank")
	var tap := InputEventScreenTouch.new()
	tap.pressed = true
	tap.position = app.menu.size - Vector2(100, 25)
	app.menu.handle(tap)
	check.call(app.menu.rows[2].title.begins_with("1 "), "Touch footer scrolls rankings")
	_keys(app, [KEY_ESCAPE])
	app._choose(&"fixture", 1)
	var game := app.court.simulation
	game.step(1.0 / 60, Vector2.ZERO, 0, &"serve")
	for tick in 420:
		game.step(1.0 / 60, Vector2.ZERO, 0, &"")
		if game.waiting:
			break
	check.call(game.score != [0, 0], "International rally awards a point")
	game.restart()
	check.call(
		(
			game.human_feet.stats.id == chosen
			and game.cpu_feet.stats.id == app.career.next_match().athlete_id
			and game.score == [0, 0]
		),
		"Restart retains both profiles"
	)
	var saved := App.Tour.new(27, app.career_path)
	check.call(
		(
			app.career.record_result(app.career.next_match().seed_value, 0) == OK
			and saved.restore() == OK
			and saved.athlete == chosen
			and saved.bracket_lines() == app.career.bracket_lines()
		),
		"International season resumes"
	)
	app.free()


func _partnerships(check: Callable, root: Window) -> void:
	const TEAMS := Roster.Teams
	var names := {}
	for p in Roster.World.players:
		names[p.title] = true
	var women := 0
	for p in TEAMS.specialists:
		check.call(not names.has(p.title), "Distinct specialist name")
		names[p.title] = true
		women += int(p.woman)
	check.call(women == 128 and names.size() == 512, "Full professional roster")
	for event in 3:
		var entrants := {}
		for team in 64:
			var id := TEAMS.choice(event, team)
			var a := TEAMS.player(id)
			var b := TEAMS.player(id ^ 1)
			check.call(
				(
					a.association == b.association
					and a.woman == (event == 1)
					and b.woman == (event != 0)
				),
				"Eligible team"
			)
			entrants[a] = true
			entrants[b] = true
			check.call(
				TEAMS.chemistry(id) == TEAMS.chemistry(id ^ 1) and TEAMS.chemistry(id) <= 100,
				"Shared chemistry"
			)
		check.call(entrants.size() == 128, "No repeated athlete within a discipline")
		_pair_match(check, root, event)


func _pair_match(check: Callable, root: Window, event: int) -> void:
	const TEAMS := Roster.Teams
	var temp := DirAccess.create_temp("world-pairs")
	var app := Scene.instantiate() as App
	app.career_path = temp.get_current_dir().path_join("pairs.json")
	app.settings_path = temp.get_current_dir().path_join("profiles.cfg")
	app.options.sound = false
	root.add_child(app)
	app._choose(&"tour", 1)
	for action: StringName in [
		&"new", &"slot_0", StringName("division_" + str(event + 2)), &"country_BEL"
	]:
		app._choose(action, 1)
	_keys(app, [KEY_ENTER, KEY_RIGHT, KEY_DOWN, KEY_DOWN, KEY_ENTER, KEY_ENTER])
	var chosen := TEAMS.choice(event, 63, 1)
	check.call(app.career.athlete == chosen, "Switch pair, division and controlled member")
	var fixture := app.career.next_match()
	app._choose(&"fixture", 1)
	var game := app.court.simulation
	check.call(
		game.kind == Game.Kind.DOUBLES and game.lineup.players.size() == 4, "Tour doubles match"
	)
	for seat in 4:
		var id := game.lineup.players[seat].stats.id
		check.call(
			(
				TEAMS.division(id) == event
				and (
					TEAMS.number(id)
					== TEAMS.number(chosen if seat % 2 == 0 else fixture.athlete_id)
				)
			),
			"Correct doubles seats"
		)
	game.step(1.0 / 60, Vector2.ZERO, 0, &"serve")
	for tick in 3600:
		game.step(1.0 / 60, Vector2.ZERO, 0, &"")
		if game.waiting:
			break
	check.call(game.score != [0, 0], "Doubles rally ends")
	game.restart()
	check.call(
		(
			game.score == [0, 0]
			and game.human_feet.stats.id == chosen
			and game.lineup.players[2].stats.id == (chosen ^ 1)
		),
		"Restart keeps chosen partner"
	)
	var saved := App.Tour.new(27, app.career_path)
	check.call(
		(
			app.career.record_result(fixture.seed_value, 0) == OK
			and saved.restore() == OK
			and saved.athlete == chosen
			and saved.bracket_lines() == app.career.bracket_lines()
		),
		"Resume doubles draw"
	)
	app.free()


func _career_slots(check: Callable, root: Window) -> void:
	var temp := DirAccess.create_temp("tour-slots")
	var app := Scene.instantiate() as App
	app.career_path = temp.get_current_dir().path_join("tour.json")
	app.settings_path = ""
	root.add_child(app)
	var mixed := Roster.Teams.choice(2, 0)
	_actions(
		app,
		"tour new slot_0 division_4 country_CHN entry_%d swap_member review create_slot" % mixed
	)
	_actions(app, "exit_tour tour continue slot_0 resume_slot")
	check.call(
		app.career.athlete == (mixed ^ 1) and app.career.wins == 0,
		"Creation persists the controlled mixed partner before play"
	)
	check.call(app.menu.rows.size() == 4, "Compact World Tour dashboard")
	_keys(app, [KEY_DOWN, KEY_ENTER])
	check.call(app.menu.page == &"centre" and app.menu.rows.size() == 5, "Circuit tournament menu")
	_actions(app, "calendar event_1 back back race back back")
	_keys(app, [KEY_DOWN, KEY_ENTER])
	check.call(
		app.menu.page == &"my_career" and app.menu.rows[0].title == "My partnership",
		"Career menu for doubles"
	)
	_keys(app, [KEY_ESCAPE])
	check.call(app.menu.selected == 2, "Back restores career menu focus")
	_actions(app, "preview skip back back")
	check.call(
		app.career.event_index == 0 and app.menu.page == &"tour",
		"Cancel event skip and review qualification"
	)
	for i in app.career.event_count:
		if i >= 3 or not app.career.eligible:
			_actions(app, "preview skip simulate" if app.career.eligible else "simulate")
			continue
		_actions(app, "preview fixture")
		for point in 11:
			app.court.simulation.board.award(1)
		app._finish(1)
		app._return_to_tour()
		check.call(app.menu.page == &"result", "Display a post-match report")
		_actions(app, "result_draw back after_match")
	check.call(
		app.menu.page == &"summary" and app.career.champions.size() == app.career.event_count,
		"Every event has a champion on season completion"
	)
	check.call(app.menu.rows[3].id == &"event_17", "Season summary opens at the Finals")
	_actions(app, "rollover back")
	check.call(app.career.season == 1, "Cancel season rollover")
	_actions(app, "rollover season exit_tour tour continue slot_0 resume_slot stats history")
	check.call(
		(
			app.career.season == 2
			and app.career.archive.size() == 1
			and app.career.archive[0].losses >= 1
		),
		"Archive survives reload"
	)
	_actions(
		app,
		(
			"back exit_tour tour new slot_1 division_0 all_countries entry_%d review create_slot"
			% Roster.World.choice(0)
		)
	)
	check.call(app.career.athlete == Roster.World.choice(0), "Independent second career")
	_actions(
		app,
		(
			"exit_tour tour new slot_0 division_0 all_countries entry_%d review"
			% Roster.World.choice(0)
		)
	)
	_keys(app, [KEY_ENTER])
	check.call(app.menu.page == &"international", "Replacement defaults to cancel")
	app._home()
	_actions(app, "tour continue slot_0 resume_slot")
	check.call(
		app.career.athlete == (mixed ^ 1) and app.career.season == 2,
		"Cancelled overwrite keeps original slot"
	)
	_actions(app, "exit_tour tour continue slot_1 delete_slot erase")
	check.call(
		(
			FileAccess.file_exists(app.career_path)
			and not FileAccess.file_exists(app.career_path + ".slot2")
		),
		"Only confirmed slot is deleted"
	)
	app.free()


func _trophy_cabinet(check: Callable, root: Window) -> void:
	var temp := DirAccess.create_temp("tour-trophies")
	var app := Scene.instantiate() as App
	app.career_path = temp.get_current_dir().path_join("career.json")
	app.settings_path = ""
	root.add_child(app)
	var mixed := Roster.Teams.choice(2, 0)
	_actions(
		app, "tour new slot_0 division_4 country_CHN entry_%d review create_slot cabinet" % mixed
	)
	check.call(app.menu.rows.size() == 1 and app.menu.page == &"cabinet", "Empty cabinet")
	_actions(app, "back")
	for stage in 6:
		_actions(app, "preview fixture")
		for point in 11:
			app.court.simulation.board.award(0)
		app._finish(0)
		app._return_to_tour()
		if stage < 5:
			check.call(app.menu.page == &"result", "No celebration before a title")
			_actions(app, "after_match")
	check.call(
		app.menu.page == &"celebration" and app.menu.heading == "Champions",
		"Celebrate a doubles title"
	)
	_actions(app, "cabinet award_0 back back back")
	check.call(
		app.menu.page == &"result" and app.career.titles == 1,
		"Replay returns to report without awarding another title"
	)
	_actions(app, "after_match")
	for stage in 4:
		app.career.record_result(app.career.next_match().seed_value, 0)
	_actions(app, "preview fixture")
	for point in 11:
		app.court.simulation.board.award(1)
	app._finish(1)
	app._return_to_tour()
	check.call(app.menu.page == &"result" and app.career.titles == 1, "Runner-up gets no trophy")
	_actions(app, "after_match")
	for event in range(2, app.career.event_count):
		check.call(app.career.skip_event() == OK, "Simulate remaining events")
	check.call(app.career.next_season() == OK, "Archive first trophy")
	_actions(app, "exit_tour tour continue slot_0 resume_slot cabinet")
	check.call(
		(
			app.menu.rows.size() == 2
			and app.menu.rows[0].title == "Auckland International"
			and app.menu.rows[0].value == "Season 1"
		),
		"Archived title survives reload"
	)
	app.free()


func _actions(app: App, sequence: String) -> void:
	for action in sequence.split(" "):
		app._choose(action, 1)
