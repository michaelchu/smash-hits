extends RefCounted

const Shots := preload("res://src/simulation/shots.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Config := preload("res://src/simulation/config.gd")
const NET_GAP := 0.02
const EPSILON := 0.000001


## Both live and forecast feet have already previewed this bounded interval.
static func racket_fraction(
	feet: Feet, bird: Vector3, end: Vector3, dt: float, action: StringName, config: Config
) -> float:
	var minimum := Shots.contact_minimum(action, feet, config, bird.z)
	if feet.pickup or feet.diving:
		minimum = config.pickup_min_height
	var fraction := _racket(feet, bird, end, dt, minimum, config)
	# Incoming flight moves away from the net. If reach opens outside
	# the kill zone, retry with the ordinary overhead height.
	if (
		action == &"smash"
		and fraction >= 0
		and minimum > config.min_contact
		and minimum < config.smash_height
		and config.attack_height(lerpf(bird.z, end.z, fraction)) > minimum
	):
		return _racket(feet, bird, end, dt, config.smash_height, config)
	return fraction


static func _racket(
	feet: Feet, bird: Vector3, end: Vector3, dt: float, minimum: float, config: Config
) -> float:
	return contact_fraction(
		feet.position,
		feet.predicted,
		bird - Vector3.UP * feet.jump_height,
		end - Vector3.UP * feet.height_after(dt),
		config.reach,
		minimum,
		config.max_contact,
		maxf(0.0, config.swing_cooldown - feet.stroke_age) / dt,
		config
	)


static func reachable(body: Vector3, bird: Vector3, config: Config) -> bool:
	return (
		contact_fraction(
			body,
			body,
			bird,
			bird,
			config.reach,
			config.min_contact,
			config.max_contact,
			0.0,
			config
		)
		>= 0.0
	)


## Earliest fraction in [0, 1] where the moving shuttle enters the moving
## reach cylinder. Restrict height, court side and radius at the SAME time.
## A negative result indicates no intersection during the active swing.
static func contact_fraction(
	body: Vector3,
	next_body: Vector3,
	bird: Vector3,
	next_bird: Vector3,
	radius: float,
	low: float,
	high: float,
	earliest := 0.0,
	config: Config = null
) -> float:
	# Allow a micrometre of rounding at inclusive Vector3 boundaries.
	low -= EPSILON
	high += EPSILON
	var side := signf(body.z)
	if maxf(bird.z * side, next_bird.z * side) < NET_GAP - EPSILON:
		return -1.0
	if maxf(bird.y, next_bird.y) < low or minf(bird.y, next_bird.y) > high:
		return -1.0
	var enter := earliest
	var leave := 1.0
	var dy := next_bird.y - bird.y
	if dy != 0.0:
		var bottom := (low - bird.y) / dy
		var top := (high - bird.y) / dy
		enter = maxf(enter, minf(bottom, top))
		leave = minf(leave, maxf(bottom, top))
	var dz := (next_bird.z - bird.z) * side
	if dz > 0.0:
		enter = maxf(enter, (NET_GAP - EPSILON - bird.z * side) / dz)
	elif dz < 0.0:
		leave = minf(leave, (NET_GAP - EPSILON - bird.z * side) / dz)

	var start := bird - body
	var change := (next_bird - next_body) - start
	# Intersect both the horizontal cylinder and the combined reach of
	# torso, racket arm and strings. A wide ball cannot also be overhead.
	var radial := _within(start.slide(Vector3.UP), change.slide(Vector3.UP), radius)
	enter = maxf(enter, radial.x)
	leave = minf(leave, radial.y)
	if config != null and enter <= leave:
		var shoulder := _within(start - Vector3.UP * config.hip_height, change, config.swing_span)
		enter = maxf(enter, shoulder.x)
		leave = minf(leave, shoulder.y)
	return enter if enter <= leave else -1.0


static func _within(offset: Vector3, change: Vector3, radius: float) -> Vector2:
	var a := change.length_squared()
	var b := offset.dot(change)
	var c := offset.length_squared() - radius * radius
	var tolerance := EPSILON * 2.0 * radius
	if a == 0.0:
		return Vector2(0, 1) if c <= tolerance else Vector2(1, -1)
	var discriminant := b * b - a * c
	if discriminant < -a * tolerance:
		return Vector2(1, -1)
	var root := sqrt(maxf(0.0, discriminant))
	return Vector2((-b - root) / a, (-b + root) / a)
