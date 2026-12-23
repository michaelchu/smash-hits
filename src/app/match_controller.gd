extends Node3D

signal match_finished(winner: int)
signal disconnected(message: String)

const FrameBuilder := preload("res://src/app/frame_builder.gd")
const Seats := preload("res://src/simulation/seats.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session.gd")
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
var _wait := 0.0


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


func network_match(connection: Session) -> Simulation:
	if connection is Four:
		return Simulation.new(
			connection.seed_value,
			null,
			connection.mode,
			connection.level,
			0,
			Simulation.Kind.DOUBLES,
			Simulation.Lineup.Pair.MIXED_MAN if connection.mixed else Simulation.Lineup.Pair.OPEN,
			connection.profiles
		)
	return Simulation.new(
		connection.seed_value,
		null,
		connection.mode,
		1,
		0,
		Simulation.Kind.VERSUS,
		Simulation.Lineup.Pair.OPEN,
		connection.profiles
	)


func start(game: Simulation, practice: Training = null, connection: Session = null) -> void:
	link = connection
	_call = &""
	keyboard.clear()
	network_blocked = false
	_wait = 0.0
	view._hud.stalled = false
	training = practice
	simulation = game
	_builder = FrameBuilder.new(game)
	view.guide.configure(game.config, link.input_delay if link else 0.0)
	replay.clear()
	sound.reset()
	controls.clear()
	view.camera.select(
		Camera.Angle.END, link != null and link.online and Seats.team_of(link.side) == 1
	)
	view._hud.replay_progress = -1.0
	_present(0.0)


func set_sound(enabled: bool) -> void:
	sound_enabled = enabled
	sound.set_enabled(enabled)


func _unhandled_input(event: InputEvent) -> void:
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
	if simulation.kind == Simulation.Kind.VERSUS and not link:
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
	controls.clear()
	keyboard.clear()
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
	if link or simulation.kind == Simulation.Kind.VERSUS:
		_paired_tick(delta)
		return
	var action := controls.take_action()
	if competition and action in [&"format", &"level", &"style", &"restart"]:
		action = &""
	if action == &"restart":
		restart()
		return
	var previous := simulation.board.winner
	if training:
		training.step(delta, controls.movement(), controls.aim(), action, controls.sprinting())
	elif not (competition and previous != -1 and simulation.pause == 0):
		simulation.step(delta, controls.movement(), controls.aim(), action, controls.sprinting())
	_present(delta)
	if previous < 0 and simulation.board.winner >= 0:
		match_finished.emit(simulation.board.winner)


func _online_result() -> bool:
	return link != null and link.online and simulation.board.winner >= 0 and simulation.pause == 0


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
	return sample


func _network_step(dt: float) -> void:
	# Keep exchanging frames, but never let a delayed serve restart a finished match.
	if not _online_result():
		simulation.step_pair(dt, link.near, link.far)
	_present(dt)


func _paired_tick(dt: float) -> void:
	if not link:
		simulation.step_pair(dt, keyboard.command(0), keyboard.command(1))
		_present(dt)
		return
	var previous_round := link.round_id
	link.poll(dt)
	if link.round_id != previous_round:
		var blocked := network_blocked
		start(network_match(link), null, link)
		network_blocked = blocked
	var command := _network_command() if link.wants_input else null
	if link is Four:
		_four_tick(link, dt, command)
	elif link.advance(command, simulation):
		_wait = 0.0
		view._hud.stalled = false
		_network_step(dt)
		if link.catch_up(simulation):
			_network_step(dt)
	elif link.stalled:
		_wait += dt
		if _wait >= 0.15:
			view._hud.stalled = true
			view._hud.queue_redraw()
	if link.ended:
		disconnected.emit(link.status)


func _four_tick(room: Four, dt: float, command: Command) -> void:
	if room.waiting_to_play:
		controls.clear()
		_call = &""
	var ticks := room.tick(dt, simulation, command)
	_wait = 0.0 if ticks else _wait + dt
	view._hud.stalled = room.reconnecting or _wait >= 0.25
	if ticks:
		_present(dt * ticks)
	else:
		frame.quality = room.quality
		view._hud.queue_redraw()


func _present(delta: float) -> void:
	frame = _builder.capture(replay, training, link, competition, view.guide.enabled)
	_capture_tactics()
	view.sync(frame, delta)
	sound.sync(frame, delta)


func _capture_tactics() -> void:
	if view.overlay and frame.doubles:
		view.overlay.plan.capture(simulation.lineup)
	if view.singles_overlay and simulation.kind == Simulation.Kind.SINGLES and not training:
		view.singles_overlay.plan.capture(simulation.lineup)
