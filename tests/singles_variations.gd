extends RefCounted

const Shots := preload("res://src/simulation/shots.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const CONFIG := preload("res://data/match.tres")

var _flight := Flight.new(CONFIG)
var _contacts := Contacts.new(_flight)
var _feet := Feet.new(CONFIG, -1.0, CONFIG.cpu_speed)


func run(check: Callable, _root: Window) -> bool:
	var point := Vector3(0, 2.55, -4.1)
	var clear := _shot(&"clear", point)
	var attack := _shot(&"attack_clear", point)
	check.call(
		(
			attack.path.y < clear.path.y
			and _velocity(point, attack).y < _velocity(point, clear).y
			and attack.path.x > CONFIG.long_service
		),
		"Attacking clear takes a lower, quicker route to the back"
	)
	var drop := _shot(&"drop", point)
	var fast := _shot(&"fast_drop", point)
	check.call(
		(
			fast.path.y < drop.path.y
			and fast.path.x > drop.path.x
			and _velocity(point, fast).length() > _velocity(point, drop).length()
		),
		"A fast drop lands deeper and earlier than a soft drop"
	)
	for kind: StringName in [&"attack_clear", &"fast_drop", &"half_smash"]:
		for depth: float in [2.1, 4.1, 6.7]:
			for height: float in [Shots.minimum(kind, CONFIG), CONFIG.max_contact]:
				var source := Vector3(CONFIG.aim_width, height, -depth)
				var shot := _shot(kind, source)
				var initial := _velocity(source, shot)
				if kind == &"half_smash":
					var full := _velocity(source, _shot(&"smash", source))
					check.call(
						initial.length() < full.length() and initial.y < 0,
						"A half smash stays downward and below full pace"
					)
				_contacts.trace(source, initial, shot.path.y)
				var safe := (
					_contacts.surface == Contacts.Surface.NET_PLANE
					and _contacts.clearance() > CONFIG.cork_radius
				)
				_contacts.trace(_contacts.end.position, _contacts.end.velocity, shot.path.y)
				check.call(
					(
						shot.kind == kind
						and safe
						and _contacts.surface == Contacts.Surface.FLOOR
						and (
							_contacts.end.position.distance_to(
								Vector3(shot.target_x, 0, shot.path.x)
							)
							< 0.02
						)
					),
					"%s clears the net and reaches its target from %s" % [kind, source]
				)
	return true


func _shot(action: StringName, point: Vector3) -> Shots.Result:
	_feet.reset(point.slide(Vector3.UP))
	return Shots.resolve(action, -CONFIG.aim_width, point, _feet, CONFIG)


func _velocity(point: Vector3, shot: Shots.Result) -> Vector3:
	return _flight.launch(point, Vector3(shot.target_x, 0, shot.path.x), shot.path.y).limit_length(
		CONFIG.max_launch_speed
	)
