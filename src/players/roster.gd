extends RefCounted

const Profile := preload("res://src/players/player_profile.gd")
const CLASSIC := 0
const ALL := [
	preload("res://data/players/classic.tres"),
	preload("res://data/players/rin.tres"),
	preload("res://data/players/teo.tres"),
	preload("res://data/players/jae.tres"),
	preload("res://data/players/ali.tres"),
	preload("res://data/players/kit.tres"),
	preload("res://data/players/noa.tres"),
	preload("res://data/players/eli.tres"),
	preload("res://data/players/maya.tres"),
]


static func valid(id: int) -> bool:
	return id >= 0 and id < ALL.size()


static func player(id: int) -> Profile:
	return ALL[id if valid(id) else CLASSIC]


static func slot(ids: PackedInt32Array, index: int) -> int:
	return ids[index] if index >= 0 and index < ids.size() and valid(ids[index]) else CLASSIC
