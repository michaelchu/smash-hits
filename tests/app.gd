extends RefCounted

const Game := preload("res://src/app/game.gd")
const Scene := preload("res://scenes/game.tscn")
const DT := 1.0 / 120.0


func run(check: Callable, root: Window) -> bool:
	_touch_pages(check, root)
	var temp := DirAccess.create_temp("smash-app")
	if not temp:
		return false
	var app := Scene.instantiate() as Game
	app.career_path = temp.get_current_dir().path_join("career.json")
	app.settings_path = temp.get_current_dir().path_join("options.cfg")
	root.add_child(app)
	var court := app.court
	check.call(
		app.menu.page == &"home" and not court.is_physics_processing(), "Title holds the court"
	)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	check.call(app.menu.page == &"singles", "Keyboard opens singles setup")
	_press(KEY_DOWN)
	_press(KEY_LEFT)
	_press(KEY_DOWN)
	_press(KEY_LEFT)
	check.call(app.menu.rows[app.menu.selected].value == "Summit Masters", "Court wraps backward")
	var arrow := InputEventScreenTouch.new()
	arrow.pressed = true
	arrow.position = Vector2(1170, 651)
	app._input(arrow)
	check.call(app.menu.venue == 0 and app.menu.cards.seat < 0, "Preview tap wraps to Court 01")
	var venue_click := InputEventMouseButton.new()
	venue_click.button_index = MOUSE_BUTTON_LEFT
	venue_click.pressed = true
	venue_click.position = Vector2(704, 651)
	app._input(venue_click)
	_press(KEY_UP)
	_press(KEY_UP)
	_press(KEY_ENTER)
	check.call(
		not app.menu.visible and court.simulation.board.target == 11 and court.frame.ready,
		"Start a Quick match without leaking the menu button"
	)
	check.call(court.view._court.venue_name == "SUMMIT", "Start on the previewed court")
	# Model a delayed network sample with a call and a stroke still queued.
	court.link = Game.Court.Four.new()
	court._call = &"mine"
	var stroke := InputEventAction.new()
	stroke.action = &"serve"
	stroke.pressed = true
	court.controls.capture(stroke)
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check.call(
		court._call == &"" and court.controls.take_action() == &"" and not app.menu.visible,
		"Focus loss clears pending network calls and shots without pausing"
	)
	court.link = null
	_press(KEY_SPACE)
	court._physics_process(DT)
	_press(KEY_ESCAPE)
	check.call(
		(
			app.menu.page == &"pause"
			and app.menu.visible
			and not court.is_physics_processing()
			and not court.frame.ready
		),
		"Escape pauses an active rally"
	)
	_press(KEY_ENTER)
	check.call(
		court.is_physics_processing() and not app.menu.visible, "Resume returns to the rally"
	)
	_press(KEY_ESCAPE)
	var tap := InputEventScreenTouch.new()
	tap.position = Vector2(app.menu.LEFT + 50, app.menu.FIRST + 25)
	tap.pressed = true
	app._input(tap)
	check.call(
		court.is_physics_processing() and not app.menu.visible,
		"Tapping Resume returns to the rally"
	)
	_press(KEY_M)
	_press(KEY_H)
	check.call(app.options.guide and court.view.guide.enabled, "H leaves the guide unchanged")
	_press(KEY_ESCAPE)
	for step in 3:
		_press(KEY_UP)
	_press(KEY_ENTER)
	check.call(app.menu.page == &"settings", "Open settings during a rally")
	for i in 3:
		_press(KEY_DOWN)
		for step in i + 1:
			_press(KEY_LEFT)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ESCAPE)
	_press(KEY_ENTER)
	_press(KEY_H)
	var config := Game.Options.new()
	config.restore(app.settings_path)
	check.call(
		(
			not config.sound
			and config.effects_volume == 90
			and config.crowd_volume == 80
			and config.ui_volume == 70
			and not config.guide
			and not court.sound_enabled
			and not court.view.guide.enabled
		),
		"Mute and the guide preference persist after resuming and pressing H"
	)
	_press(KEY_ESCAPE)
	_press(KEY_UP)
	_press(KEY_ENTER)
	check.call(app.menu.page == &"home", "Main menu restores title presentation")
	var click := InputEventMouseButton.new()
	click.position = Vector2(app.menu.LEFT + 28, app.menu.FIRST + app.menu.ROW + 15)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	app._input(click)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_TAB)
	check.call(app.menu.rows[app.menu.selected].id == &"players", "Tab jumps to drill setup")
	_press(KEY_DOWN)
	_press(KEY_LEFT)
	_press(KEY_TAB)
	check.call(app.menu.selected == 0, "Tab returns to the highlighted drill")
	_press(KEY_ENTER)
	check.call(
		app.mode == &"training" and court.training != null and court.view.target.visible,
		"Mouse opens practice and the first drill displays a target"
	)
	check.call(court.frame.practice_speed == 0.5, "Training setup selects half speed")
	_press(KEY_SPACE)
	court._physics_process(DT)
	check.call(
		court.frame.live and court.frame.drill == 0 and court.frame.hint.contains("Watch"),
		"Training serves a live feed"
	)
	for attempt in 2:
		for tick in 800:
			court._physics_process(0.1)
			if court.training.complete:
				break
		check.call(not court.frame.summary.is_empty(), "Completed set offers practice controls")
		if attempt == 0:
			_press(KEY_SPACE)
			court._physics_process(DT)
			check.call(court.frame.live and court.frame.summary.is_empty(), "Space repeats the set")
	_press(KEY_ESCAPE)
	check.call(app.menu.page == &"training", "Esc returns to drills after the set")
	_press(KEY_ESCAPE)
	_press(KEY_ESCAPE)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	check.call(app.menu.page == &"careers", "Fresh tour starts at career management")
	for i in 7:
		_press(KEY_ENTER)
	check.call(
		(
			app.menu.page == &"tour"
			and app.career.rank == 128
			and app.career.expanded
			and not app.menu.rows.any(
				func(row: Game.Menu.Entry) -> bool: return row.id == &"players"
			)
		),
		"Tour opens from the title"
	)
	_press(KEY_ENTER)
	check.call(app.menu.page == &"preview", "Match preview before launch")
	_press(KEY_ENTER)
	check.call(
		(
			app.mode == &"tour"
			and court.competition
			and not court.view.target.visible
			and court.training == null
		),
		"A tour fixture restores normal scoring"
	)
	_press(KEY_F)
	_press(KEY_C)
	_press(KEY_V)
	court._physics_process(DT)
	check.call(
		(
			court.simulation.board.target == 11
			and court.simulation.difficulty == app._tour.fixture.difficulty
		),
		"Competition settings stay locked"
	)
	for point in 10:
		court.simulation.board.award(1)
	court.simulation.reset_point()
	_press(KEY_R)
	court._physics_process(DT)
	check.call(court.simulation.score == [0, 10], "Career cannot restart during play")
	_press(KEY_SPACE)
	for i in 390:
		court._physics_process(DT)
	check.call(
		(
			app.career.losses == 1
			and court.simulation.board.winner == 1
			and FileAccess.file_exists(app.career_path)
		),
		"A completed fixture saves automatically once"
	)
	_press(KEY_SPACE)
	check.call(app.menu.page == &"result", "Match report follows play")
	_press(KEY_ENTER)
	var saved := Game.Tour.new(27, app.career_path)
	check.call(
		(
			app.menu.page == &"tour"
			and saved.restore() == OK
			and saved.losses == 1
			and saved.event_index == 1
		),
		"Reopen exactly the next event"
	)
	_press(KEY_ESCAPE)
	_press(KEY_ESCAPE)
	_press(KEY_UP)
	_press(KEY_UP)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	check.call(
		(
			app.mode == &"doubles"
			and court.frame.doubles
			and court.view._actors._ally.visible
			and court.view._actors._rival.visible
		),
		"Start a four-player doubles match from the menu"
	)
	var box: MeshInstance3D = court.view._court._service_box
	check.call(
		(
			is_equal_approx(box.scale.x, court.simulation.config.doubles_half_width)
			and is_equal_approx(box.scale.z, 3.96)
		),
		"Doubles shows the wider and shorter service box"
	)
	_press(KEY_SPACE)
	for tick in 255:
		court._physics_process(DT)
		if court.frame.strokes >= 2:
			break
	check.call(
		court.frame.strokes >= 2 and court.frame.hitter != 0, "CPU returns the doubles serve"
	)
	_press(KEY_ESCAPE)
	_press(KEY_UP)
	_press(KEY_ENTER)
	check.call(
		not court.view._actors._ally.visible and not court.view._actors._rival.visible,
		"Title hides both doubles partners"
	)
	_mixed(app, check)
	_practice_rally(app, check)
	_shared_controls(app, check)
	_save_retry(app, check, temp)
	app.free()
	_browser(root, check)
	return true


