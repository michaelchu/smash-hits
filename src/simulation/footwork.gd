extends RefCounted

## One player's ground movement and stroke history. Both controllers feed
## directions into this model. Rendering only reads the committed state.
const Modifiers := preload("res://src/players/modifiers.gd")
const Config := preload("res://src/simulation/config.gd")
const TIME_EPSILON := 0.0000001

var stats: Modifiers
var endurance := 1.0
var exertion := 0.0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var stroke: StringName = &""
var stroke_age := INF
var contact := Vector3.ZERO
var lunge := Vector3.ZERO
var recovery := 0.0
var jump_height := 0.0
var energy := 1.0
var quality := 1.0
var backhand := false
var swing: StringName = &""
var swing_aim := 0.0
var swing_depth := 0.0
var charging := false
var charge_shot: StringName = &"hit"
var charge_time := 0.0
var charge_armed := false
var charge_ratio: float:
	get:
		return smoothstep(_config.charge_threshold, _config.charge_duration, charge_time)

var approach := Vector2.ZERO
var _swing_time := 0.0
var _tap_window := 0.0
var _air_time := 0.0
var _sprinting := false

var _config: Config
var _side: float
var _top_speed: float
var _end_position := Vector3.ZERO
var _end_velocity := Vector3.ZERO
var _interval := 0.0
var _lunge_time := 0.0
var _lunge_direction := Vector3.ZERO
var _recover_seconds := 0.0


func _init(config: Config, court_side: float, speed: float, modifiers: Modifiers = null) -> void:
	stats = modifiers if modifiers else Modifiers.new(config, 0)
	_config = stats.motion
	_side = court_side
	_top_speed = speed


func reset(at: Vector3) -> void:
	position = at
	velocity = Vector3.ZERO
	cancel_swing()
	swing_aim = 0.0
	swing_depth = 0.0
	approach = Vector2.ZERO
	stroke = &""
	stroke_age = INF
	contact = Vector3.ZERO
	lunge = Vector3.ZERO
	recovery = 0.0
	jump_height = 0.0
	_air_time = 0.0
	energy = endurance
	exertion = 0.0
	quality = 1.0
	backhand = false
	_lunge_time = 0.0
	_lunge_direction = Vector3.ZERO
	_recover_seconds = 0.0


## Copy only motion into an independent view-side forecast.
func copy_motion(other: RefCounted) -> void:
	stats = other.stats
	_config = stats.motion
	_top_speed = other._top_speed
	endurance = other.endurance
	position = other.position
	velocity = other.velocity
	jump_height = other.jump_height
	_air_time = other._air_time
	energy = other.energy
	recovery = other.recovery
	_recover_seconds = other._recover_seconds
	_lunge_direction = other._lunge_direction
	_lunge_time = other._lunge_time
	stroke_age = other.stroke_age


func airborne() -> bool:
	return _air_time > 0.0


func jump() -> bool:
	if airborne() or lunging() or recovery > 0.0 or energy < _config.jump_cost:
		return false
	_air_time = 2.0 * sqrt(2.0 * _config.jump_height / _config.gravity)
	exertion += _config.jump_cost
	energy = maxf(0.0, energy - _config.jump_cost)
	return true


func height_after(dt: float) -> float:
	var remaining := maxf(0.0, _air_time - dt)
	var launch := sqrt(2.0 * _config.gravity * _config.jump_height)
	return maxf(0.0, remaining * (launch - 0.5 * _config.gravity * remaining))


func _advance_jump(dt: float) -> void:
	if not airborne():
		return
	jump_height = height_after(dt)
	_air_time = maxf(0.0, _air_time - dt)
	if not airborne():
		_recover(_config.landing_recovery)


func lunging() -> bool:
	return _lunge_time > 0.0


