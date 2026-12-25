extends RefCounted

## Seeded knockouts. The prior season points, seed and the
## player's results are persisted. Replay rebuilds every draw and standing.
const Roster := preload("res://src/players/roster.gd")
const Teams := preload("res://src/players/partnerships.gd")
const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Store := preload("res://src/progression/tour_store.gd")
const Model := preload("res://src/progression/tour_match.gd")
const Circuit := preload("res://src/progression/circuit.gd")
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


var circuit: Circuit
var event_count: int:
	get:
		return Circuit.EVENTS.size() if circuit else EVENTS.size()
var eligible: bool:
	get:
		return not complete and _draw.back().has(HUMAN)
var race_rank: int:
	get:
		return circuit.race_order.find(HUMAN) + 1 if circuit else rank
var athlete := Roster.World.choice(0)
var can_choose: bool:
	get:
		return _results.is_empty()

var season: int
var event_index: int
var event_name: String:
	get:
		return event_title(event_index)
var round_name: String:
	get:
		return "Season complete" if complete else _rounds()[_draw.size() - 1]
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

var expanded: bool:
	get:
		return _field.size() >= Model.SIZE
var archive: Array = []
var finishes: Array[String] = []
var champions: Array[String] = []
var opponents: Array[int] = []
var previous_draws: Array[PackedStringArray] = []
var _marks: Array = []
var _past_rounds: Array = []
var _past_scores: Array = []
var _legacy := false
var _scores: Array[PackedStringArray] = []
var _field: Array[int] = []
var _seed: int
var _results: String
var _points: Array[int] = []
var _draw: Array[Array] = []
var _rng := RandomNumberGenerator.new()
var _store: Store


func _init(seed_value := 27, save_path := "", format_version := Store.VERSION) -> void:
	if format_version >= 8:
		circuit = Circuit.new()
	_store = Store.new(save_path)
	_start(seed_value & 0x7fffffff, 1)


func restore() -> Error:
	var status := _store.read()
	if status != OK:
		return status
	circuit = Circuit.new(_store.baseline) if _store.version >= 8 else null
	archive = _store.archive.duplicate(true)
	_marks = _store.scores.duplicate()
	_legacy = _store.version < 6 and not _store.results.is_empty()
	athlete = _store.athlete
	if _store.results.is_empty():
		athlete = _season_player()
	_start(_store.seed_value, _store.season)
	for result in _store.results:
		if result == "S":
			_skip()
		elif eligible:
			_advance(result == "W")
		else:
			_settle()
			return ERR_FILE_CORRUPT
	_settle()
	return OK


## Classic IDs only survive while replaying a saved eight-entry season.
func _season_player() -> int:
	if Roster.valid(athlete):
		return Roster.World.choice(Roster.World.SIZE if Roster.player(athlete).woman else 0)
	return athlete


func select_player(id: int) -> bool:
	if not can_choose or not (Roster.World.valid(id) or Teams.valid(id)):
		return false
	athlete = id
	_start(_seed, season)
	return true


func _set_field() -> void:
	_field.clear()
	var count := 7 if _legacy else Model.SIZE - 1
	if circuit:
		count = 63 if Teams.valid(athlete) else 127
	if Teams.valid(athlete):
		_field = Teams.rivals(athlete, season, _seed, count)
	elif Roster.World.valid(athlete):
		_field = Roster.World.rivals(athlete, season, _seed, count)


func _rounds() -> Array:
	if circuit:
		return Model.ROUNDS.slice(6 - Circuit.rounds(event_index))
	return Model.ROUNDS if expanded else ROUNDS


func _labels() -> Array:
	if circuit:
		return Model.LABELS.slice(6 - Circuit.rounds(event_index))
	return Model.LABELS if expanded else LABELS


func _entry(slot: int) -> int:
	if not _field.is_empty():
		return _field[slot]
	return NAMES.size() if slot == Roster.identity(athlete) and slot != HUMAN else slot


