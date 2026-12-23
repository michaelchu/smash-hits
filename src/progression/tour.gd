extends RefCounted

## One season of three eight-player singles knockouts. Only the seed and the
## player's results are persisted. Replay rebuilds every draw and standing.
const Roster := preload("res://src/players/roster.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Store := preload("res://src/progression/tour_store.gd")
const SAVE_PATH := "user://tour.json"
const EVENTS := ["Harbor Open", "Orchard Cup", "Summit Masters"]
const ROUNDS := ["Quarterfinal", "Semifinal", "Final"]
const LABELS := ["QF", "SF", "F"]
const POINTS := [10, 20, 40]
const HUMAN := 0

# Player IDs double as preseason seed order, strongest last. This breaks
# points ties during a season without using a random sort comparator.
const NAMES := [
	"You", "Rin Vale", "Teo Park", "Jae Sol", "Ali Neri", "Kit Hale", "Noa Idris", "Eli Sato"
]
const STYLES := [
	Tactics.Style.ALL_ROUNDER,
	Tactics.Style.DEFENDER,
	Tactics.Style.ALL_ROUNDER,
	Tactics.Style.TECHNICIAN,
	Tactics.Style.ATTACKER,
	Tactics.Style.COUNTERATTACKER,
	Tactics.Style.TECHNICIAN,
	Tactics.Style.ATTACKER,
]
const TIERS := [
	Tactics.Difficulty.EASY,
	Tactics.Difficulty.EASY,
	Tactics.Difficulty.EASY,
	Tactics.Difficulty.NORMAL,
	Tactics.Difficulty.NORMAL,
	Tactics.Difficulty.NORMAL,
	Tactics.Difficulty.HARD,
	Tactics.Difficulty.HARD,
]


class Fixture:
	var athlete_id: int
	var opponent: String
	var style: int
	var difficulty: int
	var mode: Board.Format
	var seed_value: int


var athlete := 0
var can_choose: bool:
	get:
		return _results.is_empty()

var season: int
var event_index: int
var event_name: String:
	get:
		return EVENTS[event_index]
var round_name: String:
	get:
		return "Season complete" if complete else ROUNDS[_draw.size() - 1]
var complete: bool
var rank: int:
	get:
		return _ranking().find(HUMAN) + 1
var points: int:
	get:
		return _points[HUMAN]
var wins: int
var losses: int
var titles: int
var last_result: String

var _seed: int
var _results: String
var _points: Array[int] = []
var _draw: Array[Array] = []
var _rng := RandomNumberGenerator.new()
var _store: Store


func _init(seed_value := 27, save_path := "") -> void:
	_store = Store.new(save_path)
	_start(seed_value & 0x7fffffff, 1)


func restore() -> Error:
	var status := _store.read()
	if status != OK:
		return status
	athlete = _store.athlete
	_start(_store.seed_value, _store.season)
	for result in _store.results:
		_advance(result == "W")
	return OK


## Keep bracket IDs and seeds stable. The reserve fills the selected
## athlete's old slot so the same person never enters twice.
func select_player(id: int) -> bool:
	if not can_choose or not Roster.valid(id):
		return false
	athlete = id
	return true


func _entry(slot: int) -> int:
	return NAMES.size() if slot == Roster.identity(athlete) and slot != HUMAN else slot


func _name(slot: int) -> String:
	return "You" if slot == HUMAN else Roster.player(_entry(slot)).title


func next_match() -> Fixture:
	if complete:
		return null
	var field: Array = _draw.back()
	var rival: int = field[field.find(HUMAN) ^ 1]
	var fixture := Fixture.new()
	fixture.athlete_id = _entry(rival)
	fixture.opponent = _name(rival)
	fixture.style = Roster.player(fixture.athlete_id).style
	fixture.difficulty = TIERS[rival]
	var season_final := event_index == EVENTS.size() - 1 and field.size() == 2
	fixture.mode = Board.Format.FIFTEEN if season_final else Board.Format.QUICK
	fixture.seed_value = _event_seed() + _draw.size() - 1
	return fixture


## Winner is the completed scoreboard's winner (0 for You, 1 for CPU).
## The match seed also identifies this fixture, so duplicate awards fail.
func record_result(seed_value: int, winner: int) -> Error:
	if complete or winner not in [0, 1] or seed_value != next_match().seed_value:
		return ERR_INVALID_PARAMETER
	var won := winner == HUMAN
	var status := _store.write(_seed, season, _results + ("W" if won else "L"), athlete)
	if status == OK:
		_advance(won)
	return status


func next_season() -> Error:
	if not complete or season >= Store.MAX_SEASON:
		return ERR_UNAVAILABLE
	var status := _store.write(_seed, season + 1, "", athlete)
	if status == OK:
		_start(_seed, season + 1)
	return status


func bracket_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for stage in ROUNDS.size():
		var label: String = LABELS[stage]
		for pair in 4 >> stage:
			if stage >= _draw.size():
				lines.append("%s   TBD vs TBD" % label)
				continue
			var first: int = _draw[stage][pair * 2]
			var second: int = _draw[stage][pair * 2 + 1]
			if stage == _draw.size() - 1:
				lines.append("%s   %s vs %s" % [label, _name(first), _name(second)])
			else:
				var champion: int = _draw[stage + 1][pair]
				var loser := second if champion == first else first
				lines.append("%s   %s beat %s" % [label, _name(champion), _name(loser)])
	return lines


func standings() -> PackedStringArray:
	var lines := PackedStringArray()
	for player in _ranking():
		lines.append("%d   %s   %d pts" % [lines.size() + 1, _name(player), _points[player]])
	return lines


func _start(seed_value: int, number: int) -> void:
	_seed = seed_value
	season = number
	event_index = 0
	complete = false
	wins = 0
	losses = 0
	titles = 0
	last_result = ""
	_results = ""
	_points.resize(NAMES.size())
	_points.fill(0)
	_open_draw()


func _ranking() -> Array[int]:
	var order: Array[int] = []
	order.assign(range(NAMES.size()))
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return a > b if _points[a] == _points[b] else _points[a] > _points[b]
	)
	return order


