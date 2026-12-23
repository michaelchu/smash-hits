extends RefCounted

## Stable athlete IDs. Parity selects the scoring side. XOR 2 selects
## a doubles partner. Every participant uses the same physical feet.
enum Kind { SINGLES, DOUBLES, VERSUS }
enum Pair { OPEN, MIXED_MAN, MIXED_WOMAN }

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

var kind: Kind
var pair := Pair.OPEN
var players: Array[Footwork] = []
var controllers: Array[Tactics] = []
var assigned := 1
var striker := -1

var _config: Config
var _coverage: Coverage
var _strategy: Strategy
var _serving := false
var _handoff := false
var _review := 0.0
var _commands: Array[Command] = []
var _seed: int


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
		players.append(Footwork.new(config, 1.0 if id % 2 == 0 else -1.0, speed, stats))
		_commands.append(Command.new())
		if id == 0:
			controllers.append(null)
		else:
			var profile := Tactics.Style.ALL_ROUNDER if id == ALLY else style
			if index:
				profile = Roster.player(index).style
			var skill := PARTNER_LEVEL if id == ALLY else level
			controllers.append(Tactics.new(stats.motion, _player_seed(id), skill, profile))

	if _coverage:
		for id in range(1, 4):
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
	for id in range(1, controllers.size()):
		controllers[id].restart(_player_seed(id))


func rest(game_break: bool) -> void:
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
	for id in players.size():
		if id > 0:
			controllers[id].reset_point()
		var side := 1 if id % 2 == 0 else -1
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
	var possession_changed := assigned % 2 != team
	assigned = team
	if board is Doubles:
		var stroke := players[hitter].stroke
		var preferred := _strategy.front[team]
		var specialist := net_specialist(team)
		if specialist >= 0 and stroke in [&"net", &"drop", &"slice", &"fast_drop"]:
			preferred = specialist
		elif specialist >= 0 and stroke in [&"lift", &"clear", &"attack_clear"]:
			preferred = specialist ^ 2
		elif stroke in [&"lift", &"clear"]:
			preferred ^= 2
		elif _strategy.target_phase[team] != Strategy.Phase.ATTACKING:
			preferred = _strategy.left[team] if bird.x < 0.0 else _strategy.left[team] ^ 2
		_serving = serving
		_handoff = false
		_review = _config.cpu_reaction[controllers[ALLY].difficulty]
		assigned = _coverage.chaser(
			team, players, bird, velocity, preferred, board.receiver_id() if serving else -1
		)
		_strategy.next_shot(players, hitter, assigned, bird, velocity, serving)
		if possession_changed:
			for feet in players:
				feet.cancel_swing()


## Let the partner fill in when the human hasn't covered a reachable lane.
## Only one automatic rescue per flight. A deliberate interception always
## remains legal, including after a handoff.
func _coordinate(dt: float, team: int, bird: Vector3, velocity: Vector3) -> void:
	if team == 0 and not _serving:
		_review -= dt
		var human := players[0]
		var partner := players[ALLY]
		if (
			assigned == ALLY
			and human.swing != &""
			and _coverage.can_intercept(human, bird, velocity, Shots.minimum(human.swing, _config))
		):
			assigned = 0
			_handoff = true
			partner.cancel_swing()
		elif not _handoff and _review <= 0 and human.swing == &"" and partner.swing == &"":
			_review = _config.cpu_replan[controllers[ALLY].difficulty]
			_review_assignment(bird, velocity)
	_strategy.update(players, assigned, bird, dt)


func _review_assignment(bird: Vector3, velocity: Vector3) -> void:
	var original := _coverage.forecast
	var other := assigned ^ 2
	var runner := players[other]
	var offset := original.slide(Vector3.UP) - runner.position
	# Let a human visibly running into the lane claim it, without
	# treating a stationary player near the flight as a request.
	if other == 0 and runner.velocity.dot(offset) <= 0.0:
		return
	if (
		offset.length() + _config.doubles_rotation_gap
		>= players[assigned].position.distance_to(original.slide(Vector3.UP))
	):
		return
	if _coverage.chaser(0, players, bird, velocity, assigned) == other:
		assigned = other
		_handoff = true
	else:
		_coverage.forecast = original


