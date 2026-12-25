extends RefCounted

const Schedule := preload("res://data/players/calendar.gd")
const Roster := preload("res://src/players/roster.gd")
const EVENTS := Schedule.EVENTS
const FINAL := 17
const BEST := 10
const BYE := -1

var previous: Array = []
var current: Array = []
var race: Array[int] = []
var race_order: Array[int] = []
var qualifiers: Array[int] = []


static func rounds(event: int) -> int:
	return EVENTS[event][5]


static func award(event: int, remaining: int) -> int:
	return roundi(EVENTS[event][4] * Schedule.SHARES[remaining] / 100.0)


static func description(event: int) -> String:
	var e: Array = EVENTS[event]
	return "Week %d  ·  %s  ·  %s  ·  %d pts" % [e[0], e[1], e[3], e[4]]


func _init(baseline: Array = []) -> void:
	previous = baseline


func reset(world: Array[int]) -> void:
	current.clear()
	qualifiers.clear()
	race.resize(world.size())
	race.fill(0)
	race_order.assign(range(world.size() - 1, -1, -1))
	for event in EVENTS.size():
		var marks: Array[int] = []
		marks.resize(world.size())
		marks.fill(0)
		current.append(marks)
	recount(world, -1)


# The old edition expires when its replacement starts scoring, exactly 52 weeks later.
func recount(world: Array[int], event: int) -> void:
	for slot in world.size():
		var results: Array[int] = []
		var total := 0
		for i in EVENTS.size():
			var value: int = current[i][slot]
			if i < FINAL:
				total += value
			if i > event and not previous.is_empty():
				value = int(previous[i][slot])
			if value:
				results.append(value)
		results.sort()
		world[slot] = 0
		for i in mini(BEST, results.size()):
			world[slot] += results[-1 - i]
		race[slot] = total
	race_order.sort_custom(
		func(a: int, b: int) -> bool: return a > b if race[a] == race[b] else race[a] > race[b]
	)


## Record awards only. Call recount() before reading ranks or points.
func finish_round(event: int, players: Array, winners: Array[int], remaining: int) -> void:
	for slot: int in players:
		if slot != BYE:
			current[event][slot] = award(event, remaining + 1)
	for slot in winners:
		current[event][slot] = award(event, remaining)


func entries(
	field: Array[int], order: Array[int], event: int, rng: RandomNumberGenerator, skip := false
) -> Array[int]:
	var size := 1 << rounds(event)
	var pool := order.duplicate()
	if event == FINAL:
		pool.clear()
		var counts: Dictionary = {}
		for slot in race_order:
			var code := Roster.player(field[slot]).association
			if counts.get(code, 0) < 2:
				counts[code] = counts.get(code, 0) + 1
				pool.append(slot)
		qualifiers = pool.slice(0, size)
	elif EVENTS[event][6]:
		# Open events guarantee a place for the career entry. Seed entrants by world rank.
		pool.erase(0)
		for i in range(pool.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var other: int = pool[i]
			pool[i] = pool[j]
			pool[j] = other
		pool = pool.slice(0, size if skip else size - 1)
		if not skip:
			pool.append(0)
		pool.sort_custom(func(a: int, b: int) -> bool: return order.find(a) < order.find(b))
	if skip:
		pool.erase(0)
	if pool.size() < size:
		pool.append(BYE)
	return pool.slice(0, size)


static func valid_baseline(rows: Variant, size: int) -> bool:
	if not rows is Array or (not rows.is_empty() and rows.size() != EVENTS.size()):
		return false
	for row: Variant in rows:
		if not row is Array or row.size() != size:
			return false
		for value: Variant in row:
			if (
				not (value is int or value is float)
				or value < 0
				or value > 15000
				or floor(value) != value
			):
				return false
	return true
