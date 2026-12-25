extends RefCounted

## Stable athlete IDs. Parity selects the scoring side. XOR 2 selects
## a doubles partner. Every participant uses the same physical feet.
enum Kind { SINGLES, DOUBLES, VERSUS }

const Rules := preload("res://src/simulation/rules.gd")
const Shots := preload("res://src/simulation/shots.gd")
const Seats := preload("res://src/simulation/seats.gd")
const ReturnInput := preload("res://src/simulation/return_input.gd")
const ReturnTarget := preload("res://src/simulation/return_target.gd")
const Roster := preload("res://src/players/roster.gd")
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Command := preload("res://src/simulation/player_command.gd")
const Strategy := preload("res://src/simulation/doubles_strategy.gd")
const Coverage := preload("res://src/simulation/doubles_coverage.gd")
const Doubles := preload("res://src/simulation/doubles.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Movement := preload("res://src/simulation/movement.gd")

const Pair := Roster.Pair  # gdlint:ignore=constant-name
const ALLY := 2
const PARTNER_LEVEL := Tactics.Difficulty.NORMAL

var target: ReturnTarget
var leaving := false
var kind: Kind
var pair := Pair.OPEN
var players: Array[Footwork] = []
var controllers: Array[Tactics] = []
var assigned := 1
var striker := -1
var four_seats := false
var call_id := -1
var call_action: StringName
var call_time := 0.0

var _config: Config
var _coverage: Coverage
var _strategy: Strategy
var _serving := false
var _handoff := false
var _review := 0.0
var _commands: Array[Command] = []
var _seed: int
var _manual := 1


func _init(
	config: Config,
	seed_value: int,
	level: int,
	style: int,
	format: Kind,
	pairing := Pair.OPEN,
	ids := PackedInt32Array()
) -> void:
	_config = config
	target = ReturnTarget.new(config)
	_seed = seed_value
	kind = format
	if kind == Kind.DOUBLES:
		pair = pairing
		_coverage = Coverage.new(config, level, PARTNER_LEVEL)
		_strategy = Strategy.new(config, level, PARTNER_LEVEL)
	for id in 4 if _coverage else 2:
		var controlled := id == 0 or kind == Kind.VERSUS
		var index := Roster.slot(ids, id)
		var stats := Footwork.Modifiers.new(config, index, id)
		# Full doubles aim leaves a smaller margin and the partner AI
		# attempts more stretched interceptions. Keep the same help for all seats.
		if _coverage:
			stats.precision *= config.doubles_error_ratio
			if Roster.Teams.valid(index) and Roster.slot(ids, id ^ 2) == (index ^ 1):
				var cohesion := (Roster.Teams.chemistry(index) - 80) / 20.0
				stats.precision *= 1.0 - config.chemistry_error_range * cohesion
		var speed := stats.motion.human_speed if controlled else stats.motion.cpu_speed
		players.append(Footwork.new(config, 1.0 if Seats.team_of(id) == 0 else -1.0, speed, stats))
		players[id].human_controlled = controlled
		_commands.append(Command.new())
		if id == 0 and not _coverage:
			controllers.append(null)
		else:
			var profile := Tactics.Style.ALL_ROUNDER if id == ALLY else style
			if stats.id:
				profile = Roster.player(index).style
			var skill := PARTNER_LEVEL if id == ALLY else level
			controllers.append(Tactics.new(stats.motion, _player_seed(id), skill, profile))

	if _coverage:
		for id in 4:
			controllers[id].configure_doubles(players, id)
	elif kind == Kind.SINGLES:
		controllers[1].configure_singles(players[1], players[0])


## Named pairs compare skills. Classic mixed teams favor Players 3 and 2 at the net. IDs stay
## attached to the controls, even when the human chooses Player 3.
func net_specialist(team: int) -> int:
	var first := players[team].stats.id
	var second := players[team + 2].stats.id
	if Roster.Teams.valid(first) and second == (first ^ 1):
		var a := Roster.player(first)
		var b := Roster.player(second)
		if a.style != b.style:
			if a.style == Tactics.Style.TECHNICIAN or b.style == Tactics.Style.ATTACKER:
				return team
			if b.style == Tactics.Style.TECHNICIAN or a.style == Tactics.Style.ATTACKER:
				return team + 2
	if first or second:
		var edge := Roster.player(first).front_score() - Roster.player(second).front_score()
		if edge != 0:
			return team if edge > 0 else team + 2
	if pair not in [Pair.MIXED_MAN, Pair.MIXED_WOMAN]:
		return -1
	if team == 1:
		return 1
	return 0 if pair == Pair.MIXED_WOMAN else ALLY


## Only visible positions, motion and previous strokes inform Space.
func auto_plan(id: int) -> Shots.Plan:
	var plan := Shots.Plan.new()
	var own := players[id]
	plan.previous = own.stroke
	match Roster.player(own.stats.id).style:
		Tactics.Style.ATTACKER:
			plan.style = Shots.Style.ATTACK
		Tactics.Style.TECHNICIAN:
			plan.style = Shots.Style.TOUCH
		Tactics.Style.DEFENDER:
			plan.style = Shots.Style.SAFE
		Tactics.Style.COUNTERATTACKER:
			plan.style = Shots.Style.COUNTER
	if kind == Kind.DOUBLES:
		var partner := players[Seats.partner_of(id)]
		var ready := (
			partner.recovery <= 0.0
			and partner.energy >= _config.fatigue_threshold
			and not partner.diving
			and not partner.lunging()
			and not partner.airborne()
		)
		plan.rear_support = ready and absf(partner.position.z) >= _config.net_support_depth
		plan.front_support = ready and absf(partner.position.z) <= _config.net_play_depth
	var team := Seats.team_of(id)
	for rival in range(Seats.opponent_of(team), players.size(), 2):
		plan.observe(players[rival], _config)
	return plan


func _player_seed(id: int) -> int:
	return _seed + (id - 1) * 7919


func restart() -> void:
	for feet in players:
		feet.endurance = 1.0
	for id in controllers.size():
		if controllers[id]:
			controllers[id].restart(_player_seed(id))


func rest(game_break: bool) -> void:
	_clear_call()
	var refill := _config.game_rest if game_break else _config.point_rest
	for feet in players:
		feet.endurance = clampf(
			feet.endurance - feet.exertion * _config.endurance_cost + refill * feet.stats.recovery,
			_config.endurance_floor,
			1.0
		)
		feet.exertion = 0.0


func reset_point(board: Board) -> void:
	target.center = Vector3.INF
	leaving = false
	_clear_call()
	for id in players.size():
		if controllers[id]:
			controllers[id].reset_point()
		var side := 1 if Seats.team_of(id) == 0 else -1
		var x := board.service_sign(id) * _config.service_stance
		var start := Vector3(x, 0, side * _config.start_depth)
		if board is Doubles:
			start = board.start_position(id, _config)
		players[id].reset(start)
	assigned = board.receiver_id() if board is Doubles else 1 - board.server
	striker = -1

	if board is Doubles:
		_strategy.reset(players, board.server_id(), assigned)
		_coverage.forecast = players[assigned].position
		_serving = true
		_handoff = false


## Every slot can change hands. Keep motion, energy, positioning and randomness
## intact across a takeover, but discard a disconnected player's pending shot.
func set_controls(inputs: Array[Command], board: Board) -> void:
	if not four_seats:
		four_seats = true
		var level := controllers[1].difficulty
		if level != PARTNER_LEVEL:
			controllers[ALLY].difficulty = level
			_coverage = Coverage.new(_config, level, level)
			_coverage.forecast = players[assigned].position
			_strategy = Strategy.new(_config, level, level)
			_strategy.reset(players, board.server_id(), board.receiver_id())
	for id in 4:
		var human := inputs[id] != null
		if human == _is_manual(id):
			continue
		_manual ^= 1 << id
		var feet := players[id]
		feet.human_controlled = human
		feet.top_speed = feet.stats.motion.human_speed if human else feet.stats.motion.cpu_speed
		feet.cancel_swing()
		controllers[id].reset_point()
		if call_id == id:
			_clear_call()


func _is_manual(id: int) -> bool:
	return (_manual & (1 << id)) != 0


func _clear_call() -> void:
	call_time = 0.0
	call_action = &""
	call_id = -1


func formation_name(team: int) -> String:
	return Strategy.Phase.keys()[_strategy.phase[team]].capitalize()


func role_name(id: int) -> String:
	return _strategy.role(id)


func cover_target(id: int) -> Vector3:
	if assigned == id:
		return _coverage.forecast.slide(Vector3.UP)
	return _strategy.goals[id]


## Address each draw by rally and stroke. Replanning after a tape clip
## and sampling the same shot for a guide never consume another draw.
func sample(board: Board, stroke_index: int, seat: int, purpose: StringName) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_seed, board.history.size(), board.score, stroke_index, seat, purpose])
	return Vector2(rng.randf() - rng.randf(), rng.randf() - rng.randf())


