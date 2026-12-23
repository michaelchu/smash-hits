extends RefCounted

## Stable athlete IDs. Parity selects the scoring side. XOR 2 selects
## a doubles partner. Every participant uses the same physical feet.
enum Kind { SINGLES, DOUBLES, VERSUS }
enum Pair { OPEN, MIXED_MAN, MIXED_WOMAN }

const Seats := preload("res://src/simulation/seats.gd")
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
const Shots := preload("res://src/simulation/shots.gd")

const ALLY := 2
const PARTNER_LEVEL := Tactics.Difficulty.NORMAL

var target: ReturnTarget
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
		var stats := Footwork.Modifiers.new(config, index)
		var speed := stats.motion.human_speed if controlled else stats.motion.cpu_speed
		players.append(Footwork.new(config, 1.0 if Seats.team_of(id) == 0 else -1.0, speed, stats))
		players[id].human_controlled = controlled
		_commands.append(Command.new())
		if id == 0 and not _coverage:
			controllers.append(null)
		else:
			var profile := Tactics.Style.ALL_ROUNDER if id == ALLY else style
			if index:
				profile = Roster.player(index).style
			var skill := PARTNER_LEVEL if id == ALLY else level
			controllers.append(Tactics.new(stats.motion, _player_seed(id), skill, profile))

	if _coverage:
		for id in 4:
			controllers[id].configure_doubles(players, id)
	elif kind == Kind.SINGLES:
		controllers[1].configure_singles(players[1], players[0])


## Named pairs compare skills. Classic mixed teams favor Azure and Gold. IDs stay
## attached to the controls, even when the human chooses Azure.
func net_specialist(team: int) -> int:
	var first := players[team].stats.id
	var second := players[team + 2].stats.id
	if first or second:
		var edge := Roster.player(first).front_score() - Roster.player(second).front_score()
		if edge != 0:
			return team if edge > 0 else team + 2
	if pair == Pair.OPEN:
		return -1
	if team == 1:
		return 1
	return 0 if pair == Pair.MIXED_WOMAN else ALLY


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
		if feet.stats.id:
			feet.endurance = clampf(
				(
					feet.endurance
					- feet.exertion * _config.endurance_cost
					+ refill * feet.stats.recovery
				),
				_config.endurance_floor,
				1.0
			)
		feet.exertion = 0.0


func reset_point(board: Board) -> void:
	target.center = Vector3.INF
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


func next_shot(
	team: int, bird: Vector3, velocity: Vector3, board: Board, serving: bool, hitter: int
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
	for id in players.size():
		players[id].return_center = target.center if Seats.team_of(id) == team else Vector3.INF


## Let the partner fill in when the human hasn't covered a reachable lane.
## Only one automatic rescue per flight. A deliberate interception always
## remains legal, including after a handoff.
func _coordinate(dt: float, team: int, bird: Vector3, velocity: Vector3) -> void:
	if not _serving and _is_manual(team) != _is_manual(team + 2):
		_review -= dt
		var id := team if _is_manual(team) else team + 2
		var human := players[id]
		var partner := players[Seats.partner_of(id)]
		if (
			assigned != id
			and human.swing != &""
			and _coverage.can_intercept(human, bird, velocity, Shots.minimum(human.swing, _config))
		):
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
		command.sprint = sample.sprint
		command.aim = sample.aim
		command.action = sample.action if new_press else &""
		if Seats.team_of(id) == team:
			_control(players[id], command, bird, incoming, new_press)
			_time_jump(players[id], dt)
			_aim(players[id], command, id)
	if _coverage:
		_coordinate(dt, team, bird, velocity)
	for id in players.size():
		if id < inputs.size() and inputs[id] != null:
			continue
		var command := _commands[id]
		if not cpu_enabled:
			command.movement = Vector2.ZERO
			command.action = &""
			command.sprint = false
			continue
		_observe(id, dt, team, bird, velocity, command)
		var feet := players[id]
		if command.action != &"":
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)
		elif controllers[id].wants_jump and target.jump_wait(feet) <= dt * 0.5:
			feet.jump()