func _mixed(app: Game, check: Callable) -> void:
	var court := app.court
	var actors := court.view._actors
	var mint := actors._human
	var blue := actors._ally
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_RIGHT)
	check.call(
		app.menu.heading == "Mixed Doubles" and app.menu.rows[2].id == &"play_as_woman",
		"Mixed lineup exposes both players"
	)
	_press(KEY_DOWN)
	_press(KEY_RIGHT)
	check.call(blue.visible and not mint.visible, "The selected player appears in the preview")
	_press(KEY_ESCAPE)
	check.call(mint.visible and not blue.visible, "Leaving setup restores the original portrait")
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	check.call(
		(
			court.frame.mixed
			and court.frame.human_blue
			and actors._human == blue
			and actors._ally == mint
		),
		"Player 3 plays with Player 1"
	)
	_press(KEY_SPACE)
	for tick in 255:
		court._physics_process(DT)
		if court.frame.strokes >= 2:
			break
	check.call(court.frame.strokes >= 2 and court.start_replay(), "Mixed rally can be replayed")
	check.call(
		court.replay.current().human_blue and actors._human == blue,
		"Replay preserves the selected athlete"
	)
	court.stop_replay()
	_press(KEY_R)
	court._physics_process(DT)
	check.call(
		court.frame.ready and court.frame.mixed and actors._human == blue,
		"Restart retains the mixed lineup"
	)
	app._home()
	check.call(
		actors._human == mint and mint.visible and not blue.visible, "Restore the title athlete"
	)
	app._choose(&"doubles", 1)
	app._choose(&"play_as_woman", 1)
	app._choose(&"start", 1)
	check.call(
		court.frame.mixed and actors._human == mint and blue.visible,
		"Player 1 can play with Player 3 in mixed doubles"
	)
	app._home()
	app._choose(&"singles", 1)
	app._choose(&"start", 1)
	check.call(not court.frame.mixed and not blue.visible, "Mixed options stay out of singles")
	app._home()