func _leave_forecast(team: int, board: Board, serving: bool, stroke_index: int) -> bool:
	if target.landing == Vector3.ZERO:
		return false
	var reader := team
	if players[team].human_controlled:
		if not _coverage or players[team + 2].human_controlled:
			return false
		reader += 2
	var error := (
		sample(board, stroke_index, team, &"line")
		* _config.cpu_line_error[controllers[reader].difficulty]
	)
	var perceived := target.landing + Vector3(error.x, 0, error.y)
	return (
		Rules.court_landing(perceived, team, board, serving, _config)
		in [Rules.Outcome.OUT, Rules.Outcome.SERVICE]
	)


func next_shot(
	team: int,
	bird: Vector3,
	velocity: Vector3,
	board: Board,
	serving: bool,
	hitter: int,
	stroke_index := 0
) -> void:
	var possession_changed := Seats.team_of(assigned) != team
	assigned = team
	if board is Doubles:
		var stroke := players[hitter].stroke
		var preferred := _strategy.front[team]
		var specialist := net_specialist(team)
		if specialist >= 0 and stroke in [&"net", &"drop", &"slice", &"fast_drop", &"block"]:
			preferred = specialist
		elif specialist >= 0 and stroke in [&"lift", &"clear", &"attack_clear"]:
			preferred = Seats.partner_of(specialist)
		elif stroke in [&"lift", &"clear"]:
			preferred = Seats.partner_of(preferred)
		elif _strategy.target_phase[team] != Strategy.Phase.ATTACKING:
			preferred = (
				_strategy.left[team] if bird.x < 0.0 else Seats.partner_of(_strategy.left[team])
			)
		_serving = serving
		_handoff = false
		_review = _config.cpu_reaction[controllers[ALLY].difficulty]
		assigned = _coverage.chaser(
			team, players, bird, velocity, preferred, board.receiver_id() if serving else -1
		)
		_strategy.next_shot(players, hitter, assigned, bird, velocity, serving)
		if possession_changed:
			_clear_call()
			for feet in players:
				feet.cancel_swing()

	# A tape clip can move the target partway through the same flight.
	target.plan(bird, velocity, players[assigned].position, players[hitter])
	leaving = _leave_forecast(team, board, serving, stroke_index)
	if leaving:
		for id in range(team, players.size(), 2):
			if not players[id].human_controlled:
				players[id].cancel_swing()
	for id in players.size():
		var receiving := Seats.team_of(id) == team
		players[id].return_center = target.center if receiving else Vector3.INF
		players[id].low_forecourt = receiving and target.low_forecourt


