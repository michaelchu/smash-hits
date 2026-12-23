extends RefCounted

const Roster := preload("res://src/players/roster.gd")
const MODES := [
	&"singles",
	&"men",
	&"women",
	&"doubles",
	&"mixed_man",
	&"mixed_woman",
	&"multiplayer",
	&"training",
	&"tour"
]
# Local doubles stores human seats first. The two middle seats share eligibility
# in every division and swap sides when playing together.
const LOCAL := [&"local_men", &"local_mixed", &"local_women", &"local_open"]

var saved: Dictionary[StringName,PackedInt32Array] = {}
var origin: StringName
var draft := PackedInt32Array()


static func count(page: StringName) -> int:
	if page in [&"training", &"tour"]:
		return 1
	return 4 if page in Roster.KEYS or page in LOCAL else 2


static func allowed(page: StringName, index: int, id: int, occupied := PackedInt32Array()) -> bool:
	if page in LOCAL:
		page = Roster.KEYS[LOCAL.find(page)]
	if not Roster.valid(id):
		return false
	id = Roster.identity(id)
	for other in occupied:
		if id and Roster.identity(other) == id:
			return false
	if not id or page not in Roster.KEYS or page == &"doubles":
		return true
	return Roster.player(id).woman == _woman(page, index)


static func next_profile(page: StringName, ids: PackedInt32Array, seat: int, direction: int) -> int:
	var id := Roster.identity(ids[seat])
	for step in Roster.ALL.size():
		id = posmod(id + direction, Roster.ALL.size())
		if allowed(page, seat, id, ids):
			return id
	return Roster.CLASSIC


static func _woman(page: StringName, index: int) -> bool:
	if page in [&"men", &"women"]:
		return page == &"women"
	return index == 1 or index == (0 if page == &"mixed_woman" else 2)


func read(data: ConfigFile) -> void:
	for page: StringName in MODES + LOCAL + [&"local_singles"]:
		if (
			(page in LOCAL or page == &"local_singles")
			and not data.has_section_key("roster", String(page) + "0")
		):
			continue
		var ids := PackedInt32Array()
		for i in count(page):
			var value: Variant = data.get_value("roster", String(page) + str(i), 0)
			ids.append(value if value is int and allowed(page, i, value, ids) else 0)
		saved[page] = ids


func write(data: ConfigFile) -> void:
	for page in saved:
		for i in saved[page].size():
			data.set_value("roster", String(page) + str(i), saved[page][i])


func players(page: StringName) -> PackedInt32Array:
	if not saved.has(page):
		var ids := PackedInt32Array()
		ids.resize(count(page))
		return ids
	return saved[page].duplicate()
