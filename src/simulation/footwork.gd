extends RefCounted

## One player's ground movement and stroke history. Both controllers feed
## directions into this model. Rendering only reads the committed state.
enum Intent { ANY, PLACE, SMASH, CLEAR, DROP, DRIVE }

const Modifiers := preload("res://src/players/modifiers.gd")
const Config := preload("res://src/simulation/config.gd")
const SPRINT_START := 0.9
const TIME_EPSILON := 0.0000001

var top_speed: float
var human_controlled := true
var run_speed: float:
	get:
		var reserve := smoothstep(0.0, _config.pace_fade_start, energy)
		return top_speed * lerpf(_config.exhausted_pace, 1.0, reserve)
var sprint_limit: float:
	get:
		var ratio := _config.sprint_ratio if human_controlled else _config.cpu_sprint_ratio
		return lerpf(1.0, ratio, smoothstep(0.0, _config.fatigue_threshold, energy))
var sprint_acceleration: float:
	get:
		if not human_controlled:
			return _config.acceleration
		var reserve := smoothstep(0.0, _config.fatigue_threshold, energy)
		return _config.acceleration * lerpf(1.0, _config.sprint_acceleration_ratio, reserve)
var stats: Modifiers
var endurance := 1.0
var exertion := 0.0
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var stroke: StringName = &""
var stroke_age := INF
# Aiming direction to ignore as movement briefly after contact.
var aim_direction := Vector2.ZERO
var contact := Vector3.ZERO
var predicted: Vector3:
	get:
		return _end_position
var diving := false
var lunge := Vector3.ZERO
var recovery := 0.0
var jump_height := 0.0
var jump_progress: float:
	get:
		if not airborne():
			return 0.0
		return 1.0 - _air_time / (2.0 * sqrt(2.0 * _config.jump_height / _config.gravity))
var energy := 1.0
var quality := 1.0
var backhand := false
var swing: StringName = &""
# Touch narrows what Hit may choose at contact. The swing itself stays Hit, so
# every gesture keeps the same lunges and timing windows.
var intent := Intent.ANY
# Touch steers with the movement stick. A direction already held on press is
# carried, so it keeps meaning movement until the stick clearly changes.
var carried := Vector2.ZERO
# Where the stick points while it aims from a planted stance.
var held_aim := Vector2.ZERO
# A swipe released before it became a charge still commits its aim and stance.
var flicked := false
# Age of a Hit held since before the opponent struck, or infinity.
var early_press := INF
# Velocity of an incoming smash. Zero leaves the lunge untimed.
var threat := Vector3.ZERO
# A defender still running to a smash that a lunge cannot meet yet.
var chasing := false
# Whether the touch stick aims this sample. Only the page label reads it.
var steering := false
var swing_aim := 0.0
var swing_depth := 0.0
var charging := false
var charge_shot: StringName = &"hit"
var charge_time := 0.0
var charge_armed := false
var charge_threshold: float:
	get:
		return _config.pickup_tap if _pickup_press else _config.charge_threshold
var charge_ratio: float:
	get:
		return smoothstep(charge_threshold, _config.charge_duration, charge_time)

var approach := Vector2.ZERO
var pickup := false
var low_forecourt := false
var return_center := Vector3.INF
var in_circle: bool:
	get:
		return (
			human_controlled
			and position.distance_squared_to(return_center) <= _config.return_radius ** 2
		)
# Negative outside a queued return. Count from the tap or charged release.
var queue_age := -1.0
var jump_pending := false
var jump_error := 0.0
var plant_speed := 0.0
var tap_window := 0.0
var _swing_time := 0.0
var _pickup_press := false
var _air_time := 0.0
var _sprinting := false

var _config: Config
var _side: float
var _end_position := Vector3.ZERO
var _end_velocity := Vector3.ZERO
var _interval := 0.0
var _lunge_time := 0.0
var _lunge_duration := 0.0
var _lunge_direction := Vector3.ZERO
var _recover_seconds := 0.0


