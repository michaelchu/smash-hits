extends RefCounted

const Shots := preload("res://src/simulation/shots.gd")
const Contacts := preload("res://src/simulation/contacts.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Feet := preload("res://src/simulation/footwork.gd")
const CONFIG := preload("res://data/match.tres")

var _flight := Flight.new(CONFIG)
var _contacts := Contacts.new(_flight)


func run(check: Callable, _root: Window) -> bool:
	for side: float in [-1, 1]:
		var feet := Feet.new(CONFIG, side, CONFIG.human_speed)
		var high := Vector3(0, 2.6, side * 2.5)
		for action: StringName in [&"clear", &"smash", &"drop", &"slice", &"drive", &"hit"]:
			_compare(check, feet, high, action)
		var low := Vector3(0, 1.35, side)
		_compare(check, feet, low, &"clear")
		_compare(check, feet, low, &"drop")
		feet.reset(high.slide(Vector3.UP))
		feet.jump_height = CONFIG.jump_height
		_compare(check, feet, high + Vector3.UP * feet.jump_height, &"smash")
	return true


func _compare(check: Callable, feet: Feet, point: Vector3, action: StringName) -> void:
	feet.position = point.slide(Vector3.UP)
	var x := CONFIG.aim_width
	var natural := Shots.resolve(action, x, point, feet, CONFIG)
	var short := Shots.resolve(action, x, point, feet, CONFIG, -1)
	var deep := Shots.resolve(action, x, point, feet, CONFIG, 1)
	var kind := natural.kind
	check.call(
		short.path.x < natural.path.x and natural.path.x < deep.path.x,
		"%s accepts shallow and deep placement" % kind
	)
	for shot: Shots.Result in [short, deep]:
		check.call(
			(
				shot.kind == kind
				and shot.quality == natural.quality
				and shot.target_x == natural.target_x
			),
			"%s depth leaves shot selection, quality and lateral aim intact" % kind
		)
		var goal := Vector3(shot.target_x, 0, -signf(point.z) * shot.path.x)
		var velocity := _flight.launch(point, goal, shot.path.y).limit_length(
			CONFIG.max_launch_speed
		)
		if kind == &"jump_smash":
			velocity = Shots.jump_launch(point, velocity, feet, _flight)
		_contacts.trace(point, velocity, shot.path.y)
		check.call(
			(
				_contacts.surface == Contacts.Surface.NET_PLANE
				and _contacts.clearance() > CONFIG.cork_radius
			),
			"%s direction clears the tape" % kind
		)
	if kind == &"clear":
		check.call(
			short.path.y < natural.path.y and deep.path.y > natural.path.y,
			"High and attacking clear timing"
		)
	if kind in [&"drop", &"slice"]:
		check.call(
			short.path.y > natural.path.y and deep.path.y < natural.path.y,
			"Stop and fast drop timing"
		)
