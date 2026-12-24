extends Node

const Dual := preload("res://src/controllers/two_keyboards.gd")
const Card := preload("res://src/ui/player_card.gd")
const Lobby := preload("res://src/app/lobby.gd")
const Court := preload("res://src/app/match_controller.gd")
const Simulation := preload("res://src/simulation/match.gd")
const TitleStage := preload("res://src/presentation/title_stage.gd")
const Options := preload("res://src/app/options.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const Menu := preload("res://src/ui/menu.gd")
const Training := preload("res://src/progression/training.gd")
const Tour := preload("res://src/progression/tour.gd")
const CourtScene := preload("res://scenes/matches/singles.tscn")

var court := CourtScene.instantiate() as Court
var menu := Menu.new()
var lobby := Lobby.new(menu)
var options := Options.new()
var career: Tour
var settings_path := Options.FILE
var career_path := Tour.SAVE_PATH
var mode: StringName = &"singles"

var _portrait := TitleStage.new()
var _on_title := false
var _free := false
var _help_origin := &""
var _selected := 0
var _practice_speed := 0
var _fixture: Tour.Fixture
var _save_error := OK
var _saved := false


func _ready() -> void:
	options.restore(settings_path)
	lobby.selection = options.selection
	lobby.athlete = options.lineup(&"multiplayer")[0]
	court.set_sound(options.sound)
	add_child(court)
	add_child(menu)
	menu.chosen.connect(_choose)
	court.match_finished.connect(_finish)
	court.disconnected.connect(_disconnected)
	_apply_settings()
	# Compile the live court materials behind the splash. The title uses
	# different lighting and otherwise defers this work to the first serve.
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
	_home()


func _process(dt: float) -> void:
	if _on_title:
		_portrait.animate(dt, menu.page != &"four" and menu.cards.ids.is_empty())


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not is_node_ready() or menu.visible:
		return
	if court.link:
		# The other player can still be returning a live shuttle.
		court.controls.clear()
		return
	if court.replay.active:
		court.stop_replay()
	_pause()


func _close_keys() -> void:
	if court.dual:
		court.dual.close()
		court.dual = null


func _pair_page() -> void:
	var message := "Press Space on the first keyboard to join."
	menu.paired_count = -1
	var details := PackedStringArray()
	var rows: Array[Menu.Entry] = [Menu.Entry.new(&"back", "Back" if _on_title else "Leave match")]
	match court.dual.state:
		Dual.State.PLAYER_1:
			menu.paired_count = 0
		Dual.State.PLAYER_2:
			menu.paired_count = 1
			message = "Now press Space on the other keyboard."
		Dual.State.READY:
			menu.paired_count = 2
			message = "Both keyboards are ready. Press Enter or click below."
			rows.push_front(
				Menu.Entry.new(
					&"start_local" if _on_title else &"resume",
					"Start match" if _on_title else "Resume match"
				)
			)
			rows.insert(1, Menu.Entry.new(&"pair_keys", "Pair again"))
		Dual.State.PERMISSION:
			message = "Allow Input Monitoring, then try again."
			details.append("System Settings → Privacy & Security")
			details.append("Reopen the game if macOS asks.")
		Dual.State.LOST:
			message = "Reconnect both keyboards and try again."
		Dual.State.MISSING:
			message = "Keyboard helper missing. Rebuild the Mac app."
	if court.dual.state in [Dual.State.PERMISSION, Dual.State.LOST, Dual.State.MISSING]:
		rows.push_front(Menu.Entry.new(&"pair_keys", "Try again"))
	menu.pair_labels.clear()
	for device in 2:
		var player := device ^ int(lobby.swapped)
		var name := Options.Selection.Roster.player(lobby.local_profiles[player]).title
		var position := "Near" if player == 0 or menu.partners else "Far"
		menu.pair_labels.append("Player %d   /   %s   /   %s" % [player + 1, name, position])
	menu.show_page(&"pairing", "Two keyboards", message, rows, details)


func _poll_keys() -> void:
	var keys := court.dual
	var previous := keys.state
	keys.poll()
	if keys.state != previous:
		if not _on_title and not menu.visible:
			if court.replay.active:
				court.stop_replay()
			_playing(false)
			court.sound.stop_all()
		_pair_page()
	if menu.visible or court.replay.active:
		keys.clear()


func _physics_process(dt: float) -> void:
	if court.dual:
		_poll_keys()
	if not menu.visible or menu.page not in [&"connecting", &"four"] or not lobby.link:
		return
	var link := lobby.link
	link.poll(dt)
	if link.ended:
		lobby.problem(link.status)
	elif link.ready:
		_launch(link.create_match(), &"network")
	elif link.online:
		lobby.refresh_room()


func _input(event: InputEvent) -> void:
	if menu.visible:
		if not lobby.type_field(event):
			menu.handle(event)
		get_viewport().set_input_as_handled()
		return
	# Replay owns P (freeze) and T or Escape (return), even in a browser.
	if not court.replay.active and menu.cancel_requested(event):
		if court.training and court.training.complete:
			var drill := court.training.drill
			_home()
			menu.trail = "HOME   /   PRACTICE"
			_show_training(drill)
		elif _unsaved_result():
			_return_to_tour()
		else:
			_pause()
	elif event.is_action_pressed(&"mute"):
		_change_setting(&"sound", 1)
	elif (
		mode == &"tour"
		and not court.replay.active
		and court.simulation.board.winner >= 0
		and event.is_action_pressed(&"serve")
		and court.simulation.pause == 0
	):
		_return_to_tour()
	else:
		return
	get_viewport().set_input_as_handled()


func _playing(active: bool) -> void:
	court.set_physics_process(active)
	court.set_process_unhandled_input(active)
	court.controls.clear()
	court.keyboard.clear()
	if court.dual:
		court.dual.clear()
	court.view._hud.visible = active
	menu.visible = not active


func _home() -> void:
	_close_keys()
	lobby.close()
	court.link = null
	_playing(false)
	court.sound.reset()
	if not _on_title:
		court.view.hide_extras()
		_portrait.enter(court.view)
		_on_title = true
	_portrait.select_player(false)
	_free = false
	menu.trail = ""
	Pages.home(menu, _selected)


func _pause() -> void:
	menu.trail = ""
	if court.link:
		court.network_blocked = true
		court.controls.clear()
		menu.show_page(
			&"leave",
			"Network match",
			"Play continues while this menu is open.",
			[
				Menu.Entry.new(&"resume", "Keep playing"),
				Menu.Entry.new(&"help", "How to play"),
				Menu.Entry.new(&"home", "Disconnect")
			]
		)
		return
	_playing(false)
	court.sound.stop_all()
	Pages.pause(menu, court.replay.count >= 2, mode != &"tour")


func _resume() -> void:
	court.network_blocked = false
	_playing(true)
	court.view.sync(court.frame, 0.0, true)


func _launch(game: Simulation, kind: StringName, practice: Training = null) -> void:
	_portrait.leave()
	_on_title = false
	mode = kind
	_saved = false
	_save_error = OK
	court.competition = mode == &"tour"
	var rival := game.cpu_feet.stats.id
	court.view._hud.opponent = Options.Selection.Roster.player(rival).title if rival else "CPU"
	court.swapped_keys = mode in [&"local", &"dual"] and lobby.swapped
	court.start(game, practice, lobby.link if mode == &"network" else null)
	_playing(true)


func _setup(page: StringName, selection: int) -> void:
	_portrait.select_player(
		page == &"doubles" and options.mixed and options.play_as_woman, options.lineup(page)[0]
	)
	Pages.setup(menu, options, selection, page, _free)


func _save_options() -> void:
	menu.settings_saved = options.save(settings_path) == OK
	if not menu.settings_saved:
		push_warning("Settings are available only for this session.")


func _profiles(id: StringName, direction: int) -> void:
	var pick := options.selection
	if id == &"players":
		pick.origin = menu.page
		pick.draft = pick.players(menu.page)
		if pick.origin == &"tour":
			pick.draft[0] = career.athlete
	elif id == &"hand":
		pick.draft[0] = Menu.Roster.toggle(pick.draft[0])
	elif id in [&"back", &"confirm_players"]:
		if id == &"confirm_players":
			if pick.origin == &"tour":
				career.select_player(pick.draft[0])
			pick.saved[pick.origin] = pick.draft.duplicate()
			_save_options()
		_portrait.select_player(false)
		if pick.origin == &"training":
			_show_training()
		else:
			_show_tour()
		return
	else:
		pick.draft[0] = Options.Selection.next_profile(pick.origin, pick.draft, 0, direction)
	_portrait.select_player(false, pick.draft[0])
	Card.show(menu, pick.draft[0], 0 if id == &"players" else menu.selected)


func _change_card(direction: int, hand: bool) -> void:
	var seat := menu.cards.seat
	var editing := menu.cards.editing
	if menu.page in [&"local", &"dual"]:
		lobby.change_local(lobby.local_index(seat), direction, hand)
	else:
		var key := options.roster_key(menu.page)
		var ids := options.lineup(menu.page)
		ids[seat] = (
			Menu.Roster.toggle(ids[seat], seat)
			if hand
			else Options.Selection.next_profile(key, ids, seat, direction)
		)
		options.selection.saved[key] = ids
		var row := menu.rows[menu.selected].id
		_setup(menu.page, 0)
		for i in menu.rows.size():
			if menu.rows[i].id == row:
				menu.selected = i
	_save_options()
	menu.cards.seat = seat
	menu.cards.editing = editing


func _choose(id: StringName, direction: int) -> void:
	if menu.page == &"four" and id != &"cancel":
		if id == &"back" and not lobby.doubles.seat_picker:
			lobby.choose(&"cancel", 1)
		else:
			lobby.doubles.choose(
				lobby.link as Lobby.Four.Room, &"done" if id == &"back" else id, direction
			)
		return
	if id == &"players" or menu.page == &"players":
		_profiles(id, direction)
		return
	if id == &"quit":
		court.sound.stop_all()
		get_tree().quit()
		return
	if menu.page == &"home":
		menu.trail = "HOME"
		_selected = menu.selected
	court.sound.ui(id not in [&"home", &"back"])
	match id:
		&"home":
			if not _on_title and menu.page == &"pause" and _unsaved_result():
				_return_to_tour()
			else:
				_home()
		&"back":
			_back()
		&"resume":
			_resume()
		&"replay":
			_resume()
			court.start_replay()
		&"restart":
			court.restart()
			_resume()
		&"play", &"practice", &"solo", &"free", &"locals":
			Pages.branch(menu, id)
		&"singles", &"doubles":
			_free = menu.page == &"free"
			_setup(id, 0)
		&"format", &"style", &"difficulty", &"lineup", &"play_as_woman":
			options.change(id, direction)
			_setup(menu.page, menu.selected)
		&"start", &"practice_rally":
			var kind := (
				Simulation.Kind.DOUBLES if menu.page == &"doubles" else Simulation.Kind.SINGLES
			)
			var pairing := (
				options.pairing if kind == Simulation.Kind.DOUBLES else Simulation.Lineup.Pair.OPEN
			)
			var game := Simulation.new(
				11,
				null,
				options.format,
				options.difficulty,
				options.style,
				kind,
				pairing,
				options.lineup(menu.page)
			)
			game.board.rally_practice = id == &"practice_rally"
			_launch(game, menu.page)
		&"local_singles", &"together", &"versus":
			lobby.local_mode = (
				[&"local_singles", &"together", &"versus"].find(id) as Lobby.LocalMode
			)
			lobby.choose(&"local", 1)
		&"court_player", &"court_hand":
			_change_card(direction, id == &"court_hand")
		&"online_player", &"online_hand":
			var ids := options.lineup(&"multiplayer")
			if id == &"online_hand":
				if ids[0] == 0:
					ids[0] = Menu.Roster.LEFT if direction > 0 else Menu.Roster.RIGHT
				else:
					ids[0] = Menu.Roster.toggle(ids[0])
			else:
				ids[0] = Options.Selection.next_profile(
					&"multiplayer", PackedInt32Array([ids[0]]), 0, direction
				)
			if Menu.Roster.identity(ids[1]) == Menu.Roster.identity(ids[0]):
				ids[1] = 0
			lobby.athlete = ids[0]
			options.selection.saved[&"multiplayer"] = ids
			_save_options()
			lobby.show(menu.selected)
		&"online_singles", &"lan":
			lobby.choose(id, direction)
		&"multiplayer":
			_free = false
			lobby.show()
		&"online_doubles", &"create_room", &"join_room", &"code", &"open_room", &"enter_room":
			lobby.choose(id, direction)
		&"dual", &"local", &"devices", &"pair_format":
			lobby.choose(id, direction)
		&"first_keys", &"second_keys":
			lobby.choose(id, direction)
			_save_options()
		&"local_lineup", &"swap_keys":
			lobby.choose(id, direction)
		&"host", &"join", &"bind", &"address", &"listen", &"connect", &"cancel":
			lobby.choose(id, direction)
		&"pair_keys":
			if not menu.browser and OS.has_feature("macos"):
				_close_keys()
				court.dual = Dual.new()
				court.dual.open()
				_pair_page()
		&"start_local":
			var together := lobby.local_mode == Lobby.LocalMode.TOGETHER
			var doubles := lobby.local_mode != Lobby.LocalMode.SINGLES
			var ids := lobby.court_roster()
			var kind := Simulation.Kind.DOUBLES if doubles else Simulation.Kind.VERSUS
			var game := Simulation.new(11, null, lobby.format, 1, 0, kind, lobby.local_pair(), ids)
			if doubles:
				game.setup_local_doubles(together)
			_launch(game, &"dual" if court.dual else &"local")
		&"settings":
			Pages.settings(menu, options, 0)
		&"sound", &"guide", &"effects_volume", &"crowd_volume", &"ui_volume":
			_change_setting(id, direction)
			Pages.settings(menu, options, menu.selected)
		&"help":
			_help_origin = menu.page
			Pages.help(menu)
		&"training":
			menu.trail = "HOME   /   PRACTICE"
			_show_training()
		&"speed":
			_practice_speed = posmod(_practice_speed + direction, Training.SPEEDS.size())
			_show_training(menu.selected)
		&"drill":
			var game := Simulation.new(
				11,
				null,
				Simulation.Board.Format.CLASSIC,
				1,
				0,
				Simulation.Kind.SINGLES,
				Simulation.Lineup.Pair.OPEN,
				options.lineup(&"training")
			)
			_launch(game, &"training", Training.new(game, menu.selected, _practice_speed))
		&"tour", &"fixture", &"season", &"standings", &"bracket", &"retry":
			_tour_action(id)


func _back() -> void:
	if menu.page == &"help" and _help_origin in [&"local", &"dual"]:
		lobby.choose(_help_origin, 1)
		return
	match menu.page:
		&"home":
			return
		&"pause", &"leave":
			_resume()
		&"pairing":
			_close_keys()
			if _on_title:
				lobby.choose(&"dual", 1)
			else:
				_home()
		&"singles", &"doubles":
			_portrait.select_player(false)
			Pages.branch(menu, &"free" if _free else &"solo", int(menu.page == &"doubles"))
		&"solo", &"locals", &"multiplayer":
			Pages.branch(menu, &"play", [&"solo", &"locals", &"multiplayer"].find(menu.page))
		&"training", &"free":
			Pages.branch(menu, &"practice", int(menu.page == &"training"))
		&"local", &"dual":
			Pages.branch(menu, &"locals", lobby.local_mode)
		&"host", &"join", &"connecting", &"disconnected":
			lobby.choose(&"cancel", 1)
		&"create_room", &"join_room", &"lan", &"singles_online", &"doubles_online":
			lobby.choose(&"cancel", 1)
		&"standings", &"bracket":
			_show_tour()
		_:
			if _on_title:
				_home()
			else:
				_pause()


func _disconnected(status: String) -> void:
	_home()
	lobby.problem(status)


func _exit_tree() -> void:
	_close_keys()
	lobby.close()


func _apply_settings() -> void:
	court.set_sound(options.sound)
	court.sound.set_levels(
		options.effects_volume / 100.0, options.crowd_volume / 100.0, options.ui_volume / 100.0
	)
	court.view.guide.enabled = options.guide


func _change_setting(id: StringName, direction: int) -> void:
	options.change(id, direction)
	_apply_settings()
	_save_options()


func _show_training(selection := 0) -> void:
	var id := options.lineup(&"training")[0]
	_portrait.select_player(false, id)
	Pages.training(menu, _practice_speed, selection, id)


func _show_tour() -> void:
	_portrait.select_player(false, career.athlete)
	Pages.tour(menu, career)


func _tour_action(id: StringName) -> void:
	match id:
		&"tour":
			career = Tour.new(27, career_path)
			_save_error = career.restore() if not career_path.is_empty() else OK
			if _save_error not in [OK, ERR_FILE_NOT_FOUND]:
				_problem("The existing season could not be read.", &"tour")
				return
			if career.can_choose:
				career.select_player(options.lineup(&"tour")[0])
			_show_tour()
		&"fixture":
			_fixture = career.next_match()
			if _fixture:
				_launch(
					Simulation.new(
						_fixture.seed_value,
						null,
						_fixture.mode,
						_fixture.difficulty,
						_fixture.style,
						Simulation.Kind.SINGLES,
						Simulation.Lineup.Pair.OPEN,
						PackedInt32Array([career.athlete, _fixture.athlete_id])
					),
					&"tour"
				)
		&"season":
			_save_error = career.next_season()
			if _save_error != OK:
				_problem("Unable to save a new season.", &"season")
				return
			_show_tour()
		&"standings":
			menu.show_page(
				id,
				"Standings",
				"Season %d" % career.season,
				[Menu.Entry.new(&"back", "Back")],
				career.standings()
			)
		&"bracket":
			menu.show_page(
				id,
				"Draw",
				career.event_name,
				[Menu.Entry.new(&"back", "Back")],
				career.bracket_lines()
			)
		&"retry":
			_finish(court.simulation.board.winner)
			_return_to_tour()


func _finish(winner: int) -> void:
	if mode == &"tour" and not _saved:
		_save_error = career.record_result(_fixture.seed_value, winner)
		_saved = _save_error == OK


func _unsaved_result() -> bool:
	return mode == &"tour" and court.simulation.board.winner >= 0 and not _saved


func _return_to_tour() -> void:
	if not _saved:
		_playing(false)
		_problem("The result could not be saved.", &"retry")
		return
	_home()
	_show_tour()


func _problem(message: String, action: StringName) -> void:
	var exit_text := "Leave without saving" if action == &"retry" else "Main menu"
	menu.show_page(
		&"problem",
		"World tour",
		message,
		[Menu.Entry.new(action, "Retry"), Menu.Entry.new(&"home", exit_text)],
		PackedStringArray([error_string(_save_error)])
	)