func _init(config: Config, court_side: float, speed: float, modifiers: Modifiers = null) -> void:
	stats = modifiers if modifiers else Modifiers.new(config, 0)
	_config = stats.motion
	_side = court_side
	top_speed = speed


func reset(at: Vector3) -> void:
	position = at
	diving = false
	low_forecourt = false
	return_center = Vector3.INF
	velocity = Vector3.ZERO
	cancel_swing()
	swing_aim = 0.0
	swing_depth = 0.0
	approach = Vector2.ZERO
	stroke = &""
	stroke_age = INF
	aim_direction = Vector2.ZERO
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
	_lunge_duration = 0.0
	_lunge_direction = Vector3.ZERO
	_recover_seconds = 0.0


## Copy only motion into an independent view-side forecast.
func copy_motion(other: RefCounted) -> void:
	cancel_swing()
	diving = other.diving
	stats = other.stats
	_config = stats.motion
	top_speed = other.top_speed
	human_controlled = other.human_controlled
	low_forecourt = other.low_forecourt
	return_center = other.return_center
	endurance = other.endurance
	position = other.position
	velocity = other.velocity
	plant_speed = other.plant_speed
	jump_height = other.jump_height
	_air_time = other._air_time
	energy = other.energy
	recovery = other.recovery
	_recover_seconds = other._recover_seconds
	_lunge_direction = other._lunge_direction
	_lunge_time = other._lunge_time
	_lunge_duration = other._lunge_duration
	stroke_age = other.stroke_age


func airborne() -> bool:
	return _air_time > 0.0


func jump() -> bool:
	if airborne() or lunging() or recovery > 0.0 or energy < _config.jump_cost:
		return false
	_air_time = 2.0 * sqrt(2.0 * _config.jump_height / _config.gravity)
	_spend(_config.jump_cost)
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


func start_lunge(target: Vector3, input: Vector2, defending := false) -> bool:
	if top_speed <= 0 or lunging() or recovery > 0.0 or airborne() or energy < _config.lunge_cost:
		return false
	var minimum := _config.pickup_min_height if pickup else _config.min_contact
	if target.z * _side <= 0.0 or target.y < minimum or target.y > _config.lunge_height:
		return false
	var offset := Vector3(target.x - position.x, 0.0, target.z - position.z)
	var distance := offset.length()
	# A committed sideline step carries the body farther. The racket still
	# has to meet the shuttle within the ordinary swept reach.
	# A smash still in front may pass wide, so judge it by where it crosses.
	var lateral := (
		defending
		and input.x * offset.x > 0.0
		and (absf(offset.x) >= absf(offset.z) or _passes_wide(target, input))
	)
	var extension := _config.defense_lunge_distance if lateral else 0.0
	var step := _config.pickup_lunge_distance if pickup else _config.lunge_distance + extension
	if distance <= _config.reach or distance > _config.reach + step:
		return false
	var direction := offset / distance
	if direction.dot(Vector3(input.x, 0, input.y)) < 0.5 or velocity.dot(direction) < -1.0:
		return false
	# A step taken too soon ends before the shuttle arrives.
	var duration := _config.lunge_duration + (_config.defense_lunge_time if lateral else 0.0)
	if lateral and _crossing(target) > duration:
		return false
	_spend(_config.lunge_cost)
	# On a fast sideline return the shuttle travels toward us during the
	# step. Follow the lane instead of chasing its earlier depth.
	_lunge_direction = Vector3(signf(offset.x), 0, 0) if lateral else direction
	_lunge_duration = duration
	if pickup:
		_lunge_duration = _config.pickup_lunge_time
	_lunge_time = _lunge_duration
	return true


## Seconds until a smash passes level with the player, ignoring its drag.
func _crossing(bird: Vector3) -> float:
	# A CPU can inherit this seat, along with the last smash its human faced.
	var closing := threat.z * _side if human_controlled else 0.0
	return maxf(0.0, (position.z - bird.z) * _side / closing) if closing > 0.0 else 0.0


## Whether a smash will pass beyond the racket on the side being pushed.
func _passes_wide(bird: Vector3, move: Vector2) -> bool:
	if threat == Vector3.ZERO or not human_controlled:
		return false
	var gap := bird.x + threat.x * _crossing(bird) - position.x
	return gap * move.x > 0.0 and absf(gap) > _config.reach


