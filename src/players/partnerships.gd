extends RefCounted

const World := preload("res://src/players/international.gd")
const Profile := preload("res://src/players/player_profile.gd")
const GROUPS := preload("res://data/players/partnerships.gd").GROUPS
const DIVISIONS := ["Men’s doubles", "Women’s doubles", "Mixed doubles"]
const ROLES := ["All-rounder", "Rear court", "Defense", "Front court", "Counter"]
const SIZE := 64
# Tour choices identify both a pair and the controlled member. XOR 1 swaps members.
const BASE := 20000
const MIXED := 2
static var specialists: Array[Profile] = _generate()


static func _generate() -> Array[Profile]:
	var result: Array[Profile] = []
	for group: Array in GROUPS:
		for i in 4:
			var p := World.build_profile(2 * World.SIZE + result.size())
			p.title = group[i + 1]
			p.association = group[0]
			p.country = World.COUNTRIES[p.association][0]
			p.woman = i >= 2
			result.append(p)
	return result


static func valid(id: int) -> bool:
	return id >= BASE and id < BASE + DIVISIONS.size() * SIZE * 2


static func choice(event: int, team: int, member := 0) -> int:
	return BASE + 2 * (event * SIZE + team) + member


static func division(id: int) -> int:
	@warning_ignore("integer_division")
	return (id - BASE) / (SIZE * 2)


static func number(id: int) -> int:
	return ((id - BASE) >> 1) % SIZE


static func player(id: int) -> Profile:
	var team := number(id)
	var seat := id & 1
	var event := division(id)
	# Mixed partners share their profiles with the same-country doubles teams.
	var slot := (team + seat) % 2 + 2 * seat if event == MIXED else event * 2 + seat
	return specialists[team * 4 + slot]


static func chemistry(id: int) -> int:
	var a := player(id)
	var b := player(id ^ 1)
	var balance := mini(15, absi(a.front_score() - b.front_score()) >> 1)
	var experience := mini(12, a.age + b.age - 36)
	return mini(100, 60 + balance + experience + (10 if a.style != b.style else 0))


static func strength(id: int) -> int:
	return player(id).overall() + player(id ^ 1).overall() + roundi(chemistry(id) * 0.25)


static func label(id: int) -> String:
	return player(id).title + " / " + player(id ^ 1).title


static func rivals(id: int, season: int, seed_value: int, count := 7) -> Array[int]:
	var pool: Array[int] = []
	for i in SIZE:
		if i != number(id):
			pool.append(choice(division(id), i))
	return World.draw_field(id, season, seed_value, pool, strength, count)
