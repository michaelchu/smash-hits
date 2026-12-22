extends RefCounted

const Command := preload("res://src/simulation/player_command.gd")
const ACTIONS := [
	&"restart",
	&"format",
	&"level",
	&"style",
	&"jump",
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
	var _held := false
	var _active := false

	func clear() -> void:
		_pending = &""
		_held = false
		_active = false

	func capture(action: StringName, pressed: bool) -> void:
		if action == &"serve":
			if pressed == _held:
				return
			_held = pressed
		if pressed and _pending != &"restart":
			_pending = action

	func take_action() -> StringName:
		if _pending != &"":
			var action := _pending
			_pending = &""
			_active = action == &"serve"
			return action
		if not _active:
			return &""
		if _held:
			return &"hold"
		_active = false
		return &"release"


var _buttons := Buttons.new()


func clear() -> void:
	_buttons.clear()


func capture(event: InputEvent) -> void:
	if event.is_action_pressed(&"serve"):
		_buttons.capture(&"serve", true)
		return
	if event.is_action_released(&"serve"):
		_buttons.capture(&"serve", false)
		return
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action):
			_buttons.capture(action, true)
			return


func take_action() -> StringName:
	return _buttons.take_action()


func movement() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


func aim() -> float:
	return Input.get_axis(&"move_left", &"move_right")


func sprinting() -> bool:
	return Input.is_action_pressed(&"sprint")


func command() -> Command:
	var action := take_action()
	if action in [&"format", &"restart", &"style", &"level"]:
		action = &""
	return Command.new(movement(), aim(), action, sprinting())