func try_dive(bird: Vector3, flight: Vector3, defending: bool) -> void:
	if (
		diving
		or lunging()
		or airborne()
		or recovery > 0
		or energy < _config.dive_cost
		or top_speed <= 0
	):
		return
	if swing != &"hit" or charge_armed or queue_age >= 0 or flight.y >= 0:
		return
	if bird.z * _side <= 0 or bird.y > _config.dive_height or bird.y < _config.pickup_min_height:
		return
	var offset := (bird - position).slide(Vector3.UP)
	var direction := offset.normalized()
	var lateral := defending and absf(offset.x) >= absf(offset.z)
	var step := _config.pickup_lunge_distance if pickup else _config.lunge_distance
	if lateral:
		step += _config.defense_lunge_distance
	var gap := offset.length() - _config.reach - step
	if gap <= 0 or gap > _config.dive_distance or direction.z * _side > 0.0:
		return
	if direction.dot(Vector3(approach.x, 0, approach.y)) < 0.5 or velocity.dot(direction) < -1:
		return
	# Let a shuttle already closing the gap come into ordinary lunge range.
	var drift := flight.slide(Vector3.UP)
	var closest := clampf(
		-offset.dot(drift) / maxf(0.001, drift.length_squared()),
		0.0,
		minf(_config.dive_duration, bird.y / -flight.y)
	)
	if (offset + drift * closest).length() <= _config.reach + step:
		return
	diving = true
	_spend(_config.dive_cost)
	_lunge_direction = Vector3(signf(offset.x), 0, 0) if lateral else direction
	_lunge_duration = _config.dive_duration
	_lunge_time = _lunge_duration
	_swing_time = _lunge_time
	velocity = _lunge_direction * _config.dive_speed


func _recover(seconds: float) -> void:
	var fatigue := 1.0 - smoothstep(0.0, _config.fatigue_threshold, energy)
	_recover_seconds = seconds * (1.0 + fatigue * _config.fatigue_recovery)
	recovery = 1.0 if seconds > 0 else 0.0


func hit_window(incoming: StringName, bird: Vector3, planted := false) -> float:
	var window := _base_window(incoming, bird, planted)
	return maxf(window, _config.charge_window) if planted else window


func _base_window(incoming: StringName, bird: Vector3, planted: bool) -> float:
	if not planted and human_controlled and _config.is_smash(incoming):
		# Count the full defensive window from key-down, including any lunge.
		return _config.defense_rescue_window
	if not planted and _config.is_attack(incoming):
		return _config.defense_window
	if _config.is_soft(incoming, low_forecourt):
		return _config.drop_window
	if bird.y - jump_height >= _config.smash_height:
		return _config.overhead_window
	return _config.hit_window


## Extend from the original press, even if the runner only enters lunge
## range several ticks later, without restarting the swing clock.
## A push toward a smash passing wide picks the side to defend, even when the
## press came early or while running the other way. Other directions only aim.
func try_rescue(
	bird: Vector3, move: Vector2, incoming: StringName = &"", push := Vector2.ZERO
) -> void:
	if queue_age >= 0.0:
		return
	if _passes_wide(bird, push):
		approach = push
		move = push
	# A stopped receiver can still take one step toward a short return.
	# This never drives a run or reaches across the net.
	if pickup and move.is_zero_approx() and (bird.z - position.z) * _side < 0.0:
		move = Vector2(bird.x - position.x, bird.z - position.z).normalized()
	var defending := _config.is_attack(incoming)
	# Keep running toward a wide smash until a lunge can meet it. Keys pointing
	# elsewhere aim the reply instead.
	chasing = not lunging() and recovery <= 0.0 and _passes_wide(bird, push)
	if start_lunge(bird, move, defending) and not pickup:
		chasing = false
		var window := _config.defense_rescue_window if defending else _config.rescue_window
		_swing_time += maxf(0.0, window - tap_window)
		tap_window = window


