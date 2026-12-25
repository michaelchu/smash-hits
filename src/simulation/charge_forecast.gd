extends RefCounted

## Predict contact for a planted charge or forward pickup. A later release,
## a moving partner or an opponent's interception can change the result.
const Seats := preload("res://src/simulation/seats.gd")
const Game := preload("res://src/simulation/match.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Config := preload("res://src/simulation/config.gd")
const Shots := preload("res://src/simulation/shots.gd")
const Movement := preload("res://src/simulation/movement.gd")
const FLOOR_STEP := 1.0 / 30.0

var seconds := INF
var pickup_window := 0.0
var kind: StringName
var _config: Config
var _flight: Flight
var _path: Contacts
var _feet: Array[Feet] = []


func _init(config: Config) -> void:
	_config = config
	_flight = Flight.new(config)
	_path = Contacts.new(_flight)
	for sign_z: float in [1, -1]:
		_feet.append(Feet.new(config, sign_z, config.human_speed))


func predict(game: Game, side: int, lead := 0.0) -> Vector3:
	if game.serve_input == Game.ServeInput.AIMING and side == game.server_id:
		return _landing(game.bird, game.lineup.players[side], game.serve_shot())
	seconds = INF
	kind = &""
	if (
		game.waiting
		or game.receiver != Seats.team_of(side)
		or (game.serving and game.lineup.assigned != side)
	):
		return Vector3.INF
	var actual := game.lineup.players[side]
	# A released touch still needs a name for the shot it committed.
	if not actual.charging and actual.swing != &"hit":
		return Vector3.INF
	var feet := _feet[Seats.team_of(side)]
	feet.copy_motion(actual)
	feet.intent = actual.intent
	var target := game.lineup.target
	var wait := target.jump_wait(actual, lead)
	var action := actual.charge_shot
	if is_finite(wait):
		wait = lead + maxf(0.0, wait)
		feet.jump_error = absf(target.peak_offset() + lead)
		action = &"smash"
	var point := _contact(game.bird, game.velocity, feet, action, &"", wait)
	if not point.is_finite():
		return Vector3.INF
	if actual.in_circle:
		feet.queue_age = maxf(0.0, seconds - lead)
	var width := _config.doubles_aim_width if game.kind == Game.Kind.DOUBLES else _config.aim_width
	var shot := Shots.resolve(
		action,
		actual.swing_aim * width,
		point,
		feet,
		feet.stats.motion,
		actual.swing_depth,
		actual.charge_ratio,
		&"",
		game.placement_sample(side),
		game.lineup.auto_plan(side)
	)
	feet.quality = shot.quality
	kind = shot.kind
	return _landing(point, feet, shot)


func pickup(game: Game, side: int, point: Vector3, velocity: Vector3) -> StringName:
	var feet := _feet[Seats.team_of(side)]
	var incoming := game.incoming_stroke()
	feet.copy_motion(game.lineup.players[side])
	feet.begin_charge(game.lineup.movement(side), &"hit", point, incoming)
	if feet.charging:
		feet.release_charge(point, incoming)
	if not feet.pickup:
		return &""
	pickup_window = feet.tap_window
	var contact := _contact(point, velocity, feet, &"hit", incoming)
	if not contact.is_finite():
		return &""
	return (
		Shots
		. resolve(
			&"hit",
			0,
			contact,
			feet,
			feet.stats.motion,
			0,
			0,
			incoming,
			Vector2.ZERO,
			game.lineup.auto_plan(side)
		)
		. kind
	)


func _contact(
	point: Vector3,
	velocity: Vector3,
	feet: Feet,
	action: StringName,
	incoming: StringName = &"",
	wait := INF
) -> Vector3:
	# Use the same bounded step and moving reach as the actual racket.
	# Movement inputs while charging change aim only.
	const DT := Game.MAX_INTERVAL
	for tick in ceili(Flight.MAX_SHOT_SECONDS / DT):
		if wait <= (tick + 0.5) * DT:
			feet.jump()
			wait = INF
		if incoming != &"":
			if not feet.pickup:
				break
			feet.try_rescue(point, feet.approach, incoming)
		var live := _path.forecast(point, velocity, DT)
		if not live and _path.surface != Contacts.Surface.FLOOR:
			break
		feet.preview(Vector2.ZERO, DT)
		var fraction := Movement.racket_fraction(
			feet, point, _path.end.position, DT, action, _config
		)
		if fraction >= 0:
			if feet.pickup and not feet.swing_active_at(fraction * DT):
				break
			seconds = (tick + fraction) * DT
			feet.commit(fraction, true)
			return point.lerp(_path.end.position, fraction)
		if not live:
			break
		feet.commit()
		point = _path.end.position
		velocity = _path.end.velocity
	return Vector3.INF


func _landing(point: Vector3, feet: Feet, shot: Shots.Result) -> Vector3:
	# Resolve the actual launch rather than assuming the requested depth
	# survives speed limits, jump bonuses and tape clips.
	var target := Vector3(shot.target_x, 0, -signf(point.z) * shot.path.x)
	var velocity := Shots.launch(_flight, point, target, shot.path.y, shot.pace, shot.kind, feet)
	for tick in ceili(Flight.MAX_SHOT_SECONDS / FLOOR_STEP):
		if not _path.forecast(point, velocity, FLOOR_STEP):
			if _path.surface == Contacts.Surface.FLOOR and _path.end.position.z * target.z > 0:
				return _path.end.position
			break
		point = _path.end.position
		velocity = _path.end.velocity
	return Vector3.INF
