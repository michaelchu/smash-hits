extends Node3D

signal match_finished(winner: int)
signal disconnected(message: String)

const Seats := preload("res://src/simulation/seats.gd")
const ChargeForecast := preload("res://src/presentation/charge_forecast.gd")
const Keyboard := preload("res://src/controllers/shared_keyboard.gd")
const Four := preload("res://src/network/four_session.gd")
const Session := preload("res://src/network/session.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Shots := preload("res://src/simulation/shots.gd")
const STROKES := [&"clear", &"drop", &"drive", &"slice", &"smash"]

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
var _charge_forecast := ChargeForecast.new(simulation.config)
var _forecast := Contacts.new(Flight.new(simulation.config))
var _prompt := preload("res://src/app/prompt.gd").new()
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
	_charge_forecast = ChargeForecast.new(game.config)
	_forecast = Contacts.new(Flight.new(game.config))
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
	_prompt.reset(simulation.config.swing_window)
	if training:
		_prompt.text = training.hint()
		_prompt.actionable = training.actionable
	else:
		_prompt.text = _hint()
	frame = replay.capture(simulation, _prompt.text)
	frame.actionable = _prompt.actionable
	frame.auto_shot = _prompt.auto_shot
	frame.hit_window = _prompt.hit_window
	frame.competition = competition
	frame.network_side = Seats.team_of(link.side) if link else -1
	frame.network_seat = link.side if link is Four else -1
	if link is Four:
		frame.quality = link.quality
		frame.active_seats = link.active_humans
		frame.call_id = simulation.lineup.call_id
		frame.call_action = simulation.lineup.call_action
		frame.swing_pending = simulation.lineup.players[link.side].swing != &""
		frame.return_queued = simulation.lineup.players[link.side].queue_age >= 0.0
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
	_capture_charge()
	_capture_jump()
	_capture_tactics()
	view.sync(frame, delta)
	sound.sync(frame, delta)


func _capture_jump() -> void:
	var side := link.side if link else simulation.receiver
	if (
		simulation.waiting
		or simulation.receiver != Seats.team_of(side)
		or simulation.lineup.assigned != side
	):
		return
	var feet := simulation.lineup.players[side]
	if not feet.human_controlled:
		return
	frame.jump_queued = feet.jump_pending or (feet.airborne() and feet.swing == &"smash")
	if frame.jump_queued:
		return
	var lead := link.input_delay if link else 0.0
	var target := simulation.lineup.target
	if is_finite(target.jump_wait(feet, lead)):
		frame.jump_available = target.peak_offset() + lead >= -simulation.config.queue_grace
		if frame.charging:
			frame.charge_ready = frame.jump_available and frame.charge_target.is_finite()


func _capture_charge() -> void:
	var side := link.side if link is Four else simulation.receiver
	if simulation.waiting or (link and Seats.team_of(link.side) != simulation.receiver):
		return
	var feet := simulation.lineup.players[side]
	if not feet.charging:
		return
	frame.swing_pending = true
	if feet.charge_time < feet.charge_threshold:
		return
	frame.charging = true
	var shared := frame.versus and not link
	if feet.charge_shot == &"hit":
		frame.charge_key = "ENTER" if shared and side == 1 else "SPACE"
	else:
		var keys: Dictionary = Keyboard.ACTIONS[side if shared else 1]
		frame.charge_key = "%c" % keys.find_key(feet.charge_shot)
	frame.charge = feet.charge_ratio
	var lead := link.input_delay if link else 0.0
	frame.charge_target = _charge_forecast.predict(simulation, side, lead)
	var window := maxf(
		simulation.config.charge_window,
		feet.hit_window(simulation.incoming_stroke(), simulation.bird, true)
	)
	frame.charge_ready = (
		frame.charge_target.is_finite()
		and _charge_forecast.seconds <= lead + window - Simulation.MAX_INTERVAL
	)


func _capture_tactics() -> void:
	if view.overlay and frame.doubles:
		view.overlay.plan.capture(simulation.lineup)
	if view.singles_overlay and simulation.kind == Simulation.Kind.SINGLES and not training:
		view.singles_overlay.plan.capture(simulation.lineup)


func _hint() -> String:
	if simulation.serve_remaining > 0:
		return ""
	if simulation.waiting:
		return _waiting_hint()
	if link is Four:
		return _four_hint(link)
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_hint()
	if simulation.receiver != Simulation.HUMAN:
		return _recovery_hint()
	return _return_hint()


func _four_hint(room: Four) -> String:
	if room.waiting_to_play:
		return "CPU covering    •    Control returns next point"
	if simulation.receiver != Seats.team_of(room.side) or simulation.lineup.assigned != room.side:
		return ""
	if simulation.lineup.players[room.side].lunging():
		return ""
	return _stroke_hint(room.side)


func _rematch_hint() -> String:
	if link is Four:
		var count := 0
		var total := 0
		for id in 4:
			if link.humans & (1 << id):
				total += 1
				count += int(bool(link.votes & (1 << id)))
		if total < 2:
			return (
				"Rematch needs another player    •    %s to leave"
				% ("P" if OS.has_feature("web") else "Esc")
			)
		var action := "Waiting for players" if link.voted else "SPACE    Rematch"
		return "%s    •    %d / %d ready" % [action, count, total]
	if link.voted:
		return "Rematch requested    •    Waiting for opponent"
	if link.offered:
		return "Opponent wants a rematch    •    SPACE to accept"
	return "SPACE    Request rematch"


func _waiting_hint() -> String:
	if simulation.board.game_over and simulation.pause == 0:
		if _online_result():
			return _rematch_hint()
		if competition and simulation.board.winner >= 0:
			return "SPACE    Return to tour"
		var shared := simulation.kind == Simulation.Kind.VERSUS and not link
		var keys := "SPACE or ENTER" if shared else "SPACE"
		return keys + ("    Rematch" if simulation.board.winner >= 0 else "    Next game")
	if not simulation.feedback.is_empty():
		return simulation.feedback
	if simulation.kind == Simulation.Kind.VERSUS:
		return _versus_serve_hint()
	return _serve_hint()


func _versus_serve_hint() -> String:
	if link:
		return (
			"SPACE    High serve       K    Short serve"
			if simulation.server == link.side
			else "Waiting for service"
		)
	return (
		"MINT     Space   High serve     G   Short"
		if simulation.server == 0
		else "GOLD     Enter   High serve     K   Short"
	)


func _serve_hint() -> String:
	if link is Four:
		return _four_serve()
	if simulation.kind == Simulation.Kind.DOUBLES:
		if simulation.server_id == 2:
			return "SPACE    Partner serves"
		if simulation.lineup.assigned == 2:
			return "SPACE    Partner receives"
	if simulation.server == Simulation.HUMAN:
		return "SPACE    High serve       K    Short serve"
	return "SPACE    Receive"


func _four_serve() -> String:
	if simulation.server_id == link.side:
		return "SPACE    High serve       K    Short serve"
	if simulation.lineup.assigned == link.side:
		return "You receive"
	if simulation.server == Seats.team_of(link.side):
		return "Partner serves"
	return "Partner receives"


func _versus_hint() -> String:
	var side := simulation.receiver
	if link and link.side != side:
		return ""
	if simulation.lineup.players[side].lunging():
		return ""
	return _stroke_hint(side)


func _recovery_hint() -> String:
	if view.guide.enabled and simulation.kind == Simulation.Kind.SINGLES and simulation.serving:
		var centre := Vector3.BACK * simulation.config.half_length * 0.5
		if simulation.human.distance_to(centre) > simulation.config.reach * 0.55:
			return "Recover to centre"
	return ""


func _return_hint() -> String:
	if simulation.kind == Simulation.Kind.DOUBLES and simulation.lineup.assigned == 2:
		if simulation.serving:
			return "Partner receives"
		if not simulation.reachable(simulation.human):
			return "Partner covering"
	if simulation.human_feet.lunging():
		return "Lunge"
	var hint := _stroke_hint(Simulation.HUMAN)
	if not hint.is_empty():
		return hint
	if simulation.kind == Simulation.Kind.DOUBLES and simulation.feedback.is_empty():
		return "Your return"
	return simulation.feedback


func _stroke_hint(side: int) -> String:
	var player := simulation.lineup.players[side]
	var point := simulation.bird
	var velocity := simulation.velocity
	var config := player.stats.motion
	var lead := link.input_delay if link else 0.0
	if player.stroke_age + lead < config.swing_cooldown:
		return ""
	if link:
		if not _forecast.forecast(point, velocity, lead):
			return ""
		point = _forecast.end.position
		velocity = _forecast.end.velocity
	# A tap now can connect before its window expires. Don't light up
	# based solely on sprint speed if braking would leave us short.
	var elapsed := 0.0
	# Leave one simulation tick of margin for steering between samples.
	_prompt.hit_window = player.hit_window(simulation.incoming_stroke(), point)
	if config.is_soft(simulation.incoming_stroke()):
		_prompt.auto_shot = _charge_forecast.pickup(simulation, side, point, velocity)
		if _prompt.auto_shot != &"":
			_prompt.actionable = true
			_prompt.hit_window = config.pickup_window
			return (
				"Enter   Hit"
				if simulation.kind == Simulation.Kind.VERSUS and not link and side == 1
				else "Space   Hit"
			)
	var horizon := maxf(0.0, _prompt.hit_window - Simulation.MAX_INTERVAL)
	var jump := player.height_after(lead)
	var speed := player.velocity.length()
	var stop_time := speed / config.braking if config.braking > 0 and not player.airborne() else INF
	while true:
		var body := player.position + player.velocity * (lead + elapsed)
		var relative := point - Vector3.UP * jump
		if Movement.reachable(body, relative, config):
			var braking := minf(elapsed, stop_time)
			var coast := braking * (1.0 - 0.5 * braking / maxf(stop_time, 0.001))
			var stopped := player.position + player.velocity * (lead + coast)
			if Movement.reachable(stopped, relative, config):
				break
		var dt := minf(Simulation.MAX_INTERVAL, horizon - elapsed)
		if dt <= Simulation.TIME_EPSILON or not _forecast.forecast(point, velocity, dt):
			return ""
		elapsed += dt
		point = _forecast.end.position
		velocity = _forecast.end.velocity
		jump = player.height_after(lead + elapsed)
	var expected := player.position + player.velocity * (lead + elapsed)
	var request := Shots.automatic(
		point,
		expected,
		player.velocity,
		jump,
		player.energy,
		player.recovery,
		config,
		simulation.incoming_stroke()
	)
	_prompt.actionable = true
	_prompt.auto_shot = Shots.classify(request, point, jump, config)
	var versus := simulation.kind == Simulation.Kind.VERSUS
	var keys: Dictionary = Keyboard.ACTIONS[side if versus and not link else 1]
	var options := PackedStringArray()
	if versus:
		options.append("MINT" if side == 0 else "GOLD")
	if elapsed > config.swing_window - Simulation.MAX_INTERVAL + Simulation.TIME_EPSILON:
		options.append("Enter   Hit" if versus and not link and side == 1 else "Space   Hit")
		return "     ".join(options)
	for action: StringName in STROKES:
		if point.y - jump >= Shots.minimum(action, config) - Movement.EPSILON:
			var shot := Shots.classify(action, point, jump, config)
			options.append("%c   %s" % [keys.find_key(action), String(shot).capitalize()])
	if not versus and simulation.too_low and point.y - jump < config.smash_height:
		options.append("•   " + simulation.feedback)
	return "     ".join(options)
