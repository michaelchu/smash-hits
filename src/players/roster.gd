extends RefCounted

# The first four values are the ordered room settings. MIXED_WOMAN swaps the
# near-side roles in single-player doubles only.
enum Pair { MEN, MIXED_MAN, WOMEN, OPEN, MIXED_WOMAN }
const Profile := preload("res://src/players/player_profile.gd")
const World := preload("res://src/players/international.gd")
const Teams := preload("res://src/players/partnerships.gd")
const CLASSIC := 0
# Settings and the network carry a seat choice in one byte. An unflagged
# profile uses its original hand (team side for Default).
const ID_MASK := 15
const LEFT := 16
const RIGHT := 32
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


static func valid(choice: int) -> bool:
	return (choice & ~ID_MASK) in [0, LEFT, RIGHT] and (choice & ID_MASK) < ALL.size()


static func identity(choice: int) -> int:
	if World.valid(choice) or Teams.valid(choice):
		return choice
	return choice & ID_MASK if valid(choice) else CLASSIC


static func player(choice: int) -> Profile:
	if Teams.valid(choice):
		return Teams.player(choice)
	return World.players[World.index(choice)] if World.valid(choice) else ALL[identity(choice)]


static func slot(ids: PackedInt32Array, index: int) -> int:
	return (
		ids[index]
		if (
			index >= 0
			and index < ids.size()
			and (valid(ids[index]) or World.valid(ids[index]) or Teams.valid(ids[index]))
		)
		else CLASSIC
	)


static func left(choice: int, seat := 0) -> bool:
	match choice & ~ID_MASK:
		LEFT:
			return true
		RIGHT:
			return false
	return player(choice).left if identity(choice) else seat % 2 == 1


static func toggle(choice: int, seat := 0) -> int:
	return identity(choice) | (RIGHT if left(choice, seat) else LEFT)


static func hand_name(choice: int, seat := 0) -> String:
	return "Left-handed" if left(choice, seat) else "Right-handed"


static func cycle(pair: Pair, amount: int) -> Pair:
	return posmod(pair + amount, LINEUPS.size()) as Pair


static func classic_model(pair: Pair, seat: int) -> int:
	match pair:
		Pair.MEN:
			return 0 if seat % 2 == 0 else 3
		Pair.WOMEN:
			return 2 if seat % 2 == 0 else 1
	return -1
