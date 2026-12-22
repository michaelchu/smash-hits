extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const OPTIONS := [&"sound", &"guide", &"keys"]
const FILE := "user://settings.cfg"

var format := Board.Format.CLASSIC
var style := Tactics.Style.ALL_ROUNDER
var difficulty := Tactics.Difficulty.NORMAL
var sound := true
var guide := true
var keys := true


func restore(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var data := ConfigFile.new()
	if data.load(path) != OK:
		return
	for option: StringName in OPTIONS:
		var value: Variant = data.get_value("display", option, get(option))
		if value is bool:
			set(option, value)


func save(path: String) -> Error:
	if path.is_empty():
		return OK
	var data := ConfigFile.new()
	for option: StringName in OPTIONS:
		data.set_value("display", option, get(option))
	return data.save(path)


func change(id: StringName, amount: int) -> void:
	match id:
		&"format":
			format = posmod(format + amount, Board.Format.size()) as Board.Format
		&"difficulty":
			difficulty = posmod(difficulty + amount, Tactics.LEVELS.size()) as Tactics.Difficulty
		&"style":
			style = posmod(style + amount, Tactics.STYLES.size()) as Tactics.Style
		_:
			if id in OPTIONS:
				set(id, not get(id))