func _name(slot: int) -> String:
	if slot == Circuit.BYE:
		return "Bye"
	if Teams.valid(athlete):
		return ("You " if slot == HUMAN else "") + Teams.label(_entry(slot))
	var p := Roster.player(_entry(slot))
	var title := "You" if slot == HUMAN else p.title
	return title if _field.is_empty() else title + " · " + p.association


func next_match() -> Fixture:
	if not eligible:
		return null
	var field: Array = _draw.back()
	var rival: int = field[field.find(HUMAN) ^ 1]
	var fixture := Fixture.new()
	fixture.athlete_id = _entry(rival)
	fixture.opponent = _name(rival)
	fixture.style = Roster.player(fixture.athlete_id).style
	if expanded:
		var strength := Model.rating(fixture.athlete_id)
		fixture.difficulty = (
			Tactics.Difficulty.EASY
			if strength < 70
			else (Tactics.Difficulty.HARD if strength >= 83 else Tactics.Difficulty.NORMAL)
		)
	else:
		fixture.difficulty = TIERS[rival]
	var season_final := event_index == event_count - 1 and field.size() == 2
	fixture.mode = Board.Format.FIFTEEN if season_final else Board.Format.QUICK
	fixture.seed_value = _event_seed() + _draw.size() - 1
	return fixture


## Winner is the completed scoreboard's winner (0 for You, 1 for CPU).
## The match seed also identifies this fixture, so duplicate awards fail.
func record_result(seed_value: int, winner: int, mark := "") -> Error:
	if not eligible or winner not in [0, 1] or seed_value != next_match().seed_value:
		return ERR_INVALID_PARAMETER
	var won := winner == HUMAN
	var marks := _marks.duplicate()
	marks.resize(_results.length())
	for i in marks.size():
		if marks[i] == null:
			marks[i] = ""
	marks.append(mark)
	var status := _store.write(
		_seed,
		season,
		_results + ("W" if won else "L"),
		athlete,
		_legacy,
		archive,
		marks,
		circuit.previous if circuit else null
	)
	if status == OK:
		_marks = marks
		_advance(won)
		_settle()
	return status


func next_season() -> Error:
	if not complete or season >= Store.MAX_SEASON:
		return ERR_UNAVAILABLE
	var selected := _season_player()
	var history := archive.duplicate()
	history.append(summary())
	var carry: Array = circuit.current if circuit else []
	var status := _store.write(_seed, season + 1, "", selected, false, history, [], carry)
	if status == OK:
		circuit = Circuit.new(carry)
		archive = history
		_marks = []
		_legacy = false
		athlete = selected
		_start(_seed, season + 1)
	return status


func bracket_lines() -> PackedStringArray:
	var lines := PackedStringArray()
	for stage in _rounds().size():
		var label: String = _labels()[stage]
		for pair in _draw[0].size() >> (stage + 1):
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
				var score := _scores[stage][pair]
				if not score.is_empty():
					lines.append(
						"%s   %s   %s   %s" % [label, _name(champion), score, _name(loser)]
					)
				else:
					lines.append("%s   %s beat %s" % [label, _name(champion), _name(loser)])
	return lines


func round_lines(event: int, stage: int) -> PackedStringArray:
	var lines := bracket_lines() if event == event_index else previous_draws[event]
	var size := 1 << round_count(event)
	var count := size >> (stage + 1)
	var start := size - 2 * count
	return lines.slice(start, start + count)


func current_stage() -> int:
	return mini(_draw.size() - 1, _rounds().size() - 1)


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
	finishes.clear()
	champions.clear()
	opponents.clear()
	previous_draws.clear()
	_past_rounds.clear()
	_past_scores.clear()
	_set_field()
	_points.resize(_field.size() if expanded else NAMES.size())
	_points.fill(0)
	if circuit:
		circuit.reset(_points)
	_open_draw()


