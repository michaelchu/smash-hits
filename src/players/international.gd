extends RefCounted

const Profile := preload("res://src/players/player_profile.gd")
const COUNTRIES := preload("res://data/players/international.gd").COUNTRIES
const SIZE := 128
# Keep network IDs in one byte and reserve the low six bits for hand overrides.
const BASE := 256
const STRIDE := 64
const S := Profile.Stat
const SPECIALTIES := [
	[], [S.POWER, S.JUMP], [S.DEFENSE, S.STAMINA], [S.NET, S.ACCURACY], [S.AGILITY, S.SPEED]
]
const SKINS := ["88432d", "b96143", "ea9761", "ffb987", "c98458"]
const HAIR := ["282036", "241827", "583323", "342327"]

static var players: Array[Profile] = _generate()


static func valid(id: int) -> bool:
	return id >= BASE and id < BASE + 2 * SIZE * STRIDE and id % STRIDE == 0


static func index(id: int) -> int:
	@warning_ignore("integer_division")
	return (id - BASE) / STRIDE


static func choice(i: int) -> int:
	return BASE + i * STRIDE


static func _generate() -> Array[Profile]:
	var result: Array[Profile] = []
	for division in 2:
		for code: String in COUNTRIES:
			var group: Array = COUNTRIES[code]
			for full_name: String in group[division + 1]:
				var p := build_profile(result.size())
				p.title = full_name
				p.association = code
				p.country = group[0]
				p.woman = division == 1
				result.append(p)
	return result


static func build_profile(i: int) -> Profile:
	var rng := RandomNumberGenerator.new()
	rng.seed = 71023 + i * 104729
	var p := Profile.new()
	p.age = rng.randi_range(18, 34)
	p.left = rng.randf() < 0.15
	p.style = rng.randi_range(0, SPECIALTIES.size() - 1)
	var base := rng.randi_range(60, 89)
	for stat in p.ratings.size():
		var bonus := 9 if stat in SPECIALTIES[p.style] else 0
		p.ratings[stat] = clampi(base + rng.randi_range(-9, 9) + bonus, 1, 100)
	p.potential = mini(100, p.overall() + rng.randi_range(0, maxi(1, 36 - p.age)))
	p.skin = Color(SKINS[rng.randi_range(0, SKINS.size() - 1)])
	p.hair = Color(HAIR[rng.randi_range(0, HAIR.size() - 1)])
	return p


# Rotate through the other 127 players, then give the stronger entrants higher seeds.
static func rivals(id: int, season: int, seed_value: int, count := 7) -> Array[int]:
	var start := SIZE if players[index(id)].woman else 0
	var pool: Array[int] = []
	for i in SIZE:
		var other := choice(start + i)
		if other != id:
			pool.append(other)
	return draw_field(
		id,
		season,
		seed_value,
		pool,
		func(entry: int) -> int: return players[index(entry)].overall(),
		count
	)


static func draw_field(
	id: int, season: int, seed_value: int, pool: Array[int], strength: Callable, count: int
) -> Array[int]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap := pool[i]
		pool[i] = pool[j]
		pool[j] = swap
	var field: Array[int] = []
	for i in count:
		field.append(pool[((season - 1) * count + i) % pool.size()])
	field.sort_custom(
		func(a: int, b: int) -> bool:
			var diff: int = strength.call(a) - strength.call(b)
			return a < b if diff == 0 else diff < 0
	)
	field.push_front(id)
	return field