func _practice_rally(app: Game, check: Callable) -> void:
	var court := app.court
	for mode: StringName in [&"singles", &"doubles", &"doubles"]:
		app._choose(&"practice", 1)
		app._choose(&"free", 1)
		app._choose(mode, 1)
		check.call(app.menu.rows[app.menu.selected].id == &"practice_rally", "Practice entry")
		for row in app.menu.rows:
			check.call(row.id != &"format", "No scoring controls during free rally")
		_press(KEY_ENTER)
		var game := court.simulation
		check.call(
			court.frame.rally_practice and court.frame.doubles == (mode == &"doubles"),
			"Practice starts on chosen court"
		)
		_press(KEY_SPACE)
		for tick in 480:
			court._physics_process(DT)
			if court.frame.strokes >= 2:
				break
		check.call(
			court.frame.strokes == 2 and game.incoming_stroke() in [&"lift", &"clear", &"drop"],
			"Practice partner returns the serve"
		)
		for tick in 1200:
			court._physics_process(DT)
			if game.waiting and game.pause == 0.0:
				break
		check.call(
			court.frame.best_rally >= 2 and court.frame.strokes == 0,
			"Best rally survives a new serve"
		)
		_press(KEY_ESCAPE)
		check.call(app.menu.page == &"pause", "Esc still pauses between free rallies")
		_press(KEY_ESCAPE)
		for rally in 35:
			game.board.award(0)
		check.call(
			not game.board.game_over and game.board.history.is_empty() and game.board.winner == -1,
			"Practice continues beyond the score cap"
		)
		court.restart()
		check.call(
			court.frame.rally_practice and court.frame.ready and court.frame.best_rally == 0,
			"Restart clears practice record"
		)
		app._home()
		if mode == &"doubles":
			app.options.change(&"lineup", 1)


