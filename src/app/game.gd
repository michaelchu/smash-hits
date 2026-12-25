extends Node

const Pairing := preload("res://src/app/keyboard_pairing.gd")
const Dual := preload("res://src/controllers/two_keyboards.gd")
const TourFlow := preload("res://src/app/tour_flow.gd")
const Router := preload("res://src/app/menu_router.gd")
const Card := preload("res://src/ui/player_card.gd")
const Lobby := preload("res://src/app/lobby.gd")
const Court := preload("res://src/app/match_controller.gd")
const Simulation := preload("res://src/simulation/match.gd")
const TitleStage := preload("res://src/presentation/title_stage.gd")
const Options := preload("res://src/app/options.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const Menu := preload("res://src/ui/menu.gd")
const Display := preload("res://src/ui/display.gd")
const Training := preload("res://src/progression/training.gd")
const Tour := preload("res://src/progression/tour.gd")
const CourtScene := preload("res://scenes/matches/singles.tscn")

var court := CourtScene.instantiate() as Court
var menu := Menu.new()
var lobby := Lobby.new(menu)
var options := Options.new()
var career: Tour:
	get:
		return _tour.career
var settings_path := Options.FILE
var career_path := Tour.SAVE_PATH
var mode: StringName = &"singles"

var _portrait := TitleStage.new()
var _on_title := false
var _free := false
var _router := Router.new(lobby, options)
var _selected := 0
var _practice_speed := 0
var _tour := TourFlow.new(menu)


func _ready() -> void:
	options.restore(settings_path)
	lobby.selection = options.selection
	lobby.athlete = options.lineup(&"multiplayer")[0]
	court.set_sound(options.sound)
	add_child(court)
	add_child(menu)
	menu.chosen.connect(_choose)
	_tour.launch.connect(_launch.bind(&"tour"))
	_tour.portrait.connect(func(id: int) -> void: _portrait.select_player(false, id))
	_tour.leave.connect(_home)
	court.match_finished.connect(_finish)
	court.disconnected.connect(_disconnected)
	_apply_settings()
	if OS.has_feature("web"):
		get_window().size_changed.connect(_fit_display)
		_fit_display()
	# Compile the live court materials behind the splash. The title uses
	# different lighting and otherwise defers this work to the first serve.
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
	_home()
	if OS.has_feature("web"):
		var browser := JavaScriptBridge.get_interface("window")
		menu.visibility_changed.connect(func() -> void: browser.SMASH_MENU = menu.visible)
		browser.SMASH_MENU = menu.visible
		if browser.SMASH_INVITE:
			lobby.join_invite(String(browser.SMASH_INVITE))


func _process(dt: float) -> void:
	if _on_title:
		var show_player := (
			menu.page not in [&"four", &"training", &"locals"] and menu.cards.ids.is_empty()
		)
		_portrait.animate(dt, show_player and menu.tour_panel == null and menu.draw_view == null)


func _fit_display() -> void:
	var window := get_window()
	window.scaling_3d_scale = Display.court_scale(window.size)
	use_phone_layout(Display.is_phone())


func use_phone_layout(phone: bool) -> void:
	menu.phone = phone
	_tour.use_phone_layout(phone)
	court.view.use_phone_layout(phone)


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not is_node_ready() or menu.visible:
		return
	if court.link:
		# The other player can still be returning a live shuttle.
		court.clear_input()
		return
	_pause()


func _pair_page() -> void:
	Pairing.show(court, lobby, _on_title)


func _physics_process(dt: float) -> void:
	if court.dual and Pairing.changed(court, menu):
		if not _on_title and not menu.visible:
			_playing(false)
		_pair_page()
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
		if _tour.active and _tour.input(event):
			get_viewport().set_input_as_handled()
			return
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
	if active:
		court.clear_input()
	else:
		court.suspend()
	court.view._hud.visible = active
	menu.visible = not active


func _home() -> void:
	_tour.active = false
	Pairing.close(court)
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
		court.clear_input()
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
	menu.guide.shared = mode == &"local"
	Pages.pause(menu, court.replay.count >= 2, mode != &"tour", court.view._court.venue_name)
	var board := court.simulation.board
	var opponent := court.view._hud.opponent
	if mode in [&"local", &"dual"]:
		opponent = Lobby.MODES[lobby.local_mode]
	elif mode == &"tour" and _tour.fixture:
		opponent = _tour.fixture.opponent
	elif court.frame.doubles:
		opponent = "CPU pair"
	if court.training:
		menu.subtitle = (
			"%s    /    %d of %d feeds    /    Score %d"
			% [
				Training.LABELS[court.training.drill],
				court.training.attempts,
				Training.TOTAL,
				court.training.score
			]
		)
	elif board.rally_practice:
		menu.subtitle = (
			"Free rally    /    %s    /    Best rally %d" % [opponent, court.frame.best_rally]
		)
	else:
		menu.subtitle = (
			"%s    /    %s    /    Score %d–%d    /    Games %d–%d"
			% [
				opponent,
				Pages.FORMATS[board.format],
				board.score[0],
				board.score[1],
				board.games[0],
				board.games[1]
			]
		)


func _resume() -> void:
	court.network_blocked = false
	_playing(true)
	court.view.sync(court.frame, 0.0, true)


func _launch(game: Simulation, kind: StringName, practice: Training = null) -> void:
	_portrait.leave()
	_on_title = false
	mode = kind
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
	elif id == &"hand":
		pick.draft[0] = Menu.Roster.toggle(pick.draft[0])
	elif id in [&"back", &"confirm_players"]:
		if id == &"confirm_players":
			pick.saved[pick.origin] = pick.draft.duplicate()
			_save_options()
		_portrait.select_player(false)
		_show_training()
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
	if _tour.active:
		court.sound.ui(id != &"back")
		_tour.choose(id, direction)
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
	if _router.route(id, direction):
		return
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
		&"singles", &"doubles":
			_free = menu.page == &"free"
			menu.venue = court.view._court.match_venue
			_setup(id, 0)
		&"venue":
			menu.venue = posmod(menu.venue + direction, Menu.VENUES.size())
			_setup(menu.page, menu.selected)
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
			if not game.board.rally_practice:
				court.view._court.match_venue = menu.venue as Menu.Hall.Venue
			_launch(game, menu.page)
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
			lobby.show_singles(menu.page, menu.selected)
		&"multiplayer":
			_free = false
			lobby.show()
		&"first_keys", &"second_keys":
			lobby.choose(id, direction)
			_save_options()
		&"pair_keys":
			if not menu.browser and OS.has_feature("macos"):
				Pairing.open(court)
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
		&"sound", &"guide", &"effects_volume", &"crowd_volume", &"ui_volume":
			_change_setting(id, direction)
			Pages.settings(menu, options, menu.selected)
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
			var drill := Training.new(game, menu.selected, _practice_speed)
			drill.touch = menu.touch
			_launch(game, &"training", drill)
		&"tour":
			_tour.open(career_path)
		&"retry":
			_tour.finish(court.simulation.board.winner, court.simulation)
			_return_to_tour()


func _back() -> void:
	match menu.page:
		&"pause", &"leave":
			_resume()
		&"pairing":
			Pairing.close(court)
			if _on_title:
				lobby.choose(&"dual", 1)
			else:
				_home()
		&"singles", &"doubles":
			_portrait.select_player(false)
			Pages.branch(menu, &"free" if _free else &"solo", int(menu.page == &"doubles"))
		_:
			if _on_title:
				_home()
			else:
				_pause()


func _disconnected(status: String) -> void:
	_home()
	lobby.problem(status)


func _exit_tree() -> void:
	Pairing.close(court)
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


func _finish(winner: int) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.get_interface("window").SMASH_FINISHED = true
	if mode == &"tour":
		_tour.finish(winner, court.simulation)


func _unsaved_result() -> bool:
	return mode == &"tour" and court.simulation.board.winner >= 0 and not _tour.saved


func _return_to_tour() -> void:
	if not _tour.saved:
		_playing(false)
		_tour.save_problem()
		return
	_home()
	_tour.report()