func start_lunge(target: Vector3, input: Vector2) -> bool:
	if _top_speed <= 0 or lunging() or recovery > 0.0 or airborne() or energy < _config.lunge_cost:
		return false
	if target.z * _side <= 0.0 or target.y < _config.min_contact or target.y > _config.lunge_height:
		return false
	var offset := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var distance := offset.length()
	if distance <= _config.reach or distance > _config.reach + _config.lunge_distance:
		return false
	var direction := offset / distance
	if direction.dot(Vector3(input.x, 0, input.y)) < 0.5:
		return false
	if velocity.dot(direction) < -1.0:
		return false
	exertion += _config.lunge_cost
	energy -= _config.lunge_cost
	_lunge_direction = direction
	_lunge_time = _config.lunge_duration
	return true


func _recover(seconds: float) -> void:
	_recover_seconds = seconds
	recovery = 1.0 if seconds > 0 else 0.0


func hit_window(incoming: StringName, bird: Vector3) -> float:
	if incoming in [&"fast_drop", &"drop", &"net", &"slice"]:
		return _config.drop_window
	if bird.y - jump_height >= _config.smash_height:
		return _config.overhead_window
	return _config.hit_window


## Extend from the original press, even if the runner only enters lunge
## range several ticks later. The step itself keeps its normal duration.
func try_rescue(bird: Vector3, move: Vector2) -> void:
	if start_lunge(bird, move):
		_swing_time += maxf(0.0, _config.rescue_window - _tap_window)
		_tap_window = _config.rescue_window


func begin_charge(move: Vector2, shot: StringName) -> void:
	if lunging() or charging or swing != &"":
		return
	charging = true
	charge_shot = shot
	charge_time = 0.0
	approach = move


func release_charge(bird: Vector3, incoming: StringName) -> void:
	if not charging:
		return
	var shot := charge_shot
	var depth := swing_depth
	var duration := charge_time
	var planted := duration >= _config.charge_threshold
	cancel_swing()
	prepare(shot, swing_aim, bird, Vector2.ZERO if planted else approach, incoming)
	if planted and swing == shot:
		swing_depth = depth
		charge_armed = true
		charge_time = duration
		_swing_time = maxf(hit_window(incoming, bird), _config.charge_window)


func prepare(
	action: StringName, aim: float, bird: Vector3, move: Vector2, incoming: StringName = &""
) -> void:
	if stroke_age < _config.swing_cooldown or lunging():
		return
	if (
		action
		not in [
			&"attack_clear",
			&"fast_drop",
			&"half_smash",
			&"hit",
			&"clear",
			&"drop",
			&"smash",
			&"drive",
			&"slice"
		]
	):
		return
	cancel_swing()
	swing = action
	swing_aim = aim
	swing_depth = 0.0
	# Remember the approach for delayed rescues. Steering during the
	# swing can then change the target without redirecting the step.
	approach = move
	_tap_window = hit_window(incoming, bird) if action == &"hit" else _config.swing_window
	_swing_time = _tap_window
	if action == &"hit":
		try_rescue(bird, approach)
	elif action in [&"clear", &"drop"]:
		start_lunge(bird, move)


func cancel_swing() -> void:
	charging = false
	charge_shot = &"hit"
	charge_armed = false
	charge_time = 0.0
	swing = &""
	_swing_time = 0.0


## A lunge carries the pressed shot through its final instant. The window
## can close between two samples, before the end of the current preview.
func swing_active_at(seconds: float) -> bool:
	var remaining := _swing_time if swing == &"hit" else maxf(_swing_time, _lunge_time)
	return swing != &"" and seconds <= remaining + TIME_EPSILON


func strike(kind: StringName, point: Vector3) -> void:
	cancel_swing()
	contact = point
	stroke = kind
	stroke_age = 0.0
	if kind == &"serve":
		return
	var offset := Vector3(point.x - position.x, 0, point.z - position.z)
	if lunging():
		_lunge_time = 0.0
		lunge = _lunge_direction
		_recover(_config.lunge_recovery)
	else:
		var stretch := smoothstep(_config.reach * 0.55, _config.reach, offset.length())
		if point.y < _config.lunge_height:
			lunge = offset.normalized() * stretch
		_recover(lerpf(_config.stroke_recovery, _config.lunge_recovery, lunge.length()))