## Let the partner fill in when the human hasn't covered a reachable lane.
## Only one automatic rescue per flight. A deliberate interception always
## remains legal, including after a handoff.
func _coordinate(dt: float, team: int, bird: Vector3, velocity: Vector3) -> void:
	if not _serving and _is_manual(team) != _is_manual(team + 2):
		_review -= dt
		var id := team if _is_manual(team) else team + 2
		var human := players[id]
		var partner := players[Seats.partner_of(id)]
		if assigned != id and human.swing != &"" and _coverage.can_intercept(human, bird, velocity):
			assigned = id
			_handoff = true
			partner.cancel_swing()
		elif (
			not _handoff
			and call_id < 0
			and _review <= 0
			and human.swing == &""
			and partner.swing == &""
		):
			_review = _config.cpu_replan[controllers[ALLY].difficulty]
			_review_assignment(bird, velocity)
	_strategy.update(players, assigned, bird, dt)


func _review_assignment(bird: Vector3, velocity: Vector3) -> void:
	var original := _coverage.forecast
	var other := Seats.partner_of(assigned)
	var runner := players[other]
	var offset := original.slide(Vector3.UP) - runner.position
	# Let a human visibly running into the lane claim it, without
	# treating a stationary player near the flight as a request.
	if _is_manual(other) and runner.velocity.dot(offset) <= 0.0:
		return
	if (
		offset.length() + _config.doubles_rotation_gap
		>= players[assigned].position.distance_to(original.slide(Vector3.UP))
	):
		return
	if _coverage.chaser(Seats.team_of(assigned), players, bird, velocity, assigned) == other:
		assigned = other
		_handoff = true
	else:
		_coverage.forecast = original


