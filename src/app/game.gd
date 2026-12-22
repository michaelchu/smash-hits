extends Node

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
var _selected := 0
var _practice_speed := 0
var _fixture: Tour.Fixture
var _save_error := OK
var _saved := false


func _ready() -> void:
	options.restore(settings_path)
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
		_portrait.animate(dt)


func _notification(what: int) -> void:
	if what != NOTIFICATION_APPLICATION_FOCUS_OUT or not is_node_ready() or menu.visible:
		return
	if court.link:
		# The other player can still be returning a live shuttle.
		court.controls.take_action()
		return
	if court.replay.active:
		court.stop_replay()
	_pause()


func _physics_process(dt: float) -> void:
	if not menu.visible or menu.page != &"connecting" or not lobby.link:
		return
	var link := lobby.link
	link.poll(dt)
	if link.ended:
		lobby.problem(link.status)
	elif link.ready:
		_launch(
			Simulation.new(link.seed_value, null, link.mode, 1, 0, Simulation.Kind.VERSUS),
			&"network"
		)


func _input(event: InputEvent) -> void:
	if menu.visible:
		if not lobby.type_address(event):
			menu.handle(event)
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed(&"ui_cancel"):
		if court.replay.active:
			court.stop_replay()
		elif _unsaved_result():
			_return_to_tour()
		else:
			_pause()
	elif event.is_action_pressed(&"mute"):
		_toggle(&"sound")
	elif event.is_action_pressed(&"guide") and mode != &"local":
		_toggle(&"guide")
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
	court.controls.take_action()
	court.keyboard.clear()
	court.view._hud.visible = active
	menu.visible = not active


func _home() -> void:
	lobby.close()
	court.link = null
	_playing(false)
	court.sound.reset()
	if not _on_title:
		court.view.hide_extras()
		_portrait.enter(court.view)
		_on_title = true
	Pages.home(menu, _selected)


func _pause() -> void:
	if court.link:
		court.network_blocked = true
		court.controls.take_action()
		menu.show_page(
			&"leave",
			"Network match",
			"Play continues while this menu is open.",
			[Menu.Entry.new(&"resume", "Keep playing"), Menu.Entry.new(&"home", "Disconnect")]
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
	court.view._hud.opponent = _fixture.opponent if court.competition else "CPU"
	court.start(game, practice, lobby.link if mode == &"network" else null)
	_playing(true)


func _choose(id: StringName, direction: int) -> void:
	if id == &"quit":
		court.sound.stop_all()
		get_tree().quit()
		return
	if menu.page == &"home":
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
		&"singles", &"doubles":
			Pages.setup(menu, options, 0, id)
		&"format", &"style", &"difficulty":
			options.change(id, direction)
			Pages.setup(menu, options, menu.selected, menu.page)
		&"start":
			var kind := (
				Simulation.Kind.DOUBLES if menu.page == &"doubles" else Simulation.Kind.SINGLES
			)
			var game := Simulation.new(
				11, null, options.format, options.difficulty, options.style, kind
			)
			_launch(game, menu.page)
		&"multiplayer":
			lobby.show()
		&"local", &"pair_format", &"host", &"join", &"bind", &"address", &"listen", &"connect", &"cancel":
			lobby.choose(id, direction)
		&"start_local":
			_launch(Simulation.new(11, null, lobby.format, 1, 0, Simulation.Kind.VERSUS), &"local")
		&"settings":
			Pages.settings(menu, options, 0, not _on_title and mode == &"local")
		&"sound", &"guide", &"keys":
			_toggle(id)
			Pages.settings(menu, options, menu.selected, not _on_title and mode == &"local")
		&"help":
			Pages.help(menu, &"" if _on_title else mode)
		&"training":
			Pages.training(menu, _practice_speed)
		&"speed":
			_practice_speed = posmod(_practice_speed + direction, Training.SPEEDS.size())
			Pages.training(menu, _practice_speed, menu.selected)
		&"drill":
			var game := Simulation.new()
			_launch(game, &"training", Training.new(game, menu.selected, _practice_speed))
		&"tour", &"fixture", &"season", &"standings", &"bracket", &"retry":
			_tour_action(id)


func _back() -> void:
	match menu.page:
		&"home":
			return
		&"pause", &"leave":
			_resume()
		&"local", &"host", &"join", &"connecting", &"disconnected":
			lobby.show()
		&"standings", &"bracket":
			Pages.tour(menu, career)
		_:
			if _on_title:
				_home()
			else:
				_pause()


func _disconnected(status: String) -> void:
	_home()
	lobby.problem(status)


func _exit_tree() -> void:
	lobby.close()


func _apply_settings() -> void:
	court.set_sound(options.sound)
	court.view.guide.enabled = options.guide
	court.view._hud.show_keys = options.keys


func _toggle(id: StringName) -> void:
	options.change(id, 1)
	_apply_settings()
	if options.save(settings_path) != OK:
		push_warning("Settings are available only for this session.")


func _tour_action(id: StringName) -> void:
	match id:
		&"tour":
			career = Tour.new(27, career_path)
			_save_error = career.restore() if not career_path.is_empty() else OK
			if _save_error not in [OK, ERR_FILE_NOT_FOUND]:
				_problem("The existing season could not be read.", &"tour")
				return
			Pages.tour(menu, career)
		&"fixture":
			_fixture = career.next_match()
			if _fixture:
				_launch(
					Simulation.new(
						_fixture.seed_value,
						null,
						_fixture.mode,
						_fixture.difficulty,
						_fixture.style
					),
					&"tour"
				)
		&"season":
			_save_error = career.next_season()
			if _save_error != OK:
				_problem("Unable to save a new season.", &"season")
				return
			Pages.tour(menu, career)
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
	Pages.tour(menu, career)


func _problem(message: String, action: StringName) -> void:
	var exit_text := "Leave without saving" if action == &"retry" else "Main menu"
	menu.show_page(
		&"problem",
		"World tour",
		message,
		[Menu.Entry.new(action, "Retry"), Menu.Entry.new(&"home", exit_text)],
		PackedStringArray([error_string(_save_error)])
	)