## Preview just the next bounded interval. A racket hit can split it partway.
func preview(input: Vector2, dt: float, sprint: bool = false) -> Vector3:
	_interval = dt
	var direction := Vector3(input.x, 0.0, input.y).limit_length()
	var speed := _top_speed
	_sprinting = sprint and not airborne() and not lunging() and not direction.is_zero_approx()
	if direction.z * _side > 0.0:
		speed *= lerpf(1.0, _config.backpedal_ratio, direction.z * _side)
	if _sprinting:
		speed *= lerpf(
			1.0, _config.sprint_ratio, smoothstep(0.0, _config.fatigue_threshold, energy)
		)
	var target := direction * speed * lerpf(1.0, _config.recovery_ratio, recovery)
	var braking := target.dot(velocity) < velocity.length_squared()
	var acceleration := _config.braking if braking else _config.acceleration
	if lunging():
		target = _lunge_direction * _config.lunge_speed
		acceleration = _config.lunge_acceleration
	# No steering in the air.
	_end_velocity = velocity if airborne() else velocity.move_toward(target, acceleration * dt)
	_end_position = position + 0.5 * (velocity + _end_velocity) * dt
	var limit := _config.doubles_half_width + _config.side_runoff
	var x := clampf(_end_position.x, -limit, limit)
	var depth := clampf(
		_end_position.z * _side, _config.net_standoff, _config.half_length + _config.back_runoff
	)
	if not is_equal_approx(x, _end_position.x):
		_end_velocity.x = 0.0
	if not is_equal_approx(depth, _end_position.z * _side):
		_end_velocity.z = 0.0
	_end_position = Vector3(x, 0, _side * depth)
	return _end_position


## Apply a court-bounded separation to this preview before sweeping the
## rackets. Return the distance actually available against a sideline.
func separate(normal: Vector3, distance: float) -> float:
	var before := _end_position
	var moved := before + normal * distance
	var limit := _config.doubles_half_width + _config.side_runoff
	var depth := clampf(
		moved.z * _side, _config.net_standoff, _config.half_length + _config.back_runoff
	)
	_end_position = Vector3(clampf(moved.x, -limit, limit), 0, _side * depth)
	if _end_velocity.dot(normal) < 0.0:
		_end_velocity = _end_velocity.slide(normal)
	return (_end_position - before).dot(normal)


func predicted() -> Vector3:
	return _end_position


func commit(fraction: float = 1.0, contacting := false) -> void:
	position = position.lerp(_end_position, fraction)
	velocity = velocity.lerp(_end_velocity, fraction)
	var dt := fraction * _interval
	stroke_age += dt
	if charging:
		charge_time = minf(_config.charge_duration, charge_time + dt)
	_swing_time = maxf(0.0, _swing_time - dt)
	_advance_jump(dt)
	if _sprinting:
		exertion += _config.sprint_drain * dt
		energy = maxf(0.0, energy - _config.sprint_drain * dt)
	elif not airborne() and not lunging():
		var rest := 1.0 - clampf(velocity.length() / maxf(0.1, _top_speed), 0.0, 1.0)
		energy = minf(endurance, energy + rest * dt * _config.idle_recharge)
	# For a confirmed contact, strike() consumes the shot and starts recovery
	# after shot resolution, including a hit exactly on the window boundary.
	if lunging() and not contacting:
		_lunge_time = maxf(0.0, _lunge_time - dt)
		var weight := 1.0 - _lunge_time / _config.lunge_duration
		lunge = _lunge_direction * smoothstep(0.0, 1.0, weight)
		if not lunging():
			_recover(_config.lunge_recovery)
	elif recovery > 0.0:
		var previous := recovery
		recovery = maxf(0.0, recovery - dt / _recover_seconds)
		lunge *= recovery / previous

	if (
		swing != &""
		and not contacting
		and _swing_time < TIME_EPSILON
		and (swing == &"hit" or not lunging())
	):
		cancel_swing()


func stop(dt: float) -> void:
	_advance_jump(dt)
	velocity = Vector3.ZERO
	stroke_age += dt
	_lunge_time = 0.0
	lunge = lunge.move_toward(Vector3.ZERO, 4.0 * dt)
	recovery = maxf(0.0, recovery - 4.0 * dt)
