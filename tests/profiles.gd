extends RefCounted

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
	check.call(women == 4 and Roster.ALL.size() == 9, "Eight players and Classic")
	_eligibility(check)
	_attributes(check)
	_pairs(check)
	_protocol(check)
	_season(check)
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
			classic.human_feet.energy == 1.0
			and rin.human_feet.energy > eli.human_feet.energy
			and rin.human_feet.energy < 1.0
		),
		"Rest after a demanding point respects stamina"
	)
	check.call(
		rin.human_feet.stats.motion.sprint_drain < eli.human_feet.stats.motion.sprint_drain,
		"Sprint drain varies by athlete"
	)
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
	b.human_feet.endurance = 0.8
	check.call(Lockstep._state_tag(a) != Lockstep._state_tag(b), "Fatigue is in comparison state")


func _menu(check: Callable, root: Window) -> void:
	var temp := DirAccess.create_temp("smash-profiles")
	var app := Scene.instantiate() as App
	app.career_path = ""
	app.settings_path = temp.get_current_dir().path_join("profiles.cfg")
	app.options.sound = false
	root.add_child(app)
	app._choose(&"singles", 1)
	app._choose(&"players", 1)
	app._choose(&"athlete", -1)
	app._choose(&"back", 1)
	check.call(app.options.lineup(&"singles")[0] == 0, "Back discards edits")
	app._choose(&"players", 1)
	app._choose(&"athlete", 1)
	app._choose(&"slot", 1)
	app._choose(&"athlete", 1)
	app._choose(&"confirm_players", 1)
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
	app._choose(&"mixed", 1)
	app._choose(&"players", 1)
	for i in 4:
		app._choose(&"athlete", 1)
		app._choose(&"slot", 1)
	app._choose(&"confirm_players", 1)
	app._choose(&"start", 1)
	check.call(
		app.options.lineup(&"doubles") == PackedInt32Array([2, 3, 1, 5]),
		"Mixed slots filter players on both teams"
	)
	app._home()
	for page: StringName in [&"training", &"tour", &"multiplayer"]:
		app._choose(page, 1)
		app._choose(&"players", 1)
		app._choose(&"athlete", -1)
		app._choose(&"confirm_players", 1)
		if page == &"training":
			app._choose(&"drill", 1)
		elif page == &"tour":
			app._choose(&"fixture", 1)
			check.call(
				app.court.simulation.cpu_feet.stats.id == app._fixture.athlete_id,
				"Tour assigns the drawn player"
			)
		else:
			app._choose(&"local", 1)
			app._choose(&"start_local", 1)
		check.call(
			app.court.simulation.human_feet.stats.id == 8, "Profile active in " + String(page)
		)
		app._home()
	app.free()


func _season(check: Callable) -> void:
	var directory := DirAccess.create_temp("profile-season")
	var path := directory.get_current_dir().path_join("season.json")
	var tour := App.Tour.new(27, path)
	var opening := tour.next_match()
	tour.select_player(opening.athlete_id)
	check.call(
		(
			tour.next_match().athlete_id == 8
			and " ".join(tour.bracket_lines()).contains("You vs Maya Cruz")
		),
		"Reserve fills the player's old slot"
	)
	check.call(
		tour.record_result(opening.seed_value, 0) == OK and not tour.select_player(8),
		"The first result commits a season lineup"
	)
	var saved := App.Tour.new(27, path)
	check.call(
		(
			saved.restore() == OK
			and saved.athlete == opening.athlete_id
			and saved.bracket_lines() == tour.bracket_lines()
		),
		"Saved lineup restores consistently"
	)
