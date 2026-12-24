extends RefCounted

const Selection := preload("res://src/players/selection.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const OPTIONS := [&"sound", &"guide"]
const VOLUMES := [&"effects_volume", &"crowd_volume", &"ui_volume"]
const FILE := "user://settings.cfg"

var selection := Selection.new()
var division := Selection.Roster.Pair.MEN
var mixed: bool:
	get:
		return division == Selection.Roster.Pair.MIXED_MAN
var pairing: Selection.Roster.Pair:
	get:
		return Selection.Roster.Pair.MIXED_WOMAN if mixed and play_as_woman else division
var play_as_woman := false
var format := Board.Format.CLASSIC
var style := Tactics.Style.ALL_ROUNDER
var difficulty := Tactics.Difficulty.NORMAL
var effects_volume := 100
var crowd_volume := 100
var ui_volume := 100
var sound := true
var guide := true


func restore(path: String) -> void:
	if path.is_empty() or not FileAccess.file_exists(path):
		return
	var data := ConfigFile.new()
	if data.load(path) != OK:
		return
	selection.read(data)
	for key: StringName in VOLUMES:
		var level: Variant = data.get_value("audio", key, 100)
		if level is int:
			set(key, clampi(level, 0, 100))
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
	for key: StringName in VOLUMES:
		data.set_value("audio", key, get(key))
	selection.write(data)
	return data.save(path)


func roster_key(page: StringName) -> StringName:
	return Selection.Roster.KEYS[pairing] if page == &"doubles" else page


func lineup(page: StringName) -> PackedInt32Array:
	return selection.players(roster_key(page))


func change(id: StringName, amount: int) -> void:
	match id:
		&"lineup":
			division = Selection.Roster.cycle(division, amount)
		&"play_as_woman":
			play_as_woman = not play_as_woman
		&"format":
			format = posmod(format + amount, Board.Format.size()) as Board.Format
		&"difficulty":
			difficulty = posmod(difficulty + amount, Tactics.LEVELS.size()) as Tactics.Difficulty
		&"style":
			style = posmod(style + amount, Tactics.STYLES.size()) as Tactics.Style
		_:
			if id in VOLUMES:
				set(id, clampi(int(get(id)) + amount * 10, 0, 100))
			elif id in OPTIONS:
				set(id, not get(id))