## Calls are advice to a human partner. They steer AI coverage, but never
## change legal reach, force a swing or override the service diagonal.
func _call(inputs: Array[Command], team: int, dt: float, new_press: bool) -> void:
	if call_id >= 0:
		call_time -= dt
		if call_time <= 0.0:
			_clear_call()
	if _serving or not new_press:
		return
	for id in range(team, 4, 2):
		var sample := inputs[id]
		if not sample or sample.action not in [&"mine", &"yours"]:
			continue
		call_id = id
		call_action = sample.action
		call_time = _config.doubles_call_duration
		assigned = id if sample.action == &"mine" else Seats.partner_of(id)
		if assigned == id and not _is_manual(Seats.partner_of(id)):
			players[Seats.partner_of(id)].cancel_swing()
		break


## Suppress only directions carried over from aiming a serve or a touch shot. A
## newly pressed axis can move immediately, even while the other is still held.
func filter_aim_movement(feet: Footwork, move: Vector2) -> Vector2:
	if feet.stroke != &"" and feet.stroke_age >= _config.aim_move_grace:
		feet.aim_direction = Vector2.ZERO
	for axis in 2:
		if move[axis] * feet.aim_direction[axis] > 0:
			move[axis] = 0
		else:
			feet.aim_direction[axis] = 0
	return move


func prepare(
	dt: float,
	team: int,
	bird: Vector3,
	velocity: Vector3,
	cpu_enabled: bool,
	inputs: Array[Command],
	new_press: bool,
	incoming: StringName
) -> void:
	if four_seats:
		_call(inputs, team, dt, new_press)
	# Sample all humans before either pair's AI plans the next step.
	for id in inputs.size():
		var sample := inputs[id]
		if sample == null:
			continue
		var command := _commands[id]
		command.movement = sample.movement
		if players[id].aim_direction != Vector2.ZERO:
			command.movement = filter_aim_movement(players[id], sample.movement)
		command.sprint = sample.sprint
		command.fine = sample.fine
		command.aim = sample.aim
		command.gesture = sample.gesture
		command.action = sample.action if new_press else &""
		if Seats.team_of(id) == team:
			ReturnInput.prepare(
				players[id], command, team, target, bird, incoming, dt, new_press, velocity
			)
		else:
			ReturnInput.watch(players[id], command, dt, new_press)
	if _coverage:
		_coordinate(dt, team, bird, velocity)
	for id in players.size():
		if id < inputs.size() and inputs[id] != null:
			continue
		var command := _commands[id]
		command.fine = false
		if not cpu_enabled:
			command.movement = Vector2.ZERO
			command.action = &""
			command.sprint = false
			continue
		_observe(id, dt, team, bird, velocity, command, incoming)
		var feet := players[id]
		if command.action != &"":
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)
		elif controllers[id].wants_jump and target.jump_wait(feet) <= dt * 0.5:
			feet.jump()
	for id in players.size():
		if Seats.team_of(id) == team:
			players[id].try_dive(bird, velocity, _config.is_attack(incoming))


func movement(id: int) -> Vector2:
	return _commands[id].movement