func _can_pickup(move: Vector2, action: StringName, bird: Vector3, incoming: StringName) -> bool:
	var offset := Vector2(bird.x - position.x, bird.z - position.z)
	return (
		human_controlled
		and action in [&"hit", &"clear", &"drop"]
		and _config.is_soft(incoming, low_forecourt)
		and move.y * _side < 0.0
		and offset.y * _side < 0.0
		and offset.length() > _config.reach
		and move.dot(offset.normalized()) >= 0.5
		and not airborne()
		and recovery <= 0.0
		and energy >= _config.lunge_cost
	)


func _quick_net(shot: StringName, bird: Vector3, incoming: StringName) -> bool:
	return (
		human_controlled
		and shot in [&"hit", &"clear"]
		and _config.is_soft(incoming, low_forecourt)
		and bird.z * _side > 0.0
		and (low_forecourt or absf(bird.z) <= _config.net_play_depth)
		and bird.y <= _config.lunge_height
		and absf(position.z) <= _config.pickup_zone
		and not airborne()
	)


# Manual Smash commits the current spot, even during a sprint.
# Preserve approach speed for contact quality without drifting out of reach.
func _plant_smash(action: StringName) -> void:
	if action == &"smash" and in_circle and not airborne() and not lunging():
		plant_speed = velocity.length()
		velocity = Vector3.ZERO


func begin_charge(
	move: Vector2,
	shot: StringName,
	bird := Vector3.ZERO,
	incoming: StringName = &"",
	wait_for_release := false
) -> void:
	if diving or lunging() or charging:
		return
	# A low shuttle can fall during a normal key press. Commit now
	# so holding or releasing the key cannot swing twice.
	var forward_hit := (
		shot == &"hit"
		and bird.z * _side > 0.0
		and not in_circle
		and _can_pickup(move, shot, bird, incoming)
	)
	if not wait_for_release and (forward_hit or _quick_net(shot, bird, incoming)):
		prepare(shot, 0.0, bird, move, incoming)
		return
	if swing != &"":
		return
	# A smash can cross the entire racket during a normal press.
	if human_controlled and shot == &"hit" and _config.is_smash(incoming):
		prepare(shot, 0.0, bird, move, incoming)
		return
	_pickup_press = _can_pickup(move, shot, bird, incoming)
	_plant_smash(shot)
	charging = true
	charge_shot = shot
	charge_time = 0.0
	approach = move


func release_charge(bird: Vector3, incoming: StringName) -> void:
	if not charging:
		return
	var shot := charge_shot
	var depth := swing_depth
	var gesture := intent
	var direction := carried
	var duration := charge_time
	var planted := duration >= charge_threshold
	var forward_press := _pickup_press
	var speed := plant_speed
	cancel_swing()
	prepare(shot, swing_aim, bird, Vector2.ZERO if planted else approach, incoming, planted)
	if swing != shot:
		return
	plant_speed = maxf(speed, plant_speed)
	swing_depth = depth
	intent = gesture
	carried = direction
	if planted:
		_pickup_press = forward_press
		charge_armed = true
		charge_time = duration
		_swing_time = hit_window(incoming, bird, true)


func prepare(
	action: StringName,
	aim: float,
	bird: Vector3,
	move: Vector2,
	incoming: StringName = &"",
	planted := false
) -> void:
	if diving or stroke_age < _config.swing_cooldown or lunging():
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
	_plant_smash(action)
	swing = action
	swing_aim = aim
	swing_depth = 0.0
	# Remember the approach for delayed rescues. Steering during the
	# swing can then change the target without redirecting the step.
	approach = move
	tap_window = hit_window(incoming, bird) if action == &"hit" else _config.swing_window
	# The circle already identifies an interception. Stay planted instead
	# of chasing a shuttle that is still travelling toward the receiver.
	if in_circle:
		pickup = not planted and _quick_net(action, bird, incoming)
		# Honor a forward Hit when the shuttle is already one step away.
		if (
			pickup
			and action == &"hit"
			and _can_pickup(move, action, bird, incoming)
			and start_lunge(bird, move)
		):
			tap_window = _config.forward_pickup_window
		else:
			queue_age = 0.0
		approach = Vector2.ZERO
		_swing_time = tap_window
		return
	# A forward tap commits the original approach. Holding a shot to
	# charge passes zero movement and always keeps the planted stance.
	pickup = _can_pickup(move, action, bird, incoming)
	if pickup:
		tap_window = _config.forward_pickup_window
	elif not planted and _quick_net(action, bird, incoming):
		# Without a forward approach only a stationary step is assisted.
		pickup = (
			move.is_zero_approx() or (bird - position).slide(Vector3.UP).length() <= _config.reach
		)
		if pickup:
			approach = Vector2.ZERO
			tap_window = _config.pickup_window
	_swing_time = tap_window
	if action == &"hit" or pickup:
		try_rescue(bird, approach, incoming, approach)
	elif action in [&"clear", &"drop"]:
		start_lunge(bird, move)


