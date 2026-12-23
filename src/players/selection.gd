extends RefCounted

const Roster := preload("res://src/players/roster.gd")
const MODES := [
	&"singles", &"doubles", &"mixed_man", &"mixed_woman", &"multiplayer", &"training", &"tour"
]
const ORDER := [0, 2, 1, 3]

var saved: Dictionary[StringName,PackedInt32Array] = {}
var origin: StringName
var key: StringName
var draft := PackedInt32Array()
var slot := 0


static func mode(page: StringName, mixed: bool, blue: bool) -> StringName:
	if page == &"doubles" and mixed:
		return &"mixed_woman" if blue else &"mixed_man"
	return page


static func count(page: StringName) -> int:
	if page in [&"training", &"tour"]:
		return 1
	return 4 if page in [&"doubles", &"mixed_man", &"mixed_woman"] else 2


static func allowed(page: StringName, index: int, id: int, occupied := PackedInt32Array()) -> bool:
	if not Roster.valid(id) or (id != Roster.CLASSIC and occupied.has(id)):
		return false
	if not id or page not in [&"mixed_man", &"mixed_woman"]:
		return true
	return Roster.player(id).woman == _woman(page, index)


static func next_profile(page: StringName, ids: PackedInt32Array, seat: int, direction: int) -> int:
	var id := ids[seat]
	for step in Roster.ALL.size():
		id = posmod(id + direction, Roster.ALL.size())
		if allowed(page, seat, id, ids):
			return id
	return Roster.CLASSIC


static func _woman(page: StringName, index: int) -> bool:
	return index == 1 or index == (0 if page == &"mixed_woman" else 2)


func read(data: ConfigFile) -> void:
	for page: StringName in MODES:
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


func begin(page: StringName, choice: StringName) -> void:
	origin = page
	key = choice
	draft = players(key)
	slot = 0


func cycle(change_slot: bool, direction: int) -> void:
	if change_slot:
		var order := ORDER if draft.size() == 4 else [0, 1]
		slot = order[posmod(order.find(slot) + direction, draft.size())]
		return
	draft[slot] = next_profile(key, draft, slot, direction)


func role() -> String:
	if origin == &"multiplayer":
		return "You" if slot == 0 else "Local P2"
	var label: String = ["You", "Opponent", "Partner", "Rival 2"][slot]
	if key in [&"mixed_woman", &"mixed_man"]:
		label += "  /  " + ("Woman" if _woman(key, slot) else "Man")
	return label
