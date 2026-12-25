extends RefCounted

const Windup := preload("res://src/simulation/serve_windup.gd")
const ServeInput := Windup.ServeInput  # gdlint:ignore=constant-name

const Service := preload("res://src/controllers/serve_tactics.gd")
const Stats := preload("res://src/simulation/match_stats.gd")
const Seats := preload("res://src/simulation/seats.gd")
const Lineup := preload("res://src/simulation/lineup.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Doubles := preload("res://src/simulation/doubles.gd")
const Kind := Lineup.Kind  # gdlint:ignore=constant-name
const Board := preload("res://src/simulation/scoreboard.gd")
const Config := preload("res://src/simulation/config.gd")
const Landing := preload("res://src/simulation/shuttle_landing.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Shots := preload("res://src/simulation/shots.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Rules := preload("res://src/simulation/rules.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const DEFAULTS := preload("res://data/match.tres")
const HUMAN := 0
const CPU := 1
const MAX_INTERVAL := Config.INTERVAL
const TIME_EPSILON := Windup.TIME_EPSILON

var service: Service
var stats: Stats
var config: Config
var cpu_enabled := true
var practice := false
var best_rally := 0
var lineup: Lineup
var kind: Lineup.Kind:
	get:
		return lineup.kind
var server_id: int:
	get:
		return board.server_id() if board is Doubles else server
var hitter := -1
var human_feet: Footwork
var cpu_feet: Footwork
var human: Vector3:
	get:
		return human_feet.position
	set(value):
		human_feet.position = value
var cpu: Vector3:
	get:
		return cpu_feet.position
	set(value):
		cpu_feet.position = value
var bird: Vector3
var velocity: Vector3
var board: Board
var score: Array[int]:
	get:
		return board.score
var server: int:
	get:
		return board.server
var serve_remaining: float:
	get:
		return _windup.serve_remaining
var serve_short: bool:
	get:
		return _windup.serve_short
var serve_hold: float:
	get:
		return _windup.serve_hold
var serve_flick: bool:
	get:
		return _windup.serve_flick
var serve_aim: float:
	get:
		return _windup.serve_aim
var serve_depth: float:
	get:
		return _windup.serve_depth
var serve_input: int:
	get:
		return _windup.serve_input
var serving := false
var receiver: int
var strokes := 0
var launch_speed := 0.0
var waiting: bool
var pause: float
var feedback: String
var too_low := false
var outcome := Rules.Outcome.LIVE
var point_contact := Vector3.ZERO
var landing: Landing
var clipped_tape := false

var difficulty: int:
	get:
		return _controller.difficulty
var style: int:
	get:
		return _controller.style

# Local doubles uses the same four-seat rules as online doubles.
# Player 1 is always near. Player 2 occupies the near partner or far opener.
var local_second := -1

var _flight: Flight
var _contacts: Contacts
var _controller: Tactics
var _feedback_time: float
var _missed: StringName
var _single := Command.new()
var _local_inputs: Array[Command] = [null, null, null, null]
var _pair: Array[Command] = [null, null]
var _windup: Windup


func _init(
	seed_value: int = 11,
	settings: Config = null,
	mode := Board.Format.CLASSIC,
	level := Tactics.Difficulty.NORMAL,
	profile := Tactics.Style.ALL_ROUNDER,
	match_kind := Lineup.Kind.SINGLES,
	pairing := Lineup.Pair.OPEN,
	ids := PackedInt32Array()
) -> void:
	board = Doubles.new(mode) if match_kind == Lineup.Kind.DOUBLES else Board.new(mode)
	config = settings if settings != null else DEFAULTS.duplicate()
	_windup = Windup.new(config)
	lineup = Lineup.new(config, seed_value, level, profile, match_kind, pairing, ids)
	cpu_enabled = match_kind != Lineup.Kind.VERSUS
	human_feet = lineup.players[HUMAN]
	cpu_feet = lineup.players[CPU]
	_flight = Flight.new(config)
	_contacts = Contacts.new(_flight)
	_controller = lineup.controllers[CPU]
	restart()


func restart() -> void:
	service = Service.new(config)
	stats = Stats.new()
	best_rally = 0
	lineup.restart()
	board.restart(HUMAN)
	reset_point()


func reset_point() -> void:
	stats.pressured = false
	landing = null
	lineup.reset_point(board)
	_windup.reset()
	hitter = -1
	waiting = true
	pause = 0.0
	feedback = ""
	too_low = false
	_feedback_time = 0.0
	receiver = Seats.opponent_of(server)
	serving = false
	strokes = 0
	launch_speed = 0.0
	bird = service_point(config.serve_offset)
	velocity = Vector3.ZERO
	outcome = Rules.Outcome.LIVE
	point_contact = Vector3.ZERO
	clipped_tape = false


func reachable(body: Vector3) -> bool:
	var feet := human_feet if body.z > 0 else cpu_feet
	var relative := bird - Vector3.UP * feet.jump_height
	return feet.stroke_age >= config.swing_cooldown and Movement.reachable(body, relative, config)


func service_point(offset: Vector3) -> Vector3:
	var feet := lineup.players[server_id]
	var facing := 1.0 if server == HUMAN else -1.0
	var left := feet.stats.left
	return feet.position + offset * Vector3(-facing if left else facing, 1, facing)


func serve_progress() -> float:
	return _windup.serve_progress()


func _cpu_serve() -> void:
	var ai := lineup.controllers[server_id]
	var seat := lineup.assigned
	var adjustment := service.adjustment(
		seat, lineup.players[seat].position.z, ai.difficulty, board is Doubles
	)
	var choice := ai.choose_serve(board.service_sign(receiver), adjustment)
	_serve(choice != &"high", ai.aim if ai.singles else 0.0, choice == &"flick")


func _serve(short: bool, aim: float, flick := false) -> void:
	waiting = false
	_windup.begin(short, aim, flick, lineup.players[server_id].human_controlled)
	if short:
		bird = service_point(config.low_serve_offset)


func flicking() -> bool:
	return serve_flick


func serve_shot() -> Shots.Result:
	var shot := Shots.Result.new()
	shot.kind = &"serve"
	var side := board.service_sign(Seats.opponent_of(server))
	var wide := clampf(serve_aim, -1.0, 1.0) * side
	shot.target_x = side * lerpf(config.serve_x, config.aim_width if wide > 0 else 0.18, absf(wide))
	if flicking():
		shot.path = config.flick_serve
		shot.path.x += serve_depth * config.serve_depth_adjustment.y
	else:
		shot.path = config.short_serve if serve_short else config.serve
		var adjustment := config.serve_depth_adjustment
		shot.path.x += serve_depth * (adjustment.y if serve_short else adjustment.x)
	var back := config.long_service if board is Doubles else config.half_length
	shot.path.x = clampf(
		shot.path.x,
		config.short_service + config.serve_line_margin,
		back - config.serve_line_margin
	)
	return shot


func _launch_serve() -> void:
	var shot := serve_shot()
	service.launched(server, serve_short, flicking())
	hit(server_id, shot.target_x, shot.path.x, shot.path.y, shot.kind)
	if velocity.y <= 0.0 or bird.y + Rules.SHUTTLE_LENGTH >= Rules.MAX_SERVE_HEIGHT:
		_finish(Rules.Outcome.SERVICE)


func hit(
	player: int,
	x: float,
	depth: float,
	duration: float,
	kind: StringName = &"clear",
	pace := 1.0,
	contact_speed := 1.0
) -> void:
	landing = null
	serving = kind == &"serve"
	var feet := lineup.players[player]
	hitter = player
	feet.strike(kind, bird)
	waiting = false
	_feedback_time = 0.0
	feedback = ""
	too_low = false
	clipped_tape = false
	receiver = Seats.opponent_of(Seats.team_of(player))
	var target := Vector3(x, 0, depth if Seats.team_of(player) == CPU else -depth)
	velocity = Shots.launch(_flight, bird, target, duration, pace, kind, feet) * contact_speed
	launch_speed = velocity.length()
	strokes += 1
	best_rally = maxi(best_rally, strokes)
	lineup.next_shot(receiver, bird, velocity, board, serving, hitter, strokes)


func incoming_stroke() -> StringName:
	return lineup.players[hitter].stroke if hitter >= 0 else &""


func placement_sample(player: int) -> Vector2:
	if practice:
		return Vector2.ZERO
	var variation := lineup.sample(board, strokes, player, &"placement")
	if not lineup.players[player].human_controlled:
		var level := lineup.controllers[player].difficulty
		variation *= config.cpu_spread_ratio[level]
	return variation


func _return_shot(player: int) -> void:
	var feet := lineup.players[player]
	if serving and player != lineup.assigned:
		feet.strike(feet.swing, bird)
		_finish(Rules.Outcome.RECEIVER_FAULT)
		return
	var width := config.doubles_aim_width if board is Doubles else config.aim_width
	var x := clampf(feet.swing_aim, -1, 1) * width
	var feed := board.rally_practice and not feet.human_controlled
	var action := feet.swing
	if feed:
		action = &"clear"
		x = 0.0
		# A deep feed to the middle can leave the two CPUs rallying past
		# the front player. Feed their lane at a playable height instead.
		if board is Doubles and Seats.team_of(player) == CPU:
			x = clampf(human.x, -width, width)
			if human.z < config.start_depth and bird.y >= config.smash_height:
				action = &"drop"
	var pressured := feet.lunging() or config.is_attack(incoming_stroke())
	var cpu_return := cpu_enabled and not feet.human_controlled and not feed and not practice
	var shot := Shots.resolve(
		action,
		x,
		bird,
		feet,
		feet.stats.motion,
		0.0 if feed else feet.swing_depth,
		0.0 if feed else feet.charge_ratio,
		&"" if feet.charge_armed else incoming_stroke(),
		placement_sample(player),
		lineup.auto_plan(player)
	)
	var contact_speed := 1.0
	if cpu_return and not serving and not pressured:
		var level := lineup.controllers[player].difficulty
		# An off-centre hit loses speed at launch. The same flight and
		# tape rules decide whether the opponent can play the short reply.
		var contact := absf(lineup.sample(board, strokes, player, &"mishit").x)
		var threshold := config.cpu_mishit_threshold[level]
		if contact > threshold:
			var loss := sqrt(inverse_lerp(threshold, 1.0, contact))
			contact_speed -= config.cpu_mishit_loss * loss * feet.stats.precision
	if serving and serve_short and not flicking():
		service.returned_short(player, feet.position.z, shot.kind)
	var projected := lineup.target.landing
	var played_out := (
		not feet.human_controlled
		and projected != Vector3.ZERO
		and (
			Rules.court_landing(projected, receiver, board, serving, config)
			in [Rules.Outcome.OUT, Rules.Outcome.SERVICE]
		)
	)
	stats.returned(receiver, pressured, played_out)
	feet.quality = shot.quality
	feet.backhand = shot.backhand
	hit(player, shot.target_x, shot.path.x, shot.path.y, shot.kind, shot.pace, contact_speed)


func _finish(result: Rules.Outcome) -> void:
	too_low = false
	for feet in lineup.players:
		if feet.charging or feet.charge_armed or feet.queue_age >= 0.0:
			feet.cancel_swing()
	outcome = result
	point_contact = bird
	var winner := Rules.winner(result, receiver)
	var left_in := (
		cpu_enabled and lineup.leaving and not lineup.players[lineup.assigned].human_controlled
	)
	stats.finish(result, receiver, bird, board, config, left_in)
	board.award(winner)
	lineup.rest(board.game_over)
	if _controller.singles:
		_controller.singles.finish_point(winner == CPU)
	serving = false
	# A net fault is dead immediately, but the shuttle still falls back
	# onto the striker's side during the point announcement.
	if result == Rules.Outcome.NET:
		var rebound := Vector3(velocity.x, minf(velocity.y, 0.0), -velocity.z)
		velocity = (rebound * config.net_retention).limit_length(config.max_rebound_speed)
	elif bird.y > 0.0:
		# A high serve or wrong receiver fault can end play above the floor.
		velocity = Vector3.ZERO
	landing = Landing.new(config, bird, velocity)
	velocity = landing.velocity
	waiting = true
	pause = 1.0
	match result:
		Rules.Outcome.NET:
			feedback = "Net"
		Rules.Outcome.SHORT:
			feedback = "Fell short"
		Rules.Outcome.DOWN:
			feedback = "In"
		Rules.Outcome.OUT:
			feedback = "Out"
		Rules.Outcome.SERVICE:
			feedback = "Service fault"
		Rules.Outcome.RECEIVER_FAULT:
			feedback = "Wrong receiver"
	if board.rally_practice:
		feedback += "   •   %d %s" % [strokes, "shot" if strokes == 1 else "shots"]
		return
	var label := "Your point" if server == HUMAN else "CPU point"
	if lineup.four_seats:
		label = "Team A point" if server == HUMAN else "Team B point"
	elif kind == Kind.VERSUS:
		label = "Point for Player %d" % (server + 1)
	feedback += "   •   " + label
	if board.game_over:
		feedback = "You win" if server == HUMAN else "CPU wins"
		if lineup.four_seats:
			feedback = "Team A wins" if server == HUMAN else "Team B wins"
		elif kind == Kind.VERSUS:
			feedback = "Player %d wins" % (server + 1)
		feedback += " the match" if board.winner >= 0 else " the game"
	if board.changed_ends:
		feedback += "   •   Change ends"


func _after_point(dt: float) -> void:
	lineup.stop(dt)
	if landing and not landing.settled:
		landing.advance(dt, _contacts)
		bird = landing.position
		velocity = landing.velocity
	pause -= dt
	if pause <= TIME_EPSILON:
		# A fault high above the floor can outlast the usual announcement.
		if landing and not landing.settled and config.gravity > 0.0:
			pause = MAX_INTERVAL
			return
		pause = 0.0
		if not board.game_over:
			reset_point()


func step(
	dt: float,
	movement: Vector2,
	aim: float,
	action: StringName,
	sprint := false,
	fine := false,
	swipe_depth := INF
) -> void:
	if action == &"restart":
		restart()
		return
	_single.movement = movement
	_single.swipe_depth = swipe_depth
	_single.aim = aim
	_single.action = action
	_single.sprint = sprint and not fine
	_single.fine = fine
	step_pair(dt, _single, null)


func setup_local_doubles(together: bool) -> void:
	assert(kind == Kind.DOUBLES)
	local_second = Lineup.ALLY if together else CPU
	_local_inputs.fill(null)
	_local_inputs[HUMAN] = Command.new()
	_local_inputs[local_second] = Command.new()
	lineup.set_controls(_local_inputs, board)


func step_pair(dt: float, near: Command, far: Command) -> void:
	if local_second >= 0:
		assert(near != null and far != null)
		_local_inputs[HUMAN] = near
		_local_inputs[local_second] = far
		step_four(dt, _local_inputs)
		return
	_pair[0] = near
	_pair[1] = far
	_step(dt, _pair)


## Inputs are in stable athlete order [A1, B1, A2, B2]. Null is a simulated
## player, while an idle human still supplies an empty command.
func step_four(dt: float, inputs: Array[Command]) -> void:
	assert(kind == Kind.DOUBLES and inputs.size() == 4)
	lineup.set_controls(inputs, board)
	_step(dt, inputs)


func _step(dt: float, inputs: Array[Command]) -> void:
	# Sample once per input, before subdividing time. Commit the last visible
	# target even if the player lets go of the direction and shot together.
	if serve_input != ServeInput.LOCKED:
		var button := inputs[server_id] if server_id < inputs.size() else null
		if button and is_finite(button.swipe_depth) and button.action == &"":
			# A cancelled touch is not a serve release.
			reset_point()
			return
		var previous := serve_flick
		var held := _windup.sample(button, server, dt)
		if previous != serve_flick:
			bird = service_point(config.low_serve_offset if serve_flick else config.serve_offset)
		if held:
			if not is_finite(button.swipe_depth):
				lineup.players[server_id].serve_direction = button.movement.sign()
			return
	# Releasing an aim key during the windup frees it for a fresh step.
	if serve_remaining > 0.0 and server_id < inputs.size() and inputs[server_id]:
		lineup.filter_serve_movement(lineup.players[server_id], inputs[server_id].movement)
	# Each discrete button press belongs to one internal tick. Held
	# movement and aim persist, including over a 60 Hz caller's second tick.
	var new_press := true
	while dt > TIME_EPSILON:
		var interval := minf(dt, MAX_INTERVAL)
		_tick(interval, inputs, new_press)
		new_press = false
		dt -= interval


func _ready_action(near: Command, far: Command) -> void:
	var action := near.action
	if board.game_over:
		if action == &"serve" or (far and far.action == &"serve"):
			if board.next_game():
				reset_point()
			else:
				restart()
		return
	if (
		not board.rally_practice
		and kind == Kind.SINGLES
		and board.history.is_empty()
		and score == [0, 0]
	):
		match action:
			&"format":
				board = Board.new((int(board.format) + 1) % Board.Format.size() as Board.Format)
				reset_point()
				return
			&"style":
				if cpu_feet.stats.id:
					return
				_controller.style = (style + 1) % Tactics.Style.size()
				_controller.configure_singles(cpu_feet, human_feet)
				return
			&"level":
				_controller.difficulty = (difficulty + 1) % Tactics.Difficulty.size()
				_controller.configure_singles(cpu_feet, human_feet)
				return
	var input := far if far != null and server == CPU else near
	var manual := server_id == HUMAN or far != null
	if input.action == &"serve":
		if manual:
			_serve(false, input.aim)
		else:
			_cpu_serve()
	elif manual and input.action in [&"drop", &"charge_drop"]:
		_serve(true, input.aim)


func _ready_four(dt: float, inputs: Array[Command], new_press: bool) -> void:
	if board.game_over:
		# A fresh round requires a separate agreement between players.
		if board.winner == -1 and new_press:
			for sample in inputs:
				if sample and sample.action == &"serve" and board.next_game():
					reset_point()
					break
		return
	var sample := inputs[server_id]
	if not sample:
		if _windup.cpu_ready(dt):
			_cpu_serve()
		return
	_windup.wait_time = 0.0
	if new_press and sample.action in [&"serve", &"drop", &"charge_drop"]:
		_serve(sample.action != &"serve", sample.aim)


func _tick(dt: float, inputs: Array[Command], new_press: bool) -> void:
	if pause > 0:
		_after_point(dt)
		return
	if waiting:
		if inputs.size() == 4:
			_ready_four(dt, inputs, new_press)
		elif new_press:
			_ready_action(inputs[0], inputs[1])
		if waiting:
			return
		new_press = false
	if serve_remaining > 0.0:
		if _windup.advance(dt):
			_launch_serve()
		return
	_feedback_time -= dt
	lineup.prepare(dt, receiver, bird, velocity, cpu_enabled, inputs, new_press, incoming_stroke())
	var swing := human_feet.swing if receiver == HUMAN else &""
	# A net crossing or racket event only consumes the time up to contact.
	while dt > TIME_EPSILON and not waiting:
		dt -= _play_segment(dt)
		if receiver == CPU:
			swing = &""
	if waiting:
		_after_point(dt)
		return
	if lineup.four_seats:
		return
	# Don't call a buffered tap a miss while it can still connect.
	if swing != &"":
		_feedback_time = 0.0
		var low := (
			velocity.y <= 0.0
			and (
				bird.y - human_feet.jump_height
				< (
					config.pickup_min_height
					if human_feet.pickup
					else Shots.contact_minimum(swing, human_feet, config, bird.z)
				)
			)
		)
		if human_feet.swing == &"" or (low and reachable(human)):
			_feedback_time = 0.4
			_missed = swing
	_update_feedback()


func _update_feedback() -> void:
	too_low = false
	if _feedback_time <= 0.0:
		feedback = ""
	elif bird.y - human_feet.jump_height > config.max_contact:
		feedback = "Too early   •   Wait for the shuttle to drop"
	elif not reachable(human):
		feedback = "Move closer to the shuttle"
	elif bird.y - human_feet.jump_height < Shots.minimum(_missed, config, bird.z):
		too_low = true
		feedback = "Too low to " + _missed
	else:
		_feedback_time = 0.0
		feedback = ""


func _play_segment(seconds: float) -> float:
	var time := _contacts.trace(bird, velocity, seconds)
	var end := _contacts.end
	var fraction := lineup.preview(time, receiver, bird, end.position)
	if fraction >= 0.0:
		lineup.commit(fraction)
		bird = bird.lerp(end.position, fraction)
		_return_shot(lineup.striker)
		return time * fraction

	lineup.commit()
	bird = end.position
	velocity = end.velocity
	match _contacts.surface:
		Contacts.Surface.FLOOR:
			_finish(Rules.court_landing(bird, receiver, board, serving, config))
		Contacts.Surface.NET_PLANE:
			if absf(bird.x) > config.doubles_half_width + config.cork_radius:
				return time
			var clearance := _contacts.clearance()
			if clearance < 0.0:
				_finish(Rules.Outcome.NET)
			elif clearance < config.cork_radius:
				velocity = _contacts.deflect()
				clipped_tape = true
				lineup.next_shot(receiver, bird, velocity, board, serving, hitter, strokes)
	return time


func sync_state() -> Array:
	return [
		bird,
		velocity,
		receiver,
		waiting,
		serving,
		pause,
		hitter,
		strokes,
		outcome,
		clipped_tape,
		cpu_enabled,
		board.sync_state(),
		lineup.sync_state(),
		_windup.sync_state(),
		service.sync_state(),
		stats.sync_state(),
		landing.sync_state() if landing else null
	]
