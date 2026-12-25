extends RefCounted

## One far-side singles opponent. Only observed contacts and movement inform
## the next decision. The planner has no access to the human input stream.
const Service := preload("res://src/controllers/serve_tactics.gd")
const Config := preload("res://src/simulation/config.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Shots := preload("res://src/simulation/shots.gd")
const DEEP := [&"clear", &"attack_clear", &"lift"]
const SOFT := [&"drop", &"fast_drop", &"slice", &"net", &"block"]
const POWER := [&"smash", &"half_smash", &"jump_smash", &"kill"]
const OPTIONS := [
	&"clear", &"attack_clear", &"drop", &"fast_drop", &"slice", &"smash", &"half_smash", &"drive"
]

var aim := 0.0
var anticipation := 0.0
var state := "Neutral"
var intent := "Find space"
var tendency := "Observing"
var target := Vector3.INF

var _config: Config
var _own: Feet
var _other: Feet
var _weights: Vector4
var _short_rate: float
var _awareness: float
var _learning: float
var _variation: float
var _error: float
var _receiving := false
var _last: StringName = &""
var _weakness := Vector4.ZERO
var _straight := 0.0
var _lifts := 0.0
var _serve_bias := 0.0
var _short := false


func _init(
	config: Config,
	level: int,
	own: Feet,
	opponent: Feet,
	preferences := Vector4(3, 3, 3, 2),
	short_rate := 0.35
) -> void:
	_config = config
	_own = own
	_other = opponent
	_weights = preferences
	if level == 2 and opponent.stats.id:
		# Press weaker defense, avoid feeding a net specialist, and make
		# less durable players cover the length of the court.
		_weights.z *= opponent.stats.defense
		_weights.y *= opponent.stats.touch
		_weights.x /= opponent.stats.recovery
	_short_rate = short_rate
	_awareness = config.singles_awareness[level]
	_learning = config.singles_learning[level]
	_variation = config.singles_variation[level]
	_error = config.cpu_aim_error[level]
	restart()


func restart() -> void:
	_weakness = Vector4.ZERO
	_straight = 0.0
	_lifts = 0.0
	_serve_bias = 0.0
	tendency = "Observing" if _learning > 0 else "No history"
	reset_point()


func reset_point() -> void:
	_last = &""
	target = Vector3.INF
	aim = 0.0
	anticipation = 0.0
	_receiving = false
	state = "Neutral"
	intent = "Find space"


func serve(sign_x: float, rng: RandomNumberGenerator, adjustment := 0.0) -> StringName:
	var depth := _other.position.z - _config.start_depth
	var short_chance := clampf(
		_short_rate + depth * _awareness * 0.25 + _serve_bias * _learning, 0.08, 0.92
	)
	var choice := Service.choose(rng.randf(), short_chance, _config.flick_share.x, adjustment)
	_short = choice == &"short"
	var wide := rng.randf() < 0.25
	var placement := rng.randf_range(0.35, 0.82) * (1.0 if wide else -1.0)
	aim = placement * sign_x
	var limit := _config.aim_width if wide else 0.18
	var x := lerpf(_config.serve_x, limit, absf(placement))
	var path := _config.short_serve if _short else _config.serve
	if choice == &"flick":
		path = _config.flick_serve
	target = Vector3(x * sign_x, 0, path.x)
	state = "Serving"
	intent = "Guard the net" if _short else "Cover straight"
	_last = &"serve"
	return choice


func _corner(point: Vector3) -> int:
	return int(point.x > 0) + 2 * int(point.z > _config.half_length * 0.5)


## Decay old evidence. A single late shot should not dictate the next rally.
func _learn(velocity: Vector3, missed: bool) -> void:
	if _learning <= 0.0 or not target.is_finite():
		return
	var trouble := 1.0 if missed else clampf((0.88 - _other.quality) * 3, -0.2, 1.0)
	_weakness *= 0.94
	var corner := _corner(target)
	_weakness[corner] = clampf(_weakness[corner] + trouble * 0.35, 0.0, 1.0)
	if _last == &"serve":
		_serve_bias = clampf(_serve_bias * 0.9 + (0.12 if _short else -0.12) * trouble, -0.32, 0.32)
	if not missed:
		if _other.stroke in POWER and absf(_other.contact.x) > _config.service_stance:
			var same := absf(velocity.x) < absf(velocity.z) * 0.18
			_straight = lerpf(_straight, 1.0 if same else -1.0, 0.25)
		_lifts = lerpf(_lifts, 1.0 if _other.stroke in DEEP else 0.0, 0.18)
	var weak := _weakness.max_axis_index()
	if _weakness[weak] > 0.5:
		tendency = ["Short left", "Short right", "Deep left", "Deep right"][weak]
	elif _straight > 0.4:
		tendency = "Straight smash"
	elif _lifts > 0.48:
		tendency = "High replies"
	else:
		tendency = "Observing"


func finish_point(human_lost: bool) -> void:
	if human_lost and not _receiving:
		_learn(Vector3.ZERO, true)


func observe(bird: Vector3, velocity: Vector3, receiving: bool) -> void:
	if receiving and not _receiving:
		if _other.stroke != &"serve":
			_learn(velocity, false)
		state = "Receiving" if _other.stroke == &"serve" else "Neutral"
		if _other.stroke in POWER or _other.stroke == &"drive":
			state = "Defending"
		elif _other.stroke in DEEP:
			state = "Attacking"
		intent = "Read the serve" if state == "Receiving" else "Meet early"
		target = Vector3.INF
	_receiving = receiving
	if not receiving:
		anticipation = _learning * _straight * clampf(_other.position.x / _config.aim_width, -1, 1)
		if _own.recovery > 0.6 and _last in DEEP:
			state = "Recovering"
		elif _last in DEEP and state == "Recovering":
			state = "Defending"
	elif bird.z < 0.0 and bird.y < _config.lift_height and velocity.y < 0:
		state = "Defending"


func _legal(action: StringName, bird: Vector3, lunging: bool) -> bool:
	var high := bird.y - _own.jump_height
	if high < Shots.minimum(action, _config, bird.z):
		return false
	if lunging:
		return (
			action == &"clear"
			or (
				action == &"drop"
				and _other.position.z > _config.start_depth
				and bird.y > _config.hip_height
			)
		)
	if action in POWER:
		var room := action == &"smash" or -bird.z > _config.net_play_depth
		return room and bird.y >= _config.attack_height(bird.z) + maxf(0.0, -bird.z - 3.0) * 0.12
	if action in [&"attack_clear", &"fast_drop", &"slice"]:
		return -bird.z > _config.net_play_depth
	if action == &"drive":
		return bird.y >= _config.lift_height
	return true


func _preference(action: StringName, bird: Vector3, velocity: Vector3, pressure: float) -> float:
	var short_ball := -bird.z <= _config.net_play_depth
	var deep := _other.position.z > _config.start_depth
	var close := _other.position.z < _config.short_service
	var serve := _other.stroke == &"serve"
	if action in DEEP:
		var weight := _weights.x * (1.0 + pressure * 2.0)
		if action == &"attack_clear":
			weight *= (1.1 if close or _other.velocity.z < -1 else 0.35) * (1.0 - pressure)
		if serve and not short_ball:
			weight *= 1.4
		return weight * (2.0 if close else (0.45 if deep else 1.0))
	if action in SOFT:
		var weight := _weights.y * (2.5 if deep else (0.25 if close else 1.0))
		if action != &"drop":
			var deceptive := action == &"slice" and _weights.y > _weights.x
			weight *= (0.75 if deceptive else 0.35) * (1.0 - pressure)
		if _last in POWER or _last in DEEP or (serve and short_ball):
			weight *= 1.5
		return weight
	if action in POWER:
		var weight := _weights.z * (0.1 if pressure > 0.8 else 1.0 - pressure)
		if action == &"half_smash":
			weight *= 0.4 + pressure
		if _other.stroke in DEEP and (_last in SOFT or _last in POWER):
			weight *= 2.0
		if short_ball:
			weight *= 4.0
		if serve and -bird.z > _config.start_depth:
			weight *= 0.55
		return weight
	var reply := 3.0 if _weights.w > _weights.z else 1.5
	var counter := _weights.w > _weights.x and _weights.w > _weights.y
	return (
		_weights.w
		* (reply if velocity.length() > 8.0 or (serve and short_ball) or counter else 1.0)
	)


## Score both wings using the expected time to contact and current momentum.
## A long diagonal costs recovery time if we are still outside our base.
func _score(
	action: StringName, bird: Vector3, point: Vector3, seconds: float, pressure: float
) -> float:
	var lead := minf(seconds * 0.5, 0.32)
	var expected := _other.position + _other.velocity * lead * _awareness
	var distance := point.distance_to(expected)
	var cross := absf(point.x - bird.x) / _config.half_width
	var risk := cross * (pressure + 0.12 * absf(bird.x) / _config.aim_width)
	var travel := distance / maxf(0.6, seconds)
	var score := 0.24 * distance + 0.14 * travel - risk
	if action in SOFT:
		score += _learning * _lifts * 0.65
	if action in POWER or action == &"drive":
		# A recovering opponent has less room to swing at a body shot.
		var at_body := 1.0 - smoothstep(0.0, _config.reach, absf(point.x - _other.position.x))
		score += _other.recovery * (0.4 + 1.35 * at_body)
	return score * _awareness + _learning * _weakness[_corner(point)]


func choose(
	bird: Vector3, velocity: Vector3, lunging: bool, rng: RandomNumberGenerator
) -> StringName:
	var stretch := bird.slide(Vector3.UP).distance_to(_own.position) / _config.reach
	var fatigue := 1.0 - smoothstep(0.0, _config.fatigue_threshold, _own.energy)
	var pressure := maxf(smoothstep(0.66, 1.15, stretch), maxf(fatigue, _own.recovery))
	var jump := _own.jump_height > _config.jump_height * 0.5 and fatigue < 0.5
	var candidates: Array[StringName] = []
	var targets: Array[Vector3] = []
	var weights := PackedFloat64Array()
	var total := 0.0
	var width := _config.aim_width * (0.64 if lunging else 0.48 + _awareness * 0.44)
	var roll := rng.randf()
	var error := rng.randf_range(-_error, _error)
	var lanes := [-width, width] if error < 0 else [width, -width]
	if _other.recovery > 0 and absf(_other.position.x) < width:
		lanes.append(_other.position.x)
	for action: StringName in OPTIONS:
		if not _legal(action, bird, lunging):
			continue
		if jump and action != &"smash" and _legal(&"smash", bird, lunging):
			continue
		var weight := _preference(action, bird, velocity, pressure)
		if action == _last:
			weight *= 0.48
		var best := -INF
		var choice := Vector3.ZERO
		var kind := Shots.classify(action, bird, _own.jump_height, _config)
		for x: float in lanes:
			var profile := Shots.profile(kind, x, bird, _config)
			var point := Vector3(x, 0, profile.x)
			var score := _score(action, bird, point, profile.y, pressure)
			if score > best:
				best = score
				choice = point
		total += weight * exp(best * (1.0 - _variation))
		candidates.append(action)
		targets.append(choice)
		weights.append(total)
	roll *= total
	for index in candidates.size():
		if roll < weights[index]:
			var action := candidates[index]
			target = targets[index]
			_commit(action, bird, pressure)
			aim = clampf(target.x / _config.aim_width + error, -1.0, 1.0)
			target.x = aim * _config.aim_width
			return action
	return &"clear"


func _commit(action: StringName, bird: Vector3, pressure: float) -> void:
	_last = action
	if action in POWER:
		state = "Finishing" if -bird.z <= _config.start_depth else "Attacking"
		intent = "Follow the block"
	elif action in SOFT:
		state = "Building pressure"
		intent = "Force a lift"
	elif action == &"drive":
		state = "Attacking"
		intent = "Rush the reply"
	else:
		state = "Recovering" if pressure > 0.6 else "Building pressure"
		intent = "Buy time" if pressure > 0.6 else "Push deep"
	if (target.x - _other.position.x) * _other.velocity.x < -1.0:
		intent = "Reverse direction"
	elif is_equal_approx(target.x, _other.position.x) and (action in POWER or action == &"drive"):
		intent = "Jam the body"