func cancel_swing() -> void:
	jump_pending = false
	jump_error = 0.0
	plant_speed = 0.0
	queue_age = -1.0
	_pickup_press = false
	pickup = false
	charging = false
	charge_shot = &"hit"
	charge_armed = false
	charge_time = 0.0
	swing = &""
	intent = Intent.ANY
	carried = Vector2.ZERO
	held_aim = Vector2.ZERO
	flicked = false
	steering = false
	chasing = false
	_swing_time = 0.0


## A lunge carries the pressed shot through its final instant. The window
## can close between two samples, before the end of the current preview.
func swing_active_at(seconds: float) -> bool:
	if queue_age >= 0.0:
		return true
	var remaining := _swing_time if swing == &"hit" or pickup else maxf(_swing_time, _lunge_time)
	return swing != &"" and seconds <= remaining + TIME_EPSILON


func _spend(cost: float) -> void:
	exertion += cost
	energy = maxf(0.0, energy - cost)


func strike(kind: StringName, point: Vector3) -> void:
	if kind != &"serve":
		aim_direction = held_aim
	cancel_swing()
	contact = point
	stroke = kind
	stroke_age = 0.0
	if _config.is_smash(kind):
		_spend(_config.smash_cost)
	elif kind in [&"drive", &"attack_clear"]:
		_spend(_config.drive_cost)
	if kind == &"serve":
		return
	var offset := Vector3(point.x - position.x, 0, point.z - position.z)
	if lunging():
		_lunge_time = 0.0
		lunge = _lunge_direction
		_recover(_config.dive_recovery if diving else _config.lunge_recovery)
	else:
		var stretch := smoothstep(_config.reach * 0.55, _config.reach, offset.length())
		if point.y < _config.lunge_height:
			lunge = offset.normalized() * stretch
		_recover(lerpf(_config.stroke_recovery, _config.lunge_recovery, lunge.length()))


## Preview just the next bounded interval. A racket hit can split it partway.
func preview(input: Vector2, dt: float, sprint: bool = false, fine := false) -> Vector3:
	_interval = dt
	# A short chase keeps its initial direction while WASD aims.
	if pickup and not lunging() and recovery <= 0.0:
		input = approach
		sprint = true
		fine = false
	var direction := Vector3(input.x, 0.0, input.y).limit_length()
	# Scale the first step as well as the steady pace. Keep full braking,
	# aim, committed lunges and airborne momentum.
	var pace := _config.fine_speed_ratio if fine else 1.0
	var speed := run_speed * pace
	_sprinting = (
		sprint and not fine and not airborne() and not lunging() and not direction.is_zero_approx()
	)
	# Partial human input scales the first step as well as target velocity.
	# AI steering also uses short vectors to settle on a target.
	var strength := direction.length() if human_controlled else 1.0
	var boost := smoothstep(SPRINT_START, 1.0, strength) if _sprinting else 0.0
	if direction.z * _side > 0.0:
		# A side-on shuffle retains more speed than moving directly backward.
		var rearward := (
			direction.normalized().z * _side if human_controlled else direction.z * _side
		)
		var straight := smoothstep(sqrt(0.5), 1.0, rearward)
		var ratio := lerpf(_config.backpedal_ratio, _config.straight_retreat_ratio, straight)
		speed *= lerpf(1.0, ratio, rearward)
	if _sprinting:
		speed *= lerpf(1.0, sprint_limit, boost)
	var target := direction * speed * lerpf(1.0, _config.recovery_ratio, recovery)
	var braking := target.dot(velocity) < velocity.length_squared()
	var acceleration := lerpf(_config.acceleration * pace, sprint_acceleration, boost) * strength
	if braking:
		acceleration = _config.braking
	if lunging():
		target = _lunge_direction * (_config.pickup_speed if pickup else _config.lunge_speed)
		acceleration = _config.lunge_acceleration
	# Recover from braking during the tap with a quick first step.
	if pickup and (lunging() or (_sprinting and not braking)):
		acceleration = _config.pickup_acceleration
	if diving:
		_sprinting = false
		target = _lunge_direction * _config.dive_speed if lunging() else Vector3.ZERO
		acceleration = _config.braking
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


