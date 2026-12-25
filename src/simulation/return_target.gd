extends RefCounted

## One flight forecast shared by the receiver and the return guide.
const Feet := preload("res://src/simulation/footwork.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Config := preload("res://src/simulation/config.gd")
const STEP := 1.0 / 60.0

var center := Vector3.INF
var low_forecourt := false
var landing := Vector3.ZERO
var opens := INF
var _hitter: Feet
var _overheads := PackedVector3Array()
var _peak := 0.0
var _first_high := 0.0
var _config: Config
var _contacts: Contacts


func _init(config: Config) -> void:
	_config = config
	_contacts = Contacts.new(Flight.new(config))


func plan(bird: Vector3, velocity: Vector3, feet: Vector3, hitter: Feet) -> void:
	_hitter = hitter
	var age := hitter.stroke_age
	_overheads.clear()
	_peak = age
	center = Vector3.INF
	opens = INF
	landing = Vector3.ZERO
	var side := signf(feet.z)
	var path := PackedVector3Array()
	var first := 0.0
	var best := INF
	var overhead := lerpf(_config.smash_height, _config.max_contact, 0.5)
	var high := false
	for index in ceili(Flight.MAX_SHOT_SECONDS / STEP):
		if not _contacts.forecast(bird, velocity, STEP):
			if _contacts.surface == Contacts.Surface.FLOOR:
				landing = _contacts.end.position
			break
		bird = _contacts.end.position
		velocity = _contacts.end.velocity
		if velocity.y > 0.0:
			_peak = age + (index + 1) * STEP
		if bird.z * side < Movement.NET_GAP or bird.y < _config.min_contact:
			continue
		if path.is_empty():
			first = age + (index + 1) * STEP
		path.append(bird)
		if bird.y >= _config.smash_height:
			high = true
		if velocity.y <= 0.0 and bird.y > _config.max_contact:
			if _overheads.is_empty():
				_first_high = age + (index + 1) * STEP
			_overheads.append(bird)
		if velocity.y > 0.0 or bird.y > _config.max_contact:
			continue
		# Get under a high clear. For a fast, flat return favour a nearby
		# waist-high interception over a long run toward the baseline.
		var depth := absf(bird.z)
		var cost := absf(bird.y - overhead)
		if not high:
			var horizontal := bird.slide(Vector3.UP).distance_to(feet)
			cost = absf(bird.y - _config.hip_height) + 0.35 * horizontal
			# Leave room to meet a drive in front and still reach it as
			# it passes. Slow drops need much less room than flat drives.
			depth += minf(absf(velocity.z) * _config.swing_window * 0.5, _config.reach * 0.4)
		depth = clampf(depth, _config.net_standoff, _config.half_length + _config.back_runoff)
		var limit := _config.doubles_half_width + _config.side_runoff
		var spot := Vector3(clampf(bird.x, -limit, limit), 0, side * depth)
		if not Movement.reachable(spot, bird, _config):
			continue
		if cost < best:
			best = cost
			center = spot
	# Classify the actual flight on the receiving side, including tape deflections.
	low_forecourt = not high and landing.z * side > 0.0 and absf(landing.z) <= _config.pickup_zone
	if not center.is_finite():
		return
	for index in path.size():
		if Movement.reachable(center, path[index], _config):
			opens = first + index * STEP
			break


## The hitter clock and the queued swing use the same simulation time.
func peak_offset() -> float:
	return _hitter.stroke_age - _peak


## Delay until takeoff for the first high contact at this athlete's apex.
## Both the prompt and the simulation use the same sampled incoming flight.
func jump_wait(feet: Feet, lead := 0.0) -> float:
	if (
		_overheads.is_empty()
		or (feet.human_controlled and not feet.in_circle)
		or feet.airborne()
		or feet.lunging()
		or feet.recovery > 0.0
	):
		return INF
	if feet.intent in [Feet.Intent.PLACE, Feet.Intent.CLEAR, Feet.Intent.DROP]:
		return INF
	var motion := feet.stats.motion
	var action := feet.charge_shot if feet.charging else feet.swing
	if action not in [&"", &"hit", &"smash"] or feet.energy < motion.jump_cost:
		return INF
	if motion.gravity <= 0 or motion.jump_height <= 0:
		return INF
	var automatic := action == &"hit" or not feet.human_controlled
	if automatic and feet.energy - motion.jump_cost < motion.fatigue_threshold:
		return INF
	return _takeoff(feet, automatic, lead)


func _takeoff(feet: Feet, automatic: bool, lead: float) -> float:
	var motion := feet.stats.motion
	var apex := sqrt(2.0 * motion.jump_height / motion.gravity)
	# The idle prompt previews a manual smash, which plants on press.
	var stop := 0.0 if not automatic else feet.velocity.length() / maxf(motion.braking, 0.01)
	var body := feet.position + feet.velocity * (0.5 * stop)
	if body.distance_to(center) > motion.return_radius:
		return INF
	for index in _overheads.size():
		var high := _overheads[index] - Vector3.UP * motion.jump_height
		if high.y < motion.smash_height:
			break
		if not Movement.reachable(body, high, motion):
			continue
		var wait := _first_high + index * STEP - _hitter.stroke_age - apex - lead
		# Too late to reach the bonus band, or still running at takeoff.
		if wait < -motion.jump_tolerance or stop > maxf(0.0, wait) + lead + STEP:
			return INF
		if (
			automatic
			and (high - body).slide(Vector3.UP).length() > motion.reach * motion.attack_reach_ratio
		):
			return INF
		return wait
	return INF


func sync_state() -> Array:
	return [center, low_forecourt, landing, opens, _overheads, _peak, _first_high]
