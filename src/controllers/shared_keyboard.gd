extends RefCounted

## Two independent sets of physical keys on a shared, screen-relative court.
const Command := preload("res://src/simulation/player_command.gd")
const Human := preload("res://src/controllers/human.gd")
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_S, KEY_C],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_N],
]
const ACTIONS := [
	{
		KEY_SPACE: &"serve",
		KEY_V: &"jump",
		KEY_F: &"clear",
		KEY_G: &"drop",
		KEY_H: &"smash",
		KEY_R: &"drive",
		KEY_T: &"slice"
	},
	{
		KEY_ENTER: &"serve",
		KEY_B: &"jump",
		KEY_J: &"clear",
		KEY_K: &"drop",
		KEY_L: &"smash",
		KEY_I: &"drive",
		KEY_O: &"slice"
	},
]

var _held: Dictionary[int, bool] = {}
var _buttons: Array[Human.Buttons] = [Human.Buttons.new(), Human.Buttons.new()]


func clear() -> void:
	_held.clear()
	for buttons in _buttons:
		buttons.clear()


func capture(event: InputEvent) -> void:
	if event is not InputEventKey or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	_held[code] = event.pressed
	for side in 2:
		if ACTIONS[side].has(code):
			_buttons[side].capture(ACTIONS[side][code], event.pressed)


func _axis(minus: int, plus: int) -> float:
	return float(_held.get(plus, false)) - float(_held.get(minus, false))


func command(side: int) -> Command:
	var keys: Array = KEYS[side]
	var move := Vector2(_axis(keys[0], keys[1]), _axis(keys[2], keys[3]))
	var aim := move.x
	var action := _buttons[side].take_action()
	return Command.new(move, aim, action, _held.get(keys[4], false))
