extends RefCounted

## A CPU on the -Z side. Observe once per live tick, then send its requests
## through the same footwork, contact and shot resolution as a human's.
enum Difficulty { EASY, NORMAL, HARD }
enum Style { ALL_ROUNDER, ATTACKER, DEFENDER, TECHNICIAN, COUNTERATTACKER }

const Service := preload("res://src/controllers/serve_tactics.gd")
const Singles := preload("res://src/controllers/singles_strategy.gd")
const SoloMovement := preload("res://src/controllers/singles_movement.gd")
const DoublesTactics := preload("res://src/controllers/doubles_tactics.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Coverage := preload("res://src/simulation/doubles_coverage.gd")
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")

const STYLES := ["All-rounder", "Attacker", "Defender", "Technician", "Counter"]
const LEVELS := ["Easy", "Normal", "Hard"]
const FORECAST_STEP := 1.0 / 30.0
const SHOTS := [&"clear", &"drop", &"smash", &"drive"]
# Relative preferences in SHOTS order, before court position and height.
const PREFERENCES := [
	Vector4(3, 3, 3, 2),
	Vector4(1, 1, 8, 3),
	Vector4(8, 2, 1, 2),
	Vector4(2, 8, 1, 2),
	Vector4(2, 1, 2, 8),
]
const JUMP_WEIGHT := [1.0, 1.45, 0.38, 0.65, 0.42]
const BASE_DEPTH := [3.45, 3.1, 3.95, 2.9, 3.7]
const SHORT_SERVE := [0.35, 0.50, 0.15, 0.65, 0.40]

var difficulty: int

var style: int
var direction := Vector2.ZERO
var sprint := false
var wants_swing := false
var action: StringName = &""
var aim := 0.0

var singles: Singles
var recovery_target := Vector3.INF
var interception := Vector3.INF
var planned_shot: StringName
var wants_jump := false

var _bias := Vector4.ONE
var _feet: Footwork
var _attack_high := false
var _solo: SoloMovement
var _doubles: DoublesTactics
var _early := false
var _ready_time := 0.0
var _config: Config
var _rng := RandomNumberGenerator.new()
var _flight: Flight
var _forecast := Flight.State.new()
var _receiving := false
var _reaction := 0.0
var _replan := 0.0
var _offset := Vector2.ZERO
var _height := 0.0
var _goal := Vector2.ZERO
var _urgent := false
var _previous: StringName = &""


func _init(
	config: Config,
	seed_value: int,
	level: int = Difficulty.NORMAL,
	profile: int = Style.ALL_ROUNDER
) -> void:
	_config = config
	_flight = Flight.new(config)
	difficulty = clampi(level, Difficulty.EASY, Difficulty.HARD)
	style = clampi(profile, Style.ALL_ROUNDER, Style.COUNTERATTACKER)
	restart(seed_value)


func restart(seed_value: int) -> void:
	_rng.seed = seed_value
	if singles:
		singles.restart()
	reset_point()


func reset_point() -> void:
	recovery_target = Vector3.INF
	interception = Vector3.INF
	planned_shot = &""
	wants_jump = false
	if singles:
		singles.reset_point()
		_solo.reset()
	_receiving = false
	_goal = Vector2.ZERO
	_previous = &""
	direction = Vector2.ZERO
	sprint = false
	action = &""
	aim = 0.0
	wants_swing = false


func configure_singles(own: Footwork, opponent: Footwork) -> void:
	singles = Singles.new(
		_config, difficulty, own, opponent, PREFERENCES[style] * own.stats.bias, SHORT_SERVE[style]
	)
	_feet = own
	_solo = SoloMovement.new(_config, own, difficulty, BASE_DEPTH[style])


func configure_doubles(players: Array[Footwork], id: int) -> void:
	_feet = players[id]
	_bias = players[id].stats.bias
	_doubles = DoublesTactics.new(_config, players, id)


## Continue recovering toward the team's assigned position during the
## next reaction delay. Like observe(), this expects the far-side view.
func cover(goal: Vector3) -> void:
	_goal = Vector2(goal.x, goal.z)


func choose_serve(sign_x := 1.0, adjustment := 0.0) -> StringName:
	if singles:
		var serve := singles.serve(sign_x, _rng, adjustment)
		aim = singles.aim
		planned_shot = &"serve"
		return serve
	return Service.choose(
		_rng.randf(), _config.doubles_short_serve[difficulty], _config.flick_share.y, adjustment
	)


func observe(
	dt: float,
	receiving: bool,
	bird: Vector3,
	velocity: Vector3,
	own: Vector3,
	opponent: Vector3,
	incoming: StringName = &""
) -> void:
	wants_jump = false
	if singles:
		singles.observe(bird, velocity, receiving)
	var defending := _config.is_smash(incoming)
	var position := Vector2(own.x, own.z)
	if not receiving:
		_receiving = false
		wants_swing = false
		action = &""
		aim = 0.0
		if singles:
			recovery_target = _solo.recovery(bird, velocity, opponent, singles.anticipation)
			_goal = Vector2(recovery_target.x, recovery_target.z)
			interception = Vector3.INF
			planned_shot = _solo.feet.stroke
		else:
			_goal = Vector2(opponent.x * 0.18, -BASE_DEPTH[style])
		_steer(position, false)
		return

	if not _receiving:
		_receiving = true
		_reaction = _config.cpu_reaction[difficulty] * _rng.randf_range(0.9, 1.1)
		if defending:
			_reaction *= _config.cpu_smash_reaction_ratio[difficulty]
		_replan = 0.0
		# One consistent read error per shot, so repeated samples don't
		# average it away or send a player zigzagging.
		var radius := sqrt(_rng.randf()) * _config.cpu_read_error[difficulty]
		_offset = Vector2.from_angle(_rng.randf() * TAU) * radius
		_height = _config.max_contact - _rng.randf() * _config.cpu_read_error[difficulty]
		_early = _doubles != null and _rng.randf() < _config.doubles_awareness[difficulty]
		var chance := _config.cpu_jump_chance[difficulty] * float(JUMP_WEIGHT[style])
		if _feet.stroke in [&"jump_smash", &"smash", &"half_smash"]:
			chance *= 0.35
		_attack_high = _rng.randf() < chance
		if singles:
			_solo.reset()
			planned_shot = &""
		if _doubles:
			# A fast downward attack can beat even a well-positioned pair.
			# Track it while preparing the racket, without slowing the feet.
			var pace := smoothstep(25.0, _config.max_launch_speed * 0.7, velocity.length())
			var preparation := (
				_config.doubles_defense_time[difficulty] * _rng.randf_range(0.85, 1.15)
			)
			if defending:
				preparation *= _config.cpu_smash_preparation_ratio
			_ready_time = maxf(0, preparation - _reaction) * pace
		if _goal == Vector2.ZERO:
			_goal = position
	if _reaction > 0.0:
		_reaction -= dt
		_steer(position, false)
		return
	if action != &"":
		# One button press. Footwork.prepare owns the swing and lunge timers.
		# Preserve the decision until the turn changes, even on a miss.
		wants_swing = false
		_steer(position, false)
		return

	_replan -= dt
	if _replan <= 0.0:
		_plan(position, bird, velocity)
		_replan = _config.cpu_replan[difficulty]
	_steer(position, _urgent)
	if _feet.energy < _config.fatigue_threshold and bird.y > _height:
		sprint = false
	if _doubles and _ready_time > 0.0:
		_ready_time -= dt
		return
	wants_jump = (
		_attack_high
		and bird.y > _config.max_contact
		and -_goal.y > _config.net_play_depth
		and _feet.energy >= _config.jump_cost + _config.cpu_jump_reserve
	)
	_prepare_swing(position, bird, velocity, defending)


func _steer(position: Vector2, urgent: bool) -> void:
	var offset := _goal - position
	direction = (offset / 0.4).limit_length()
	sprint = urgent and offset.length() > 0.9


func _plan(position: Vector2, bird: Vector3, velocity: Vector3) -> void:
	# Forecast free flight from the latest observation. Aim for the first
	# comfortable descent or early doubles interception. Otherwise chase the closest miss.
	_forecast.reset(bird, velocity)
	var best_gap := INF
	var speed := _feet.run_speed
	var sprint_ratio := _feet.sprint_limit
	_goal = Vector2(bird.x, bird.z)
	_urgent = false
	for sample in 90:
		var point := _forecast.position
		if point.y < _config.min_contact and _forecast.velocity.y <= 0.0:
			break
		var playable := (
			_forecast.velocity.y <= 0.0
			or (_early and Coverage.early_window(point, _forecast.velocity, _config))
		)
		if point.z < 0.0 and point.y <= _height and playable:
			var target := Vector2(point.x, point.z)
			var travel := speed * maxf(0.0, sample * FORECAST_STEP - 0.06)
			var height := point.y - _config.hip_height
			var span := sqrt(maxf(0.0, _config.swing_span ** 2 - height * height))
			var distance := position.distance_to(target) - 0.55 * minf(_config.reach, span)
			var gap := distance - travel * sprint_ratio
			if gap < best_gap:
				best_gap = gap
				_goal = target
				_urgent = distance > travel
			if gap <= 0.0:
				break
		_flight.advance(_forecast, FORECAST_STEP)
	_goal += _offset
	var limit := _config.doubles_half_width if _doubles else _config.half_width
	_goal.x = clampf(_goal.x, -limit, limit)
	_goal.y = clampf(_goal.y, -_config.half_length, -_config.net_standoff)
	if singles:
		interception = Vector3(_goal.x, 0, _goal.y)


func _will_enter_reach(offset: Vector2, height: float, velocity: Vector3, defending: bool) -> bool:
	var remaining := (height - _config.min_contact) / maxf(-velocity.y, 0.1)
	var travel := Vector2(velocity.x, velocity.z) * minf(0.12, remaining * 0.6)
	if defending:
		# Closing depth alone cannot bring a wide smash within reach.
		var closest := Geometry2D.get_closest_point_to_segment(
			Vector2.ZERO, offset, offset + travel
		)
		return closest.length() <= _config.reach
	return -offset.normalized().dot(travel) > offset.length() - _config.reach


func _prepare_swing(position: Vector2, bird: Vector3, velocity: Vector3, defending: bool) -> void:
	var jump := _feet.jump_height
	if bird.z > -Movement.NET_GAP or bird.y < _config.min_contact or bird.y > _height + jump:
		return
	if (
		velocity.y > 0.0
		and (
			bird.y < _config.net_height
			or (_doubles and not (_early and Coverage.early_window(bird, velocity, _config)))
		)
	):
		return
	var offset := Vector2(bird.x, bird.z) - position
	var distance := offset.length()
	var dive := false
	var lunging := distance > _config.reach
	if lunging:
		var step := _config.lunge_distance
		if defending and absf(offset.x) >= absf(offset.y):
			step += _config.defense_lunge_distance
		dive = distance > _config.reach + step
		if (
			dive
			and (
				distance > _config.reach + step + _config.dive_distance
				or bird.y > _config.dive_height
				or offset.y < 0
				or _feet.energy < _config.dive_cost
			)
		):
			return
		if bird.y > _config.lunge_height or jump > 0 or velocity.y >= 0.0:
			return
		if _will_enter_reach(offset, bird.y, velocity, defending):
			return
		direction = offset.normalized()
		sprint = false
	elif not Movement.reachable(
		Vector3(position.x, 0.0, position.y), bird - Vector3.UP * jump, _config
	):
		return
	if dive or (defending and lunging):
		action = &"hit"
		planned_shot = &"block"
		var error := _config.cpu_aim_error[difficulty]
		aim = clampf(-position.x / _config.half_width + _rng.randf_range(-error, error), -1.0, 1.0)
	elif singles:
		action = singles.choose(bird, velocity, lunging, _rng)
		planned_shot = action
		aim = singles.aim
	else:
		if lunging:
			var touch := -bird.z < _config.net_play_depth and _doubles.opponents_deep()
			action = &"drop" if touch and bird.y > 0.85 else &"clear"
		else:
			action = (
				&"smash"
				if jump > _config.jump_height * 0.5
				else _doubles_shot(bird, velocity, distance / _config.reach)
			)
		var error := _config.cpu_aim_error[difficulty]
		var target := _doubles.placement(bird, action, _config.doubles_awareness[difficulty], _rng)
		aim = clampf(
			target * (0.75 if lunging else 1.0) + _rng.randf_range(-error, error), -1.0, 1.0
		)
		_previous = &"drop" if action == &"slice" else action
	wants_swing = true


func _doubles_shot(bird: Vector3, velocity: Vector3, stretch: float) -> StringName:
	var weights := _doubles.preferences(PREFERENCES[style] * _bias, bird, stretch)
	var front := -bird.z <= _config.net_play_depth
	if style == Style.COUNTERATTACKER and velocity.length() > 8.0:
		weights.w *= 2.0
	if bird.y < _config.attack_height(bird.z) + maxf(0.0, -bird.z - 3.0) * 0.12:
		weights.z = 0.0
	if bird.y < _config.drive_height:
		weights.w = 0.0

	if _previous in SHOTS:
		weights[SHOTS.find(_previous)] *= 0.35
	var roll := _rng.randf() * (weights.x + weights.y + weights.z + weights.w)
	for i in SHOTS.size():
		roll -= weights[i]
		if roll < 0.0:
			if (
				SHOTS[i] == &"drop"
				and style == Style.TECHNICIAN
				and not front
				and bird.y >= _config.slice_height
				and _rng.randf() < 0.4
			):
				return &"slice"
			return SHOTS[i]
	return &"clear"


func sync_state() -> Array:
	return [
		_rng.state,
		difficulty,
		style,
		direction,
		sprint,
		wants_swing,
		action,
		aim,
		planned_shot,
		wants_jump,
		_attack_high,
		_early,
		_ready_time,
		_receiving,
		_reaction,
		_replan,
		_offset,
		_height,
		_goal,
		_urgent,
		_previous
	]
