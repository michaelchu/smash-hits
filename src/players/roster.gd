extends RefCounted

# The first four values are the ordered room settings. MIXED_WOMAN swaps the
# near-side roles in single-player doubles only.
enum Pair { MEN, MIXED_MAN, WOMEN, OPEN, MIXED_WOMAN }
const Profile := preload("res://src/players/player_profile.gd")
const CLASSIC := 0
const LINEUPS := ["Men’s Doubles", "Mixed Doubles", "Women’s Doubles", "Open"]
const KEYS := [&"men", &"mixed_man", &"women", &"doubles", &"mixed_woman"]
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


static func cycle(pair: Pair, amount: int) -> Pair:
	return posmod(pair + amount, LINEUPS.size()) as Pair


static func classic_model(pair: Pair, seat: int) -> int:
	match pair:
		Pair.MEN:
			return 0 if seat % 2 == 0 else 3
		Pair.WOMEN:
			return 2 if seat % 2 == 0 else 1
	return -1
