extends RefCounted

const Feet := preload("res://src/simulation/footwork.gd")
const Command := preload("res://src/simulation/player_command.gd")
const ACTIONS := [
	&"serve",
	&"restart",
	&"format",
	&"level",
	&"style",
	&"clear",
	&"drop",
	&"smash",
	&"drive",
	&"slice"
]


## Keep the press and release distinct even when a tap falls between samples.
## Each player owns a separate buffer, including on a shared keyboard.
class Buttons:
	var _pending: StringName = &""
	var _held: StringName = &""
	var _active := false

	func clear() -> void:
		_pending = &""
		_held = &""
		_active = false

	func capture(action: StringName, pressed: bool) -> void:
		if not pressed:
			if action == _held:
				_held = &""
			return
		if _pending == &"restart" or action == _held:
			return
		var shot := &"hit" if action == &"serve" else action
		var charge: Variant = Command.CHARGES.find_key(shot)
		_held = action if charge != null else &""
		_pending = charge if charge != null else action

	func take_action() -> StringName:
		if _pending != &"":
			var action := _pending
			_pending = &""
			_active = Command.CHARGES.has(action)
			return action
		if not _active:
			return &""
		if _held != &"":
			return &"hold"
		_active = false
		return &"release"


var _buttons := Buttons.new()


func clear() -> void:
	_buttons.clear()


func capture(event: InputEvent) -> void:
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action):
			_buttons.capture(action, true)
			return
		if event.is_action_released(action):
			_buttons.capture(action, false)
			return


func take_action() -> StringName:
	return _buttons.take_action()


func movement() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


func aim() -> float:
	return Input.get_axis(&"move_left", &"move_right")


func fine_position() -> bool:
	return Input.is_action_pressed(&"fine_position")


func command() -> Command:
	var action := take_action()
	if action in [&"format", &"restart", &"style", &"level"]:
		action = &""
	return Command.new(movement(), aim(), action, false, fine_position())


## Use speed along the requested direction so a tap or a reversal starts at normal pace.
static func auto_sprint(feet: Feet, move: Vector2) -> bool:
	var speed := Vector2(feet.velocity.x, feet.velocity.z).dot(move)
	return feet.top_speed > 0 and speed >= feet.run_speed * feet.stats.motion.auto_sprint_threshold