func _time_jump(feet: Footwork, dt: float) -> void:
	feet.jump_pending = false
	if feet.queue_age < 0 or feet.swing not in [&"hit", &"smash"]:
		return
	var wait := target.jump_wait(feet)
	if not is_finite(wait):
		return
	if wait > dt * 0.5:
		feet.jump_pending = true
	elif feet.jump():
		# Lock the attack so small reach changes cannot turn it into a clear.
		feet.swing = &"smash"
		feet.jump_error = absf(target.peak_offset() - feet.queue_age)


func _control(
	feet: Footwork, command: Command, bird: Vector3, incoming: StringName, new_press: bool
) -> void:
	# A press starts preparation only on a live return. Holding a serve
	# through the opponent's shot cannot start a second stroke.
	if command.action in [&"mine", &"yours"]:
		command.action = &"hold" if feet.charging else &""
	if new_press and feet.charging and command.action not in [&"hold", &"release"]:
		feet.cancel_swing()
	match command.action:
		var action when Command.CHARGES.has(action):
			feet.begin_charge(command.movement, Command.CHARGES[action], bird, incoming)
		&"release":
			feet.release_charge(bird, incoming)
			if feet.charge_armed:
				feet.approach = command.movement
		&"", &"hold":
			if (feet.swing == &"hit" or feet.pickup) and not feet.charge_armed:
				feet.try_rescue(bird, feet.approach, incoming)
		_:
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)


func _aim(feet: Footwork, command: Command, id: int) -> void:
	# A jump can have a long delay between release and contact. Keep
	# steering the racket throughout that delay, including takeoff.
	var jumping := feet.jump_pending or (feet.airborne() and feet.swing == &"smash")
	if feet.charge_armed and not jumping:
		# A direction still held from aiming must not pull the player
		# away during an early release. A fresh direction can move them.
		if command.movement == feet.approach:
			command.movement = Vector2.ZERO
			command.sprint = false
		else:
			feet.approach = Vector2.ZERO
	elif feet.charging or feet.swing != &"":
		# Releasing the direction keys keeps the last jump target.
		if not jumping or command.aim != 0.0 or command.movement.y != 0.0:
			feet.swing_aim = command.aim
			feet.swing_depth = signf(command.movement.y) * (-1 if Seats.team_of(id) == 0 else 1)
		command.movement = Vector2.ZERO
		command.sprint = false


func movement(id: int) -> Vector2:
	return _commands[id].movement


func _observe(
	id: int, dt: float, team: int, bird: Vector3, velocity: Vector3, out: Command
) -> void:
	var ai := controllers[id]
	var receiving := id == assigned if _coverage else id == team
	var own := players[id].position
	var other := players[Seats.opponent_of(Seats.team_of(id))].position
	# The tactical model reads a far-side court. Mirror only longitudinal
	# coordinates for a near-side partner. X is still screen right.
	var mirror := Vector3(1, 1, -1) if Seats.team_of(id) == 0 else Vector3.ONE
	ai.observe(dt, receiving, bird * mirror, velocity * mirror, own * mirror, other * mirror)
	out.movement = Vector2(ai.direction.x, ai.direction.y * mirror.z)
	out.sprint = ai.sprint
	out.action = ai.action if receiving and ai.wants_swing else &""
	out.aim = ai.aim
	if _coverage:
		var partner := players[Seats.partner_of(id)].position
		if not receiving:
			var goal := _strategy.goals[id]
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
		feet.preview(command.movement, time, command.sprint)
	if _coverage:
		_separate(players[0], players[2])
		_separate(players[1], players[3])
	for id in range(team, players.size(), 2):
		var feet := players[id]
		if feet.swing == &"":
			continue
		var start := bird - Vector3.UP * feet.jump_height
		var finish := end - Vector3.UP * feet.height_after(time)
		var available := maxf(0.0, _config.swing_cooldown - feet.stroke_age) / time
		var fraction := Movement.contact_fraction(
			feet.position,
			feet.predicted(),
			start,
			finish,
			_config.reach,
			_config.pickup_min_height if feet.pickup else Shots.minimum(feet.swing, _config),
			_config.max_contact,
			available,
			_config
		)
		if fraction >= 0 and fraction < first and feet.swing_active_at(time * fraction):
			first = fraction
			striker = id
	return first if striker >= 0 else -1.0


func _separate(a: Footwork, b: Footwork) -> void:
	var before := a.position - b.position
	var delta := a.predicted() - b.predicted()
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