func _event_seed() -> int:
	return _seed + ((season - 1) * EVENTS.size() + event_index) * ROUNDS.size()


func _open_draw() -> void:
	_rng.seed = _event_seed()
	var field := _ranking()
	var first: int = field.pop_front()
	var second: int = field.pop_front()
	for i in range(field.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var old := field[i]
		field[i] = field[j]
		field[j] = old
	# The opener pairs the newcomer with a local rival. At every event
	# the two current top seeds can only meet in the final.
	if event_index == 0:
		var local := _rng.randi_range(1, 2)
		field.erase(HUMAN)
		field.erase(local)
		field.insert(1, HUMAN)
		field.insert(2, local)
	field.push_front(first)
	field.append(second)
	_draw.clear()
	_draw.append(field)


func _advance(won: bool) -> void:
	var fixture := next_match()
	var stage := _draw.size() - 1
	_results += "W" if won else "L"
	if won:
		wins += 1
	else:
		losses += 1
	_resolve_round(won)
	if won and stage < ROUNDS.size() - 1:
		last_result = "Beat %s" % fixture.opponent
		return

	# Once eliminated, finish the remaining CPU rounds before reseeding.
	while _draw.back().size() > 1:
		_resolve_round(false)
	if won:
		titles += 1
		last_result = "Won the %s" % event_name
	else:
		last_result = "%s %s loss to %s" % [event_name, LABELS[stage], fixture.opponent]
	if event_index == EVENTS.size() - 1:
		complete = true
	else:
		event_index += 1
		_open_draw()


func _resolve_round(won: bool) -> void:
	var field: Array = _draw.back()
	var survivors: Array[int] = []
	for i in range(0, field.size(), 2):
		var a: int = field[i]
		var b: int = field[i + 1]
		var winner: int
		if HUMAN in [a, b]:
			winner = HUMAN if won else (b if a == HUMAN else a)
		else:
			# A one-tier advantage raises a rival's chance from 50% to 64%.
			var chance: float = 0.5 + 0.14 * (TIERS[a] - TIERS[b])
			winner = a if _rng.randf() < chance else b
		_points[winner] += POINTS[_draw.size() - 1]
		survivors.append(winner)
	_draw.append(survivors)
