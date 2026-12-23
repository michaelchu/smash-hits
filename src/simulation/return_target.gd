extends RefCounted

## One flight forecast shared by the receiver and the return guide.
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Movement := preload("res://src/simulation/movement.gd")
const Config := preload("res://src/simulation/config.gd")
const STEP := 1.0 / 60.0

var center := Vector3.INF
var landing := Vector3.ZERO
var opens := INF
var _config: Config
var _contacts: Contacts


func _init(config: Config) -> void:
	_config = config
	_contacts = Contacts.new(Flight.new(config))


func plan(bird: Vector3, velocity: Vector3, feet: Vector3, age: float) -> void:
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
		if bird.z * side < Movement.NET_GAP or bird.y < _config.min_contact:
			continue
		if path.is_empty():
			first = age + (index + 1) * STEP
		path.append(bird)
		if bird.y >= _config.smash_height:
			high = true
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
	if not center.is_finite():
		return
	for index in path.size():
		if Movement.reachable(center, path[index], _config):
			opens = first + index * STEP
			break