func commit(fraction: float = 1.0, contacting := false) -> void:
	position = position.lerp(_end_position, fraction)
	velocity = velocity.lerp(_end_velocity, fraction)
	var dt := fraction * _interval
	stroke_age += dt
	if queue_age >= 0.0:
		queue_age = queue_age + dt if in_circle or contacting else -1.0
		if queue_age < 0.0:
			jump_pending = false
	if charging:
		charge_time = minf(_config.charge_duration, charge_time + dt)
	_swing_time = maxf(0.0, _swing_time - dt)
	_advance_jump(dt)
	if _sprinting:
		_spend(_config.sprint_drain * dt)
	elif not airborne() and not lunging():
		var pace := clampf(velocity.length() / maxf(0.1, run_speed), 0.0, 1.0)
		_spend(_config.run_drain * pace * dt)
		energy = minf(endurance, energy + (1.0 - pace) * dt * _config.idle_recharge)
	# For a confirmed contact, strike() consumes the shot and starts recovery
	# after shot resolution, including a hit exactly on the window boundary.
	if lunging() and not contacting:
		_lunge_time = maxf(0.0, _lunge_time - dt)
		var weight := 1.0 - _lunge_time / _lunge_duration
		lunge = _lunge_direction * smoothstep(0.0, 1.0, weight)
		if not lunging():
			_recover(_config.dive_recovery if diving else _config.lunge_recovery)
	elif recovery > 0.0:
		var previous := recovery
		recovery = maxf(0.0, recovery - dt / _recover_seconds)
		lunge *= recovery / previous
		if recovery <= 0:
			diving = false

	if (
		swing != &""
		and not contacting
		and queue_age < 0.0
		and _swing_time < TIME_EPSILON
		and (swing == &"hit" or pickup or not lunging())
	):
		cancel_swing()


func stop(dt: float) -> void:
	_advance_jump(dt)
	velocity = Vector3.ZERO
	stroke_age += dt
	_lunge_time = 0.0
	lunge = lunge.move_toward(Vector3.ZERO, 4.0 * dt)
	recovery = maxf(0.0, recovery - 4.0 * dt)
	if recovery <= 0:
		diving = false


func _sync_state() -> Array:
	return [
		position,
		velocity,
		energy,
		stats.choice,
		endurance,
		exertion,
		jump_height,
		recovery,
		stroke,
		stroke_age,
		aim_direction,
		early_press,
		threat,
		chasing,
		swing,
		swing_aim,
		swing_depth,
		intent,
		carried,
		held_aim,
		flicked,
		charging,
		charge_shot,
		charge_time,
		charge_threshold,
		charge_armed,
		approach,
		pickup,
		queue_age,
		jump_pending,
		jump_error,
		plant_speed,
		return_center,
		low_forecourt,
		lunge,
		diving,
		human_controlled,
		top_speed,
		quality,
		backhand,
		tap_window,
		_swing_time,
		_pickup_press,
		_air_time,
		_sprinting,
		_lunge_time,
		_lunge_duration,
		_lunge_direction,
		_recover_seconds
	]
