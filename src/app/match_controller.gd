extends Node3D

signal match_finished(winner: int)
signal disconnected(message: String)

const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Session := preload("res://src/network/session.gd")
const Lockstep := preload("res://src/network/lockstep.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Shots := preload("res://src/simulation/shots.gd")
const STROKES := [&"clear", &"drop", &"drive", &"slice", &"smash"]
const INPUT_DELAY := float(Lockstep.LEAD) / Lockstep.RATE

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
var _wait := 0.0
var training: Training
var replay := Replay.new()
var sound := Audio.new()
var sound_enabled := true
var simulation := Simulation.new()
var _forecast: Contacts
var controls := Human.new()
var view := MatchView.new()
var frame := Frame.new()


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
	keyboard.clear()
	network_blocked = false
	_wait = 0.0
	view._hud.stalled = false
	training = practice
	simulation = game
	_forecast = Contacts.new(Flight.new(game.config)) if link else null
	replay.clear()
	sound.reset()
	controls.take_action()
	view.camera.select(Camera.Angle.END)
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
	if simulation.kind == Simulation.Kind.VERSUS and not link:
		keyboard.capture(event)
		return
	if event.is_action_pressed(&"replay") and not link:
		start_replay()
		return
	if event.is_action_pressed(&"guide"):
		view.guide.enabled = not view.guide.enabled
		return
	controls.capture(event)


func start_replay() -> bool:
	if link or not replay.begin():
		return false
	controls.take_action()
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
	elif event.is_action_pressed(&"serve"):
		replay.slow = not replay.slow
	elif event.is_action_pressed(&"replay_pause"):
		replay.frozen = not replay.frozen
	elif event.is_action_pressed(&"replay_camera"):
		view.camera.select((view.camera.angle + 1) % Camera.Angle.size())
	elif event.is_action_pressed(&"aim_left", true):
		replay.seek(-1.0 / Replay.RATE if replay.frozen else -1.0)
	elif event.is_action_pressed(&"aim_right", true):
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
	if simulation.kind == Simulation.Kind.VERSUS:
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


func _paired_tick(dt: float) -> void:
	if not link:
		simulation.step_pair(dt, keyboard.command(0), keyboard.command(1))
		_present(dt)
		return
	link.poll(dt)
	var command: Command
	if link.wants_input:
		command = Command.new() if network_blocked else controls.command()
	if link.advance(command, simulation):
		_wait = 0.0
		view._hud.stalled = false
		simulation.step_pair(dt, link.near, link.far)
		_present(dt)
		if link.catch_up(simulation):
			simulation.step_pair(dt, link.near, link.far)
			_present(dt)
	elif link.stalled:
		_wait += dt
		if _wait >= 0.15:
			view._hud.stalled = true
			view._hud.queue_redraw()
	if link.ended:
		disconnected.emit(link.status)


func _present(delta: float) -> void:
	frame = replay.capture(simulation, training.hint() if training else _hint())
	frame.competition = competition
	frame.network_side = link.side if link else -1
	frame.drill = -1
	if training:
		frame.drill = training.drill
		frame.practice_speed = training.speed
		frame.meter = training.timing_meter()
		frame.target = training.target
		frame.radius = training.radius
		frame.attempts = training.attempts
		frame.targets = training.score
		frame.summary = training.summary() if training.complete else ""
	view.sync(frame, delta)
	sound.sync(frame, delta)


func _hint() -> String:
	if simulation.waiting:
		if simulation.board.game_over and simulation.pause == 0:
			if competition and simulation.board.winner >= 0:
				return "SPACE    Return to tour"
			var shared := simulation.kind == Simulation.Kind.VERSUS and not link
			var keys := "SPACE or ENTER" if shared else "SPACE"
			return keys + ("    Rematch" if simulation.board.winner >= 0 else "    Next game")
		if not simulation.feedback.is_empty():
			return simulation.feedback
		if simulation.kind == Simulation.Kind.VERSUS:
			if link:
				return "SPACE    High serve       K    Short serve" if simulation.server == link.side else "Waiting for service"
			return "MINT     Space   High serve     G   Short" if simulation.server == 0 else "GOLD     Enter   High serve     K   Short"
		if simulation.kind == Simulation.Kind.DOUBLES:
			if simulation.server_id == 2:
				return "SPACE    Partner serves"
			if simulation.lineup.assigned == 2:
				return "SPACE    Partner receives"
		if simulation.server == Simulation.HUMAN:
			return "SPACE    High serve       K    Short serve"
		return "SPACE    Receive"
	if simulation.kind == Simulation.Kind.VERSUS:
		var side := simulation.receiver
		if link and link.side != side:
			return ""
		if simulation.lineup.players[side].lunging():
			return ""
		if not link and not simulation.reachable(simulation.lineup.players[side].position):
			return ""
		return _stroke_hint(side)
	if simulation.receiver != Simulation.HUMAN:
		return ""
	if simulation.kind == Simulation.Kind.DOUBLES and simulation.lineup.assigned == 2:
		if simulation.serving:
			return "Partner receives"
		if not simulation.reachable(simulation.human):
			return "Partner covering"
	if simulation.human_feet.lunging():
		return "Lunge"
	if not simulation.reachable(simulation.human):
		if simulation.kind == Simulation.Kind.DOUBLES and simulation.feedback.is_empty():
			return "Your return"
		return simulation.feedback
	return _stroke_hint(Simulation.HUMAN)


func _network_contact() -> Vector3:
	# A player at the net can reach a shuttle that will cross during the lead.
	var elapsed := _forecast.trace(simulation.bird, simulation.velocity, INPUT_DELAY)
	if _forecast.surface == Contacts.Surface.NET_PLANE:
		var point := _forecast.end.position
		var velocity := _forecast.end.velocity
		var config := simulation.config
		if absf(point.x) <= config.doubles_half_width + config.cork_radius:
			if _forecast.clearance() < 0.0:
				return Vector3.ZERO
			if _forecast.clearance() < config.cork_radius:
				velocity = _forecast.deflect()
		_forecast.trace(point, velocity, INPUT_DELAY - elapsed)
	return _forecast.end.position


func _stroke_hint(side: int) -> String:
	var player := simulation.lineup.players[side]
	var point := simulation.bird
	var jump := player.jump_height
	var config := simulation.config
	if link:
		# An input sent now is played after the lockstep lead. Estimate the
		# contact using visible motion only, without advancing the match.
		point = _network_contact()
		jump = player.height_after(INPUT_DELAY)
		var position_at_hit := player.position + player.velocity * INPUT_DELAY
		if player.stroke_age + INPUT_DELAY < config.swing_cooldown or not Movement.reachable(
				position_at_hit, point - Vector3.UP * jump, config):
			return ""
	var versus := simulation.kind == Simulation.Kind.VERSUS
	var keys: Dictionary = Keyboard.ACTIONS[side if versus and not link else 1]
	var options := PackedStringArray()
	if versus:
		options.append("MINT" if side == 0 else "GOLD")
	for action: StringName in STROKES:
		if point.y - jump >= Shots.minimum(action, config) - Movement.EPSILON:
			var shot := Shots.classify(action, point, jump, config)
			options.append("%c   %s" % [keys.find_key(action), String(shot).capitalize()])
	if not versus and not simulation.feedback.is_empty() and point.y - jump < config.smash_height:
		options.append("•   " + simulation.feedback)
	return "     ".join(options)