func _shared_controls(app: Game, check: Callable) -> void:
	app._choose(&"multiplayer", 1)
	app._choose(&"join", 1)
	_press(KEY_ENTER)
	check.call(
		app.menu.selected == 1 and not app.lobby.link, "Enter selects Connect before joining"
	)
	var click := InputEventMouseButton.new()
	click.position = Vector2(app.menu.LEFT + 300, app.menu.FIRST + 12)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	app._input(click)
	var digit := InputEventKey.new()
	digit.keycode = KEY_1
	digit.unicode = "1".unicode_at(0)
	digit.pressed = true
	app._input(digit)
	check.call(
		app.lobby.address == "1" and app.menu.selected == 0,
		"A mouse click in the address field keeps keyboard focus"
	)
	_press(KEY_ESCAPE)
	app._choose(&"locals", 1)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	_press(KEY_SPACE)
	app.court._physics_process(DT)
	app.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check.call(
		app.menu.page == &"pause" and not app.court.is_physics_processing(),
		"Leaving a shared match pauses play before another shot"
	)
	app._choose(&"help", 1)
	check.call(
		(
			app.menu.page == &"help"
			and app.menu.guide.shared
			and Game.Menu.Help.shot_keys(&"drop") == ["K", "G", "K"]
			and Game.Menu.Help.shot_keys(&"serve") == ["Space", "Space", "Enter"]
		),
		"Pause help shows both players' live controls"
	)
	_press(KEY_ESCAPE)
	app._choose(&"settings", 1)
	check.call(Game.Court.Keyboard.ACTIONS[0][KEY_H] == &"smash", "Local H stays assigned to Smash")
	_press(KEY_ESCAPE)
	app._choose(&"home", 1)
	app._choose(&"local", 1)
	app._choose(&"help", 1)
	var back := InputEventMouseButton.new()
	back.position = Game.Menu.Help.BACK.get_center()
	back.button_index = MOUSE_BUTTON_LEFT
	back.pressed = true
	app._input(back)
	check.call(app.menu.page == &"local", "Help returns to the keyboard setup")
	app._home()
	app._choose(&"help", 1)
	_press(KEY_RIGHT)
	check.call(
		app.menu.guide.tab == 1 and not app.menu.guide.shared,
		"Home help defaults to standard and navigates to shots"
	)
	_press(KEY_RIGHT)
	check.call(app.menu.guide.tab == 2, "Replay shortcuts have a dedicated tab")
	check.call(app.menu.heading == "How to play", "Returning home restores standard help")


func _press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()