func _ranking() -> Array[int]:
	var order: Array[int] = []
	order.assign(range(_points.size()))
	order.sort_custom(
		func(a: int, b: int) -> bool:
			return a > b if _points[a] == _points[b] else _points[a] > _points[b]
	)
	return order


func _event_seed() -> int:
	return _seed + ((season - 1) * event_count + event_index) * (6 if circuit else _rounds().size())


func _open_draw(skip := false) -> void:
	_rng.seed = _event_seed()
	var field := _ranking()
	if circuit:
		field = circuit.entries(_field, field, event_index, _rng, skip)
	var size := field.size()
	_scores.clear()
	var seeds := field.slice(0, 8 if expanded else 2)
	field = field.slice(seeds.size())
	for i in range(field.size() - 1, 0, -1):
		var j := _rng.randi_range(0, i)
		var old := field[i]
		field[i] = field[j]
		field[j] = old
	# The opener pairs the newcomer with a local rival. At every event
	# the two current top seeds can only meet in the final.
	if expanded:
		var entrants: Array[int] = []
		entrants.resize(size)
		var positions: Array[int] = []
		for location: int in Model.SEEDS:
			positions.append(floori(float(location) * size / Model.SIZE))
		for pos in size:
			var index := positions.find(pos)
			entrants[pos] = seeds[index] if index >= 0 else field.pop_back()
		_draw.clear()
		_draw.append(entrants)
		return
	if event_index == 0:
		var local := _rng.randi_range(1, 2)
		field.erase(HUMAN)
		field.erase(local)
		field.insert(1, HUMAN)
		field.insert(2, local)
	field.push_front(seeds[0])
	field.append(seeds[1])
	_draw.clear()
	_draw.append(field)


## Refresh standings partway through an event. Completed events recount
## themselves, so replaying a save avoids a full recount for every round.
func _settle() -> void:
	if circuit and not complete and _draw.size() > 1:
		circuit.recount(_points, event_index)


func _advance(won: bool) -> void:
	var fixture := next_match()
	var stage := _draw.size() - 1
	opponents.append(fixture.athlete_id)
	_results += "W" if won else "L"
	if won:
		wins += 1
	else:
		losses += 1
	_resolve_round(won)
	if won and stage < _rounds().size() - 1:
		last_result = "Beat %s" % fixture.opponent
		return

	_finish_event(won, fixture.opponent, stage)


func _finish_event(won: bool, rival: String, stage: int, absent := "") -> void:
	while _draw.back().size() > 1:
		_resolve_round(false)
	if circuit:
		circuit.recount(_points, event_index)
	champions.append(_name(_draw.back()[0]))
	finishes.append(
		(
			absent
			if not absent.is_empty()
			else (
				"Champion"
				if won
				else ("Runner-up" if stage == _rounds().size() - 1 else _rounds()[stage])
			)
		)
	)
	if absent:
		last_result = event_name + " · " + absent
	elif won:
		titles += 1
		last_result = "Won the %s" % event_name
	else:
		last_result = "%s %s loss to %s" % [event_name, _labels()[stage], rival]
	if event_index == event_count - 1:
		complete = true
	else:
		previous_draws.append(bracket_lines())
		_past_rounds.append(_draw.duplicate(true))
		_past_scores.append(_scores.duplicate(true))
		event_index += 1
		_open_draw()


