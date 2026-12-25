extends Node3D

signal match_finished(winner: int)
signal disconnected(message: String)

const Controls := preload("res://src/app/court_controls.gd")
const NetworkDriver := preload("res://src/app/network_match_driver.gd")
const FrameBuilder := preload("res://src/app/frame_builder.gd")
const Seats := preload("res://src/simulation/seats.gd")
const Dual := preload("res://src/controllers/two_keyboards.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session_base.gd")
const Command := preload("res://src/simulation/player_command.gd")

const Training := preload("res://src/progression/training.gd")
const Simulation := preload("res://src/simulation/match.gd")
const Human := preload("res://src/controllers/human.gd")
const Audio := preload("res://src/presentation/audio/court_audio.gd")
const Replay := preload("res://src/presentation/replay.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const MatchView := preload("res://src/presentation/match_view.gd")
const Camera := preload("res://src/presentation/match_camera.gd")

var competition := false
var link: Session
var dual: Dual
var swapped_keys := false
var keyboard := Keyboard.new()
var network_blocked := false
var training: Training
var replay := Replay.new()
var sound := Audio.new()
var sound_enabled := true
var simulation := Simulation.new()
var controls := Human.new()
var view := MatchView.new()
var frame := Frame.new()
var _call: StringName
var _builder := FrameBuilder.new(simulation)
var _network := NetworkDriver.new()


func _ready() -> void:
	add_child(sound)
	add_child(view)
	view.setup(simulation.config)
	_present(0.0)


func restart() -> void:
	if training:
		training.restart()
	else:
		simulation.restart()
	start(simulation, training)


func start(game: Simulation, practice: Training = null, connection: Session = null) -> void:
	link = connection
	clear_input()
	network_blocked = false
	_network = NetworkDriver.new()
	view._hud.stalled = false
	training = practice
	view._court.practice_mode(practice != null or game.board.rally_practice)
	simulation = game
	_builder = FrameBuilder.new(game, dual != null, swapped_keys)
	view.camera.flight = Camera.Flight.new(game.config)
	view.guide.configure(game.config, link.input_delay if link else 0.0)
	replay.clear()
	sound.reset()
	view.camera.select(
		Camera.Angle.END, link != null and link.online and Seats.team_of(link.side) == 1
	)
	view._hud.replay_progress = -1.0
	_present(0.0)


func clear_input() -> void:
	_call = &""
	controls.clear()
	keyboard.clear()
	if dual:
		dual.clear()


func suspend() -> void:
	if replay.active:
		stop_replay()
	clear_input()
	sound.stop_all()


func set_sound(enabled: bool) -> void:
	sound_enabled = enabled
	sound.set_enabled(enabled)


func _unhandled_input(event: InputEvent) -> void:
	if (
		event is InputEventKey
		and event.pressed
		and not event.echo
		and (event.keycode == KEY_F6 or event.physical_keycode == KEY_F6)
	):
		view._court.cycle()
	if event.is_action_pressed(&"mute"):
		set_sound(not sound_enabled)
		return
	if replay.active:
		_replay_key(event)
		return
	if (
		OS.is_debug_build()
		and not link
		and simulation.kind != Simulation.Kind.VERSUS
		and not training
		and event is InputEventKey
		and event.pressed
		and not event.echo
		and (event.keycode == KEY_F8 or event.physical_keycode == KEY_F8)
	):
		view.toggle_tactics(frame.doubles)
		_capture_tactics()
		return
	if (simulation.kind == Simulation.Kind.VERSUS or simulation.local_second >= 0) and not link:
		if not dual:
			keyboard.capture(event)
		return
	if event.is_action_pressed(&"replay") and not link:
		start_replay()
		return
	if _online_result():
		if not network_blocked and event.is_action_pressed(&"serve"):
			link.request_rematch()
		return
	if (
		link is Four
		and not simulation.waiting
		and not simulation.serving
		and simulation.receiver == Seats.team_of(link.side)
	):
		if event.is_action_pressed(&"call_mine"):
			_call = &"mine"
		elif event.is_action_pressed(&"call_yours"):
			_call = &"yours"
	controls.capture(event)


func start_replay() -> bool:
	if link or not replay.begin():
		return false
	clear_input()
	sound.stop_all()
	view.camera.select(Camera.Angle.SIDELINE)
	_show_replay(replay.current())
	return true


func stop_replay() -> void:
	replay.active = false
	view.camera.select(Camera.Angle.END)
	view._hud.replay_progress = -1.0
	view.sync(frame, 0.0, true)


func _replay_key(event: InputEvent) -> void:
	if event.is_action_pressed(&"replay") or event.is_action_pressed(&"ui_cancel"):
		stop_replay()
		return
	if event.is_action_pressed(&"serve"):
		replay.slow = not replay.slow
	elif event.is_action_pressed(&"replay_pause"):
		replay.frozen = not replay.frozen
	elif event.is_action_pressed(&"replay_camera"):
		view.camera.select((view.camera.angle + 1) % Camera.Angle.size())
	elif event.is_action_pressed(&"replay_back", true):
		replay.seek(-1.0 / Replay.RATE if replay.frozen else -1.0)
	elif event.is_action_pressed(&"replay_forward", true):
		replay.seek(1.0 / Replay.RATE if replay.frozen else 1.0)
	else:
		return
	_show_replay(replay.current())


func _show_replay(snapshot: Frame) -> void:
	if view.camera.angle == Camera.Angle.TRACKING:
		view.camera.track(replay.focus())
	view._hud.angle = Camera.LABELS[view.camera.angle]
	view._hud.frozen = replay.frozen
	view._hud.show_contact = replay.frozen and replay.contact_frame()
	view._hud.replay_progress = clampf(replay.position / (replay.count - 1), 0.0, 1.0)
	view._hud.slow = replay.slow
	view.sync(snapshot, 0.0, true)


func _physics_process(delta: float) -> void:
	if replay.active:
		if replay.frozen:
			return
		var snapshot := replay.advance(delta)
		if replay.active:
			_show_replay(snapshot)
		else:
			stop_replay()
		return
	if link or simulation.kind == Simulation.Kind.VERSUS or simulation.local_second >= 0:
		_paired_tick(delta)
		return
	var action := controls.take_action()
	if competition and action in [&"format", &"level", &"style", &"restart"]:
		action = &""
	if action == &"restart":
		restart()
		return
	var previous := simulation.board.winner
	var move := controls.movement()
	var fine := controls.fine_position()
	var sprint := not fine and Human.auto_sprint(simulation.human_feet, move)
	if training:
		training.step(delta, move, controls.aim(), action, sprint, fine, controls.swipe_depth())
	elif not (competition and previous != -1 and simulation.pause == 0):
		simulation.step(delta, move, controls.aim(), action, sprint, fine, controls.swipe_depth())
	_present(delta)
	if previous < 0 and simulation.board.winner >= 0:
		match_finished.emit(simulation.board.winner)


func _online_result() -> bool:
	return link != null and link.result_final(simulation)


func _network_command() -> Command:
	if network_blocked or _online_result() or (link is Four and link.waiting_to_play):
		_call = &""
		return Command.new()
	var sample := controls.command()
	if _call != &"":
		# A stroke or release always wins over a simultaneous call.
		if (
			sample.action == &""
			and not simulation.waiting
			and simulation.receiver == Seats.team_of(link.side)
		):
			sample.action = _call
		_call = &""
	# The guest camera turns 180 degrees. Both peers simulate in host coordinates.
	if link.online and Seats.team_of(link.side) == 1:
		sample.movement = -sample.movement
		sample.aim = -sample.aim
	sample.sprint = (
		not sample.fine and Human.auto_sprint(simulation.lineup.players[link.side], sample.movement)
	)
	return sample


func _paired_tick(dt: float) -> void:
	if not link:
		var first := Controls.device(0, swapped_keys)
		var one := dual.command(first) if dual else keyboard.command(first)
		var two := dual.command(1 - first) if dual else keyboard.command(1 - first)
		if (
			simulation.board.winner >= 0
			and simulation.local_second >= 0
			and simulation.pause <= 0
			and (one.action == &"serve" or two.action == &"serve")
		):
			restart()
			return
		one.sprint = not one.fine and Human.auto_sprint(simulation.human_feet, one.movement)
		var second := simulation.local_second if simulation.local_second >= 0 else 1
		two.sprint = (
			not two.fine and Human.auto_sprint(simulation.lineup.players[second], two.movement)
		)
		simulation.step_pair(dt, one, two)
		_present(dt)
		return
	var rematch := _network.poll(link, dt)
	if rematch:
		var blocked := network_blocked
		start(rematch, null, link)
		network_blocked = blocked
	if link is Four and link.waiting_to_play:
		clear_input()
	var command := _network_command() if link.wants_input else null
	_network.advance(link, simulation, dt, command, _present)
	view._hud.stalled = _network.stalled
	if link is Four:
		frame.quality = link.quality
	if link is Four or _network.stalled:
		view._hud.queue_redraw()
	if link.ended:
		disconnected.emit(link.status)


func _present(delta: float) -> void:
	frame = _builder.capture(replay, training, link, competition, view.guide.enabled)
	controls.show_charge(frame.charge if frame.charging else 0.0, frame.stroke)
	controls.show_service(frame.can_serve)
	_capture_tactics()
	view.sync(frame, delta)
	sound.sync(frame, delta)


func _capture_tactics() -> void:
	if view.overlay and frame.doubles:
		view.overlay.plan.capture(simulation.lineup)
	if view.singles_overlay and simulation.kind == Simulation.Kind.SINGLES and not training:
		view.singles_overlay.plan.capture(simulation.lineup)