func _observe(
	id: int,
	dt: float,
	team: int,
	bird: Vector3,
	velocity: Vector3,
	out: Command,
	incoming: StringName
) -> void:
	var ai := controllers[id]
	var receiving := id == assigned if _coverage else id == team
	var leave := leaving and Seats.team_of(id) == team
	if leave:
		receiving = false
	var own := players[id].position
	var other := players[Seats.opponent_of(Seats.team_of(id))].position
	# The tactical model reads a far-side court. Mirror only longitudinal
	# coordinates for a near-side partner. X is still screen right.
	var mirror := Vector3(1, 1, -1) if Seats.team_of(id) == 0 else Vector3.ONE
	ai.observe(
		dt, receiving, bird * mirror, velocity * mirror, own * mirror, other * mirror, incoming
	)
	out.movement = Vector2(ai.direction.x, ai.direction.y * mirror.z)
	out.sprint = ai.sprint
	out.action = ai.action if receiving and ai.wants_swing else &""
	out.aim = ai.aim
	if _coverage:
		var partner := players[Seats.partner_of(id)].position
		if not receiving:
			var goal := _strategy.goals[id]
			if leave:
				var lane := -1.0 if _strategy.left[team] == id else 1.0
				goal = Vector3(
					lane * _config.doubles_half_width * 0.5, 0, signf(own.z) * _config.start_depth
				)
			ai.cover(goal * mirror)
			out.sprint = false
			out.movement = (Vector2(goal.x - own.x, goal.z - own.z) / 0.4).limit_length()
		out.movement = _coverage.steer(id, own, partner, out.movement)


## Find the first legal contact across every swing. Equal-time ties go
## to the lower ID, giving the controlled player priority over a partner.
func preview(time: float, team: int, bird: Vector3, end: Vector3) -> float:
	var first := INF
	striker = -1
	for id in players.size():
		var feet := players[id]
		var command := _commands[id]
		feet.preview(command.movement, time, command.sprint, command.fine)
	if _coverage:
		_separate(players[0], players[2])
		_separate(players[1], players[3])
	for id in range(team, players.size(), 2):
		var feet := players[id]
		if feet.swing == &"":
			continue
		var fraction := Movement.racket_fraction(feet, bird, end, time, feet.swing, _config)
		if fraction >= 0 and fraction < first and feet.swing_active_at(time * fraction):
			first = fraction
			striker = id
	return first if striker >= 0 else -1.0


func _separate(a: Footwork, b: Footwork) -> void:
	var before := a.position - b.position
	var delta := a.predicted - b.predicted
	var gap := _config.teammate_spacing
	if delta.length_squared() >= gap * gap:
		# A racket hit can commit just the middle of a glancing pass.
		# Check the nearest point when it lies between two safe endpoints.
		var step := delta - before
		if before.dot(step) >= 0.0 or delta.dot(step) <= 0.0:
			return
		var closest := before - step * (before.dot(step) / step.length_squared())
		if closest.length_squared() >= gap * gap:
			return
	var normal := before.normalized()
	if normal.is_zero_approx():
		normal = Vector3.RIGHT
	var overlap := gap - delta.dot(normal)
	var pushed := a.separate(normal, overlap * 0.5)
	var remaining := overlap - pushed
	# At a corner, different boundaries can block each partner's push.
	# A full pass then leaves at most normal.x² * normal.z² (<= 1/4)
	# of the overlap. Bound the passes in case float rounding stalls.
	for iteration in 10:
		remaining -= b.separate(-normal, remaining)
		if remaining <= Movement.EPSILON:
			break
		remaining -= a.separate(normal, remaining)
		if remaining <= Movement.EPSILON:
			break


func commit(fraction := 1.0) -> void:
	for id in players.size():
		players[id].commit(fraction, id == striker)


func stop(dt: float) -> void:
	for feet in players:
		feet.stop(dt)


func sync_state() -> Array:
	var state := [
		_seed,
		kind,
		pair,
		leaving,
		striker,
		four_seats,
		assigned,
		call_id,
		call_action,
		call_time,
		_manual,
		_serving,
		_handoff,
		_review,
		target.sync_state()
	]
	if _strategy:
		state.append(_strategy.sync_state())
	for id in players.size():
		state.append(players[id]._sync_state())
		if controllers[id]:
			state.append(controllers[id].sync_state())
	return state