func _resolve_round(won: bool) -> void:
	var field: Array = _draw.back()
	var survivors: Array[int] = []
	var scores := PackedStringArray()
	for i in range(0, field.size(), 2):
		var a: int = field[i]
		var b: int = field[i + 1]
		var winner: int
		var score := ""
		if Circuit.BYE in [a, b]:
			winner = maxi(a, b)
			score = "Walkover"
		elif HUMAN in [a, b]:
			winner = HUMAN if won else (b if a == HUMAN else a)
			if _results.length() <= _marks.size():
				score = _marks[_results.length() - 1]
		elif expanded:
			var final := event_index == event_count - 1 and field.size() == 2
			var board := Model.simulate(
				_entry(a), _entry(b), Board.Format.FIFTEEN if final else Board.Format.QUICK, _rng
			)
			winner = a if board.winner == 0 else b
			score = Model.scoreline(board)
		else:
			# A one-tier advantage raises a rival's chance from 50% to 64%.
			var chance: float = 0.5 + 0.14 * (TIERS[a] - TIERS[b])
			if Teams.valid(athlete):
				chance += (Teams.chemistry(_entry(a)) - Teams.chemistry(_entry(b))) * 0.002
			winner = a if _rng.randf() < chance else b
		scores.append(score)
		if not circuit:
			_points[winner] += (Model.POINTS if expanded else POINTS)[_draw.size() - 1]
		survivors.append(winner)
	if circuit:
		circuit.finish_round(event_index, field, survivors, _rounds().size() - _draw.size())
	_scores.append(scores)
	_draw.append(survivors)


func create(id: int) -> Error:
	if not (Roster.World.valid(id) or Teams.valid(id)):
		return ERR_INVALID_PARAMETER
	var status := _store.write(_seed, 1, "", id, false, [], [], [])
	if status == OK:
		athlete = id
		circuit = Circuit.new()
		_legacy = false
		archive = []
		_marks = []
		_start(_seed, 1)
	return status


func erase() -> Error:
	return _store.erase()


func summary() -> Dictionary:
	return {
		"season": season,
		"rank": rank,
		"points": points,
		"wins": wins,
		"losses": losses,
		"titles": titles,
		"finishes": finishes.duplicate(),
		"opponents": opponents.duplicate(),
		"results": _results.replace("S", "")
	}


func ranked_ids(race := false) -> Array[int]:
	var ids: Array[int] = []
	for slot in circuit.race_order if race and circuit else _ranking():
		ids.append(athlete if slot == HUMAN else _entry(slot))
	return ids


func ranked_points(race := false) -> Array[int]:
	var list: Array[int] = []
	for slot in circuit.race_order if race and circuit else _ranking():
		list.append(circuit.race[slot] if race and circuit else _points[slot])
	return list


func match_info(event: int, stage: int, index: int) -> Dictionary:
	var rounds: Array = _draw if event == event_index else _past_rounds[event]
	var marks: Array = _scores if event == event_index else _past_scores[event]
	var ids: Array[int] = []
	var result := "Upcoming"
	if stage < rounds.size():
		var slots: Array = rounds[stage]
		for slot: int in [slots[index * 2], slots[index * 2 + 1]]:
			ids.append(-1 if slot == Circuit.BYE else (athlete if slot == HUMAN else _entry(slot)))
		if stage < marks.size():
			if rounds[stage + 1][index] != slots[index * 2]:
				ids.reverse()
			result = marks[stage][index]
			if result.is_empty():
				result = "Winner listed first"
	return {"ids": ids, "score": result}


func path_position(event: int, stage: int) -> int:
	var rounds: Array = _draw if event == event_index else _past_rounds[event]
	return maxi(0, rounds[0].find(HUMAN)) >> (stage + 1)


func event_title(index: int) -> String:
	return Circuit.EVENTS[index][2] if circuit else EVENTS[index]


func round_count(index: int) -> int:
	return Circuit.rounds(index) if circuit else _rounds().size()


func skip_event() -> Error:
	if not circuit or complete or current_stage() != 0:
		return ERR_UNAVAILABLE
	var status := _store.write(
		_seed, season, _results + "S", athlete, false, archive, _marks, circuit.previous
	)
	if status == OK:
		_skip()
	return status


func _skip() -> void:
	var entered := eligible
	_results += "S"
	if entered:
		_open_draw(true)
	_finish_event(false, "", 0, "Skipped" if entered else "Not qualified")
