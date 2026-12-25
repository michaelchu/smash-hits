extends RefCounted

## Two independent sets of physical keys on a shared, screen-relative court.
const Command := preload("res://src/simulation/player_command.gd")
const Human := preload("res://src/controllers/human.gd")
const KEYS := [
	[KEY_A, KEY_D, KEY_W, KEY_S],
	[KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN],
]
const ACTIONS := [
	{
		KEY_SPACE: &"serve",
		KEY_F: &"clear",
		KEY_G: &"drop",
		KEY_H: &"smash",
		KEY_R: &"drive",
		KEY_T: &"slice"
	},
	{
		KEY_ENTER: &"serve",
		KEY_J: &"clear",
		KEY_K: &"drop",
		KEY_L: &"smash",
		KEY_I: &"drive",
		KEY_O: &"slice"
	},
]

var _shift := [false, false]
var _held: Dictionary[int, bool] = {}
var _buttons: Array[Human.Buttons] = [Human.Buttons.new(), Human.Buttons.new()]


func clear() -> void:
	_held.clear()
	_shift.fill(false)
	for buttons in _buttons:
		buttons.clear()


func capture(event: InputEvent) -> void:
	if event is not InputEventKey or event.echo:
		return
	var code: int = event.physical_keycode if event.physical_keycode else event.keycode
	if code == KEY_SHIFT:
		_shift[int(event.location == KEY_LOCATION_RIGHT)] = event.pressed
		return
	_held[code] = event.pressed
	for side in 2:
		if ACTIONS[side].has(code):
			_buttons[side].capture(ACTIONS[side][code], event.pressed)


func _axis(minus: int, plus: int) -> float:
	return float(_held.get(plus, false)) - float(_held.get(minus, false))


func command(side: int) -> Command:
	var keys: Array = KEYS[side]
	var move := Vector2(_axis(keys[0], keys[1]), _axis(keys[2], keys[3]))
	if side == 0:
		move = Human.with_stick(move)
	var aim := move.x
	var action := _buttons[side].take_action()
	return Command.new(move, aim, action, false, _shift[side])