func prepare(
	dt: float,
	team: int,
	bird: Vector3,
	velocity: Vector3,
	cpu_enabled: bool,
	near: Command,
	far: Command,
	new_press: bool,
	incoming: StringName
) -> void:
	for id in players.size():
		# The near player's committed swing is now visible. Decide both
		# teams' coverage before any AI plans its next step.
		if id == 1 and _coverage:
			_coordinate(dt, team, bird, velocity)
		var feet := players[id]
		var command := _commands[id]
		var eligible := id % 2 == team
		var manual := id == 0 or (id == 1 and far != null)
		if manual:
			var input := near if id == 0 else far
			command.movement = input.movement
			command.sprint = input.sprint
			command.aim = input.aim
			command.action = input.action if new_press else &""
		elif cpu_enabled:
			_observe(id, dt, team, bird, velocity, command)
		else:
			command.movement = Vector2.ZERO
			command.action = &""
			command.sprint = false
		if not eligible:
			continue
		if manual:
			_control(feet, command, id, bird, incoming, new_press)
		elif command.action == &"jump":
			feet.jump()
		elif command.action != &"":
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)


func _control(
	feet: Footwork, command: Command, id: int, bird: Vector3, incoming: StringName, new_press: bool
) -> void:
	# A press starts preparation only on a live return. Holding a serve
	# through the opponent's shot cannot start a second stroke.
	if new_press and feet.charging and command.action not in [&"hold", &"release"]:
		feet.cancel_swing()
	match command.action:
		var action when Command.CHARGES.has(action):
			feet.begin_charge(command.movement, Command.CHARGES[action])
		&"release":
			feet.release_charge(bird, incoming)
			if feet.charge_armed:
				feet.approach = command.movement
		&"jump":
			feet.jump()
		&"", &"hold":
			if feet.swing == &"hit" and not feet.charge_armed:
				feet.try_rescue(bird, feet.approach)
		_:
			feet.prepare(command.action, command.aim, bird, command.movement, incoming)
	# A deliberate release locks the displayed target. Ordinary taps
	# and manual swings can still change direction until contact.
	if feet.charge_armed:
		# A direction still held from aiming must not pull the player
		# away during an early release. A fresh direction can move them.
		if command.movement == feet.approach:
			command.movement = Vector2.ZERO
			command.sprint = false
		else:
			feet.approach = Vector2.ZERO
	elif feet.charging or feet.swing != &"":
		feet.swing_aim = command.aim
		feet.swing_depth = signf(command.movement.y) * (-1 if id == 0 else 1)
		command.movement = Vector2.ZERO
		command.sprint = false


func _observe(
	id: int, dt: float, team: int, bird: Vector3, velocity: Vector3, out: Command
) -> void:
	var ai := controllers[id]
	var receiving := id == assigned if _coverage else id == team
	var own := players[id].position
	var other := players[1 - id % 2].position
	# The tactical model reads a far-side court. Mirror only longitudinal
	# coordinates for a near-side partner. X is still screen right.
	var mirror := Vector3(1, 1, -1) if id == ALLY else Vector3.ONE
	ai.observe(dt, receiving, bird * mirror, velocity * mirror, own * mirror, other * mirror)
	out.movement = Vector2(ai.direction.x, ai.direction.y * mirror.z)
	out.sprint = ai.sprint
	out.action = ai.action if receiving and ai.wants_swing else &""
	if receiving and ai.wants_jump:
		out.action = &"jump"
	out.aim = ai.aim
	if _coverage:
		var partner := players[id ^ 2].position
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
			Shots.minimum(feet.swing, _config),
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
