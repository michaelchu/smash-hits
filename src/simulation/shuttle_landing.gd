extends RefCounted

## Once the point is dead only the floor can interrupt free flight.
## The cork translates while the skirt tips around it in the impact plane.
const Config := preload("res://src/simulation/config.gd")
const Contacts := preload("res://src/simulation/contacts.gd")

var position: Vector3
var velocity: Vector3
var skirt := Vector3.ZERO
var settled := false
var _config: Config
var _trail: Vector3
var _tilt := 0.0
var _spin := 0.0


func _init(config: Config, origin: Vector3, speed: Vector3) -> void:
	_config = config
	position = origin
	velocity = speed
	if position.y <= 0.0:
		_impact()


func _impact() -> void:
	position.y = 0.0
	var tangent := velocity.slide(Vector3.UP)
	if skirt == Vector3.ZERO:
		_trail = -tangent.normalized() if not tangent.is_zero_approx() else Vector3.RIGHT
		_tilt = minf(_config.skirt_rest_angle, atan2(tangent.length(), -velocity.y))
		_spin = minf(tangent.length(), _config.max_skid_speed) * _config.skirt_spin_gain
		_tip(0.0)
	var lift := minf(-velocity.y * _config.floor_restitution, _config.max_bounce_speed)
	velocity = (tangent * _config.floor_retention).limit_length(_config.max_skid_speed)
	if lift > _config.min_bounce_speed and _config.gravity > 0.0:
		velocity.y = lift


func advance(dt: float, contacts: Contacts) -> void:
	if settled:
		return
	while dt > 0.0:
		if position.y == 0.0 and velocity.y == 0.0:
			# Integrate only to rest, even if the stop falls between ticks.
			var time := minf(dt, velocity.length() / _config.skid_braking)
			var end := velocity.move_toward(Vector3.ZERO, _config.skid_braking * dt)
			position += (velocity + end) * (0.5 * time)
			velocity = end
			_tip(dt)
			settled = (
				velocity == Vector3.ZERO and _spin == 0.0 and _tilt == _config.skirt_rest_angle
			)
			return
		var elapsed := contacts.trace(position, velocity, dt)
		position = contacts.end.position
		velocity = contacts.end.velocity
		if skirt != Vector3.ZERO:
			_tip(elapsed)
		if contacts.surface == Contacts.Surface.FLOOR:
			_impact()
		dt -= elapsed


func _tip(dt: float) -> void:
	# Keep angular momentum during a hop. Once grounded, the skirt falls
	# under gravity, rocks off the rim and comes to rest on its side.
	if position.y == 0.0:
		_spin += _config.skirt_acceleration * dt
	_tilt += _spin * dt
	if _tilt >= _config.skirt_rest_angle:
		_tilt = _config.skirt_rest_angle
		_spin = -_spin * _config.floor_restitution if position.y == 0.0 else 0.0
		if absf(_spin) < _config.min_rock_speed:
			_spin = 0.0
	skirt = Vector3.UP * cos(_tilt) + _trail * sin(_tilt)


func sync_state() -> Array:
	return [position, velocity, skirt, settled, _trail, _tilt, _spin]