func _save_retry(app: Game, check: Callable, temp: DirAccess) -> void:
	# Simulate an unavailable save location and restore it for the retry.
	app.career_path = temp.get_current_dir().path_join("season/tour.json")
	temp.make_dir("season")
	app._choose(&"tour", 1)
	for i in 7:
		_press(KEY_ENTER)
	temp.rename("season", "offline")
	app._choose(&"fixture", 1)
	for point in 10:
		app.court.simulation.board.award(1)
	app.court.simulation.reset_point()
	_press(KEY_SPACE)
	for tick in 390:
		app.court._physics_process(DT)
	_press(KEY_ESCAPE)
	check.call(
		(
			app.menu.page == &"problem"
			and app.menu.rows[1].title == "Leave without saving"
			and app.career.losses == 0
		),
		"Escape cannot silently discard an unsaved tour result"
	)
	_press(KEY_ESCAPE)
	app._choose(&"home", 1)
	check.call(app.menu.page == &"problem", "The pause menu preserves a failed save too")
	temp.rename("offline", "season")
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	var restored := Game.Tour.new(27, app.career_path)
	check.call(
		app.menu.page == &"tour" and restored.restore() == OK and restored.losses == 1,
		"Retry writes the outstanding tour fixture exactly once"
	)


func _browser(root: Window, check: Callable) -> void:
	var app := Scene.instantiate() as Game
	app.menu.browser = true
	app.settings_path = ""
	app.career_path = ""
	app.options.sound = false
	root.add_child(app)
	check.call(app.menu.rows.back().id == &"help", "Web title omits desktop quit")
	app._choose(&"multiplayer", 1)
	check.call(
		(
			app.menu.rows.size() == 3
			and app.menu.rows[0].id == &"online_singles"
			and app.menu.rows[1].id == &"online_doubles"
			and app.menu.rows[2].id == &"back"
		),
		"Web offers private rooms without LAN"
	)
	app._choose(&"host", 1)
	check.call(
		app.menu.page == &"multiplayer" and app.lobby.link == null, "Web cannot start LAN hosting"
	)
	_doubles_room(app, check)
	_private_rooms(app, check)
	app._choose(&"locals", 1)
	_press(KEY_ENTER)
	check.call(
		app.menu.rows[-2].id == &"help" and app.menu.details.is_empty(),
		"Shared controls are available in How to play"
	)
	_press(KEY_ENTER)
	check.call(app.mode == &"local" and app.court.frame.ready, "Web keeps shared keyboard play")
	app._home()
	app._choose(&"singles", 1)
	_press(KEY_ENTER)
	_press(KEY_SPACE)
	for tick in 255:
		app.court._physics_process(DT)
	check.call(app.court.frame.strokes >= 2, "Web singles reaches a CPU return")
	_press(KEY_T)
	_press(KEY_P)
	check.call(
		app.court.replay.active and app.court.replay.frozen, "P freezes web replay without exiting"
	)
	_press(KEY_P)
	check.call(app.court.replay.active and not app.court.replay.frozen, "P resumes web replay")
	_press(KEY_T)
	check.call(not app.court.replay.active and not app.menu.visible, "T exits web replay")
	_press(KEY_T)
	_press(KEY_ESCAPE)
	check.call(not app.court.replay.active and not app.menu.visible, "Escape exits web replay")
	_press(KEY_P)
	check.call(
		app.menu.page == &"pause" and not app.court.is_physics_processing(),
		"P pauses without leaving browser fullscreen"
	)
	_press(KEY_P)
	_press(KEY_R)
	app.court._physics_process(DT)
	check.call(
		(
			app.court.is_physics_processing()
			and app.court.frame.ready
			and app.court.frame.strokes == 0
		),
		"P resumes and R resets web play"
	)
	app.free()


