extends RefCounted

const Command := preload("res://src/simulation/player_command.gd")
const ACTIONS := [
	&"restart",
	&"format",
	&"level",
	&"style",
	&"serve",
	&"jump",
	&"clear",
	&"drop",
	&"smash",
	&"drive",
	&"slice"
]
var _pending: StringName = &""


func capture(event: InputEvent) -> void:
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action):
			if _pending != &"restart":
				_pending = action
			return


func take_action() -> StringName:
	var action := _pending
	_pending = &""
	return action


func movement() -> Vector2:
	return Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back")


func aim() -> float:
	return Input.get_axis(&"aim_left", &"aim_right")


func sprinting() -> bool:
	return Input.is_action_pressed(&"sprint")


func command() -> Command:
	var action := take_action()
	if action in [&"format", &"restart", &"style", &"level"]:
		action = &""
	return Command.new(movement(), aim(), action, sprinting())
