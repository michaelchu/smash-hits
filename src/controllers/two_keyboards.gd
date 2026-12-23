extends RefCounted

enum State { PLAYER_1, PLAYER_2, READY, PERMISSION, LOST, MISSING }
const Human := preload("res://src/controllers/human.gd")
const Command := preload("res://src/simulation/player_command.gd")
const SHOTS := [&"serve", &"clear", &"drop", &"smash", &"drive", &"slice"]

var state := State.PLAYER_1
var _process: Dictionary = {}
var _held: Array[int] = [0, 0]
var _buttons: Array[Human.Buttons] = [Human.Buttons.new(), Human.Buttons.new()]


func open() -> void:
	close()
	var path := OS.get_environment("SMASH_KEYBOARDS")
	if path.is_empty():
		path = OS.get_executable_path().get_base_dir().path_join("SmashKeyboards")
	if not FileAccess.file_exists(path):
		path = ProjectSettings.globalize_path("res://build/SmashKeyboards")
	if not FileAccess.file_exists(path):
		state = State.MISSING
		return
	_process = OS.execute_with_pipe(path, [], false)
	state = State.LOST if _process.is_empty() else State.PLAYER_1


func close() -> void:
	if not _process.is_empty():
		if OS.is_process_running(_process.pid):
			OS.kill(_process.pid)
		_process.clear()
	clear()


func clear() -> void:
	_held.fill(0)
	for buttons in _buttons:
		buttons.clear()


func poll() -> void:
	if _process.is_empty():
		return
	var pipe: FileAccess = _process.stdio
	var data := pipe.get_buffer(256)
	for byte in data:
		receive(byte)
	if data.is_empty() and not OS.is_process_running(_process.pid) and state != State.PERMISSION:
		state = State.LOST


# One byte per transition from tools/macos/keyboards.m. Pairing presses never play a shot.
func receive(byte: int) -> void:
	if byte < 128:
		match byte:
			1:
				state = State.PLAYER_2
			2:
				state = State.READY
			3:
				state = State.PERMISSION
			4:
				state = State.LOST
		clear()
		return
	var side := (byte >> 5) & 1
	var index := byte & 15
	if state != State.READY or index >= 12:
		return
	var bit := 1 << index
	var down := bool(byte & 16)
	if bool(_held[side] & bit) == down:
		return
	if down:
		_held[side] |= bit
	else:
		_held[side] &= ~bit
	if index >= 6:
		_buttons[side].capture(SHOTS[index - 6], down)


func command(side: int) -> Command:
	var keys := _held[side]
	var move := Vector2(((keys >> 1) & 1) - (keys & 1), ((keys >> 3) & 1) - ((keys >> 2) & 1))
	return Command.new(move, move.x, _buttons[side].take_action(), false, bool(keys & 0x30))