func _doubles_room(app: Game, check: Callable) -> void:
	app._choose(&"online_doubles", 1)
	check.call(
		app.menu.page == &"doubles_online" and not app.lobby.link, "Doubles opens without a socket"
	)
	app._choose(&"join_room", 1)
	check.call(
		app.menu.subtitle.contains("doubles"), "Joining a doubles game uses its own code entry"
	)
	app.lobby.code = "FEATHR"
	app.lobby.problem("Doubles room not found")
	check.call(
		(
			app.menu.page == &"join_room"
			and app.menu.rows[0].warning.begins_with("Invalid room code (FEATHR)")
		),
		"Unknown doubles code stays in doubles"
	)
	_press(KEY_ESCAPE)
	check.call(
		app.menu.page == &"doubles_online" and app.menu.selected == 1,
		"Back restores Join room in online doubles"
	)
	var room := Game.Court.Four.new()
	room.online = true
	room.room_code = "FEATHR"
	room.side = 0
	room.host_seat = 0
	room.humans = 3
	room.profiles = PackedInt32Array([0, 1, 0, 0])
	room.status = ""
	room.division = Game.Simulation.Lineup.Pair.MIXED_MAN
	app.lobby.link = room
	app.lobby.refresh_room()
	check.call(
		(
			app.menu.page == &"four"
			and app.menu.heading.contains(room.room_code)
			and app.menu.rows[-2].id == &"copy_invite"
		),
		"Doubles invite visible"
	)
	check.call(app.menu.rows[0].id == &"ready", "Host cannot launch before ready")
	check.call(
		app.lobby.doubles._next_profile(room, 1) == 2,
		"Mixed profile skips taken and incompatible athletes"
	)
	room.ready_mask = 3
	app.lobby.refresh_room()
	check.call(app.menu.rows[0].id == &"begin", "Host can launch with two ready humans")
	app._choose(&"seats", 1)
	check.call(
		app.menu.rows[4].id == &"reserve" and app.menu.rows.size() == 7,
		"Only vacant seats have CPU controls"
	)
	_press(KEY_ESCAPE)
	check.call(app.menu.page == &"four" and not room.ended, "Seat picker returns to room")
	room.host_seat = 1
	room.swaps[1] = 0
	app.lobby.refresh_room()
	check.call(
		app.menu.rows.size() == 6 and app.menu.room.notice.contains("swap"),
		"Host migration removes settings and shows swap offer"
	)
	_press(KEY_ESCAPE)
	check.call(
		room.ended and not app.lobby.link and app.menu.page == &"doubles_online",
		"Leaving closes the room"
	)


func _private_rooms(app: Game, check: Callable) -> void:
	_press(KEY_ESCAPE)
	_press(KEY_UP)
	_press(KEY_ENTER)
	_press(KEY_DOWN)
	_press(KEY_DOWN)
	_press(KEY_RIGHT)
	check.call(
		(
			app.menu.page == &"singles_online"
			and app.menu.selected == 2
			and app.menu.rows[3].id == &"online_hand"
		),
		"Player changes keep focus in singles setup"
	)
	_press(KEY_UP)
	_press(KEY_UP)
	_press(KEY_ENTER)
	var name := Game.Menu.Roster.player(app.lobby.athlete).title
	check.call(
		(
			app.menu.page == &"create_room"
			and app.lobby.athlete != 0
			and app.menu.subtitle.contains(name)
			and not app.lobby.link
		),
		"Online setup uses the saved multiplayer athlete before opening a socket"
	)
	var previous := app.lobby.format
	_press(KEY_DOWN)
	_press(KEY_RIGHT)
	check.call(
		app.menu.page == &"create_room" and app.lobby.format != previous and not app.lobby.link,
		"Changing the room format stays in online setup"
	)
	_press(KEY_ESCAPE)
	_press(KEY_DOWN)
	_press(KEY_ENTER)
	_press(KEY_ENTER)
	check.call(
		app.menu.page == &"join_room" and not app.lobby.link and app.menu.selected == 0,
		"An empty join code cannot create a room"
	)
	var click := InputEventMouseButton.new()
	click.position = Vector2(app.menu.LEFT + 50, app.menu.FIRST + app.menu.ROW + 20)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	app._input(click)
	check.call(app.menu.rows[1].disabled and app.menu.selected == 0, "Empty Connect ignores clicks")
	_press(KEY_P)
	for letter in "1a0bI2O34z":
		var key := InputEventKey.new()
		key.unicode = letter.unicode_at(0)
		key.keycode = letter.to_upper().unicode_at(0) as Key
		key.physical_keycode = key.keycode
		key.pressed = true
		app._input(key)
	check.call(
		app.lobby.code == "PAB234" and app.menu.rows[0].value == "PAB234",
		"Codes allow P, normalize case, omit ambiguous symbols and stop at six characters"
	)
	_press(KEY_DOWN)
	check.call(app.menu.selected == 1, "A complete code enables Connect")
	click.position = Vector2(app.menu.LEFT + 300, app.menu.FIRST + 20)
	app._input(click)
	_press(KEY_BACKSPACE)
	_press(KEY_DOWN)
	check.call(app.menu.rows[1].disabled and app.menu.selected == 2, "Skip incomplete Connect")
	_press(KEY_UP)
	_press(KEY_ENTER)
	check.call(
		app.menu.selected == 0 and app.lobby.code == "PAB23" and not app.lobby.link,
		"Incomplete room codes return focus to the input without sending"
	)
	_press(KEY_4)
	app.lobby.problem("Room not found")
	check.call(
		(
			app.menu.page == &"join_room"
			and app.menu.rows[0].warning.begins_with("Invalid room code (PAB234)")
			and app.menu.rows[1].disabled
		),
		"Unknown code leaves an empty retry field"
	)
	_press(KEY_P)
	check.call(
		app.lobby.code == "P" and app.menu.rows[0].warning.is_empty(), "Typing clears the rejection"
	)
	_press(KEY_ESCAPE)
	check.call(app.lobby.code.is_empty(), "Leaving the join screen clears its code")
	check.call(
		(
			Game.Lobby.invite_url("https://example.org/", "PAB234")
			== "https://example.org/join/PAB234"
		),
		"Share links contain only the room code"
	)
	app.lobby.join_invite("#join/singles/INVALID")
	check.call(
		not app.lobby.link and app.menu.page == &"disconnected", "Bad invites never open a socket"
	)
	_press(KEY_P)
	var link := Game.Lobby.Session.new()
	app.lobby.link = link
	link.room_code = "PAB234"
	link.status = "Waiting for a player"
	app.lobby.refresh_room()
	check.call(
		(
			app.menu.page == &"connecting"
			and app.menu.heading.contains(link.room_code)
			and app.menu.rows[0].id == &"copy_invite"
		),
		"The waiting screen shows the private invite code"
	)
	app.lobby._copy_result([], link.room_code, true)
	check.call(
		app.menu.rows[0].value == "Copied!" and not link.ended,
		"Copy confirms without leaving the room"
	)
	_press(KEY_P)
	check.call(
		app.menu.page == &"multiplayer" and link.ended and not app.lobby.link,
		"Cancelling a room closes the session"
	)
	app.lobby.problem("Room expired")
	check.call(
		app.menu.page == &"disconnected" and app.menu.subtitle == "Room expired",
		"Room errors reach players"
	)
	_press(KEY_ENTER)


func _touch_pages(check: Callable, root: Window) -> void:
	var app := Scene.instantiate() as Game
	app.settings_path = ""
	app.career_path = ""
	root.add_child(app)
	var tap := InputEventScreenTouch.new()
	tap.index = 7
	tap.pressed = true
	tap.position = Vector2(160, Game.Menu.FIRST + Game.Menu.ROW * 3 + 20)
	app._input(tap)
	check.call(app.menu.page == &"settings", "Touch opens settings with a nonzero finger ID")
	var sound := app.options.sound
	tap.position = Vector2(160, Game.Menu.FIRST + 20)
	app._input(tap)
	tap.pressed = false
	app._input(tap)
	check.call(app.options.sound != sound, "A tap changes a setting exactly once")
	app._home()
	tap.pressed = true
	for page: StringName in [&"play", &"solo", &"singles"]:
		app._input(tap)
		check.call(app.menu.page == page, "Tap opens " + String(page))
	var player := app.menu.cards.ids[0]
	tap.position = app.menu.cards._hand_rect(0).get_center()
	app._input(tap)
	check.call(app.menu.cards.ids[0] != player, "Tap changes the hand on a player card")
	app.free()
