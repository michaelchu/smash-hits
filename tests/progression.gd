extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Tour := preload("res://src/progression/tour.gd")


func run(check: Callable, _root: Window) -> bool:
	_draw(check)
	_large_draws(check)
	_circuit(check)
	for route in 343:
		check.call(
			_play_season(route), "Knockout route %d advances, eliminates and awards once" % route
		)

	# Every persistence test gets an isolated, automatically removed directory.
	var sandbox := DirAccess.create_temp("smashhits-tour")
	if sandbox == null:
		return false
	var directory := sandbox.get_current_dir()
	_resume(check, directory.path_join("resume.json"))
	_stale(check, directory.path_join("stale.json"))
	_corrupt(check, directory.path_join("corrupt.json"))
	_retry(check, directory.path_join("missing"))
	check.call(sandbox.get_files().size() == 3, "No leftover temporary saves")
	return true


func _draw(check: Callable) -> void:
	var tour := Tour.new(27, "", 7)
	var opener := tour.next_match()
	check.call(
		tour.rank == 64 and tour.points == 0 and tour.expanded,
		"New seasons start with international singles"
	)
	check.call(
		(
			tour.bracket_lines() == Tour.new(27, "", 7).bracket_lines()
			and tour.bracket_lines() != Tour.new(71, "", 7).bracket_lines()
		),
		"A seed reproduces the draw"
	)
	check.call(
		tour.bracket_lines().size() == 63 and tour.standings().size() == 64,
		"Display the entire draw and ranking"
	)
	check.call(
		(
			tour.next_season() != OK
			and tour.record_result(opener.seed_value, -1) != OK
			and tour.record_result(opener.seed_value, 2) != OK
		),
		"Reject unfinished and invalid winners"
	)
	var rival := opener.opponent
	opener.opponent = "Changed"
	check.call(tour.next_match().opponent == rival, "The menu receives a fixture snapshot")
	var draw := tour.round_lines(0, 0)
	var match_index := 0
	while not draw[match_index].contains("You"):
		match_index += 1
	tour.record_result(opener.seed_value, 0)
	var next := tour.next_match()
	check.call(
		(
			draw[match_index ^ 1].contains(next.opponent)
			and tour.round_lines(0, 1)[match_index >> 1].contains("You")
		),
		"Adjacent winner advances"
	)
	check.call(
		tour.record_result(opener.seed_value, 0) != OK and tour.wins == 1 and tour.points == 2,
		"A duplicate result cannot award a second round"
	)


# Each base-seven digit is one event's number of victories (0–6). This covers
# every possible path through the three draws, with different initial seeds.
func _play_season(route: int) -> bool:
	var tour := Tour.new(route, "", 7)
	var wins := 0
	var titles := 0
	var points := 0
	var seeds := {}
	for event in 3:
		var victories := floori(route / pow(7, event)) % 7
		var rivals := {}
		for stage in mini(victories + 1, 6):
			var fixture := tour.next_match()
			if (
				fixture == null
				or tour.event_index != event
				or tour.round_name != Tour.Model.ROUNDS[stage]
			):
				return false
			if rivals.has(fixture.opponent) or seeds.has(fixture.seed_value):
				return false
			var expected := (
				Board.Format.FIFTEEN if event == 2 and stage == 5 else Board.Format.QUICK
			)
			if fixture.mode != expected:
				return false
			rivals[fixture.opponent] = true
			seeds[fixture.seed_value] = true
			if tour.record_result(fixture.seed_value, int(stage == victories)) != OK:
				return false
		wins += victories
		titles += int(victories == 6)
		points += [0, 2, 6, 12, 22, 42, 82][victories]
		if (
			tour.wins != wins
			or tour.losses != event + 1 - titles
			or tour.titles != titles
			or tour.points != points
			or not tour.standings()[tour.rank - 1].contains("You")
		):
			return false
	return (
		tour.complete
		and tour.next_match() == null
		and tour.record_result(0, 0) != OK
		and not tour.bracket_lines()[62].contains("TBD")
		and (titles != 3 or tour.rank == 1)
	)


func _snapshot(tour: Tour) -> Array:
	var view := [
		tour.season,
		tour.event_index,
		tour.event_name,
		tour.round_name,
		tour.complete,
		tour.rank,
		tour.points,
		tour.wins,
		tour.losses,
		tour.titles,
		tour.last_result,
		tour.bracket_lines(),
		tour.standings()
	]
	var fixture := tour.next_match()
	if fixture:
		view.append_array(
			[fixture.opponent, fixture.style, fixture.difficulty, fixture.mode, fixture.seed_value]
		)
	return view


func _resume(check: Callable, path: String) -> void:
	var tour := Tour.new(49, path, 7)
	check.call(
		tour.restore() == ERR_FILE_NOT_FOUND and not FileAccess.file_exists(path),
		"Starting a new tour does not create a save"
	)
	for side: int in [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]:
		var current := tour.next_match()
		check.call(
			tour.record_result(current.seed_value, side) == OK, "Persist result before advancing"
		)
		var restored := Tour.new(4, path)
		check.call(
			restored.restore() == OK and _snapshot(tour) == _snapshot(restored),
			"Reload reproduces draw, standings and next fixture after %s" % current.opponent
		)
		tour = restored
	check.call(
		tour.complete and tour.titles == 2 and tour.next_season() == OK,
		"Finish a season after a semifinal elimination and two titles"
	)
	var next := Tour.new(7, path)
	check.call(
		(
			next.restore() == OK
			and _snapshot(next) == _snapshot(tour)
			and next.season == 2
			and next.points == 0
			and next.next_match().seed_value != 49
		),
		"Season two starts with fresh draws and survives reopening"
	)
	# A fixed version-one save catches accidental changes to replay semantics.
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version":1,"seed":27,"season":1,"results":"WWWWWWWW"}')
	file.close()
	check.call(
		(
			next.restore() == OK
			and next.event_name == "Summit Masters"
			and next.next_match().opponent == "Kit Hale"
			and next.next_match().seed_value == 35
			and next.next_match().style == Tactics.Style.COUNTERATTACKER
			and next.points == 170
		),
		"Version one reopens at the same season final"
	)
	check.call(
		(
			next.record_result(35, 0) == OK
			and next.next_season() == OK
			and next.expanded
			and next.restore() == OK
			and next.expanded
		),
		"Original career upgrades after its last final"
	)


func _retry(check: Callable, directory: String) -> void:
	var tour := Tour.new(27, directory.path_join("retry.json"))
	var before := _snapshot(tour)
	check.call(
		tour.record_result(27, 0) != OK and before == _snapshot(tour),
		"A failed save does not advance in memory"
	)
	check.call(
		(
			DirAccess.make_dir_absolute(directory) == OK
			and tour.record_result(27, 0) == OK
			and tour.wins == 1
		),
		"Retry the same fixture once"
	)


func _stale(check: Callable, path: String) -> void:
	var store := Tour.Store.new(path)
	for args: Array in [[-1, 1, ""], [27, 0, ""], [27, 1, "LLLL"], [27, 1, "X"]]:
		check.call(
			(
				store.write(args[0], args[1], args[2]) == ERR_INVALID_PARAMETER
				and not FileAccess.file_exists(path)
			),
			"Invalid outgoing tour cannot create a save"
		)
	var lock := path + ".lock"
	check.call(
		(
			DirAccess.make_dir_absolute(lock) == OK
			and store.write(27, 1, "W") == ERR_BUSY
			and not FileAccess.file_exists(path)
		),
		"Concurrent initial writer cannot replace a tour"
	)
	DirAccess.remove_absolute(lock)
	var writer := Tour.new(27, path)
	writer.record_result(27, 0)
	check.call(
		(
			store.read() == OK
			and store.write(27, 1, "WWWWWWWWWW") == ERR_INVALID_PARAMETER
			and store.read() == OK
			and store.results == "W"
		),
		"Invalid result history preserves existing tour"
	)
	var stale := Tour.new(27, path)
	stale.restore()
	var fixture := stale.next_match()
	var before := _snapshot(stale)
	writer.record_result(fixture.seed_value, 1)
	check.call(
		stale.record_result(fixture.seed_value, 0) == ERR_BUSY and before == _snapshot(stale),
		"A stale session cannot apply its award after another write"
	)
	check.call(
		stale.restore() == OK and _snapshot(stale) == _snapshot(writer),
		"Reloading retrieves the newer progress"
	)


func _corrupt(check: Callable, path: String) -> void:
	var valid := {"version": 1, "seed": 27, "season": 1, "results": "WL"}
	var malformed: Array[String] = ["{", "[]", "{}", "null", "x".repeat(1025)]
	for change: Dictionary in [
		{"seed": -1},
		{"seed": 0.5},
		{"seed": "27"},
		{"seed": true},
		{"season": 0},
		{"season": 2147483648},
		{"version": 2},
		{"extra": true},
		{"results": 0},
		{"results": "WX"},
		{"results": "LLLL"},
		{"results": "WWWWWWWWWW"},
	]:
		malformed.append(JSON.stringify(valid.merged(change, true)))
	var tour := Tour.new(27, path)
	var before := _snapshot(tour)
	for text in malformed:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		check.call(
			(
				tour.restore() == ERR_FILE_CORRUPT
				and tour.record_result(27, 0) == ERR_BUSY
				and _snapshot(tour) == before
				and FileAccess.get_file_as_string(path) == text
			),
			"Invalid progress must remain untouched"
		)


func _large_draws(check: Callable) -> void:
	var temp := DirAccess.create_temp("expanded-draws")
	var entrants := [Tour.Roster.World.choice(0), Tour.Roster.World.choice(128)]
	for event in 3:
		entrants.append(Tour.Teams.choice(event, 63, 1))
	for id: int in entrants:
		var path := temp.get_current_dir().path_join("%d.json" % id)
		var tour := Tour.new(123, path, 7)
		check.call(
			(
				tour.select_player(id)
				and tour.standings().size() == 64
				and tour.bracket_lines().size() == 63
			),
			"Full international draw"
		)
		var seen := {}
		for stage in 6:
			var fixture := tour.next_match()
			check.call(
				tour.round_name == Tour.Model.ROUNDS[stage] and not seen.has(fixture.athlete_id),
				"Unique rivals in all rounds"
			)
			seen[fixture.athlete_id] = true
			check.call(
				tour.record_result(fixture.seed_value, 0) == OK, "Advance through 64 entries"
			)
		check.call(
			tour.titles == 1 and tour.points == 82 and tour.rank == 1, "First title and points"
		)
		for event in 2:
			tour.record_result(tour.next_match().seed_value, 1)
		var replay := Tour.new(27, path)
		check.call(
			(
				replay.restore() == OK
				and replay.complete
				and replay.standings() == tour.standings()
				and replay.bracket_lines() == tour.bracket_lines()
			),
			"Deterministic tournament replay"
		)
		for event in 3:
			check.call(
				(
					replay.round_lines(event, 0) == tour.round_lines(event, 0)
					and tour.round_lines(event, 0).size() == 32
				),
				"Historical results"
			)
		check.call(
			(
				tour.round_lines(2, 5)[0].contains(", ")
				and not " ".join(tour.bracket_lines()).contains("TBD")
			),
			"AI plays the deciding event final to two games"
		)
		check.call(
			tour.next_season() == OK and tour.expanded and tour.previous_draws.is_empty(),
			"New season resets results"
		)
	_legacy_draw(check, temp.get_current_dir().path_join("old.json"))


func _legacy_draw(check: Callable, path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string('{"version":5,"seed":27,"season":1,"results":"WW","athlete":20000}')
	file.close()
	var tour := Tour.new(27, path)
	check.call(
		tour.restore() == OK and tour.round_name == "Final" and tour.standings().size() == 8,
		"Legacy season preserves original draw"
	)
	for i in 3:
		tour.record_result(tour.next_match().seed_value, 1)
	var saved := Tour.new(27, path)
	check.call(
		saved.restore() == OK and saved.complete and saved.next_season() == OK and saved.expanded,
		"Upgrade between seasons"
	)


func _circuit(check: Callable) -> void:
	var temp := DirAccess.create_temp("tour-circuit")
	var choices: Array[int] = [Tour.Roster.World.choice(0), Tour.Roster.World.choice(200)]
	for i in 3:
		choices.append(Tour.Teams.choice(i, 10, 1))
	for id in choices:
		var path := temp.get_current_dir().path_join(str(id))
		var tour := Tour.new(29, path)
		check.call(tour.create(id) == OK and tour.event_count == 18, "Annual calendar")
		var size := 64 if Tour.Teams.valid(id) else 128
		check.call(tour.rank == size and tour.eligible, "Full division standings and open entry")
		var prizes: Array[int] = []
		for event in tour.event_count:
			check.call(tour.event_index == event and tour.eligible, "Title holder qualifies")
			if not tour.eligible:
				return
			if event == Tour.Circuit.FINAL:
				_check_finals(check, tour)
			for stage in tour.round_count(event):
				var match_data := tour.next_match()
				check.call(
					tour.record_result(match_data.seed_value, 0) == OK, "Record circuit fixture"
				)
				if stage == 0:
					check.call(tour.skip_event() != OK, "Cannot withdraw after a win")
				if stage == 1 and event % 6 == 0:
					var midway := Tour.new(0, path)
					check.call(
						(
							midway.restore() == OK
							and midway.ranked_ids() == tour.ranked_ids()
							and midway.ranked_points() == tour.ranked_points()
							and midway.ranked_ids(true) == tour.ranked_ids(true)
							and midway.ranked_points(true) == tour.ranked_points(true)
						),
						"Restore standings partway through an event"
					)
			prizes.append(Tour.Circuit.award(event, 0))
		prizes.sort()
		var expected := 0
		for i in 10:
			expected += prizes[-1 - i]
		check.call(
			tour.complete and tour.titles == 18 and tour.points == expected,
			"Only best ten results count"
		)
		var final_table := tour.ranked_points()
		var saved := Tour.new(0, path)
		check.call(
			saved.restore() == OK and saved.ranked_points() == final_table,
			"Restore circuit standings"
		)
		check.call(
			(
				saved.next_season() == OK
				and saved.ranked_points() == final_table
				and saved.circuit.race[0] == 0
			),
			"Carry world points, reset race"
		)
		for event in saved.event_count:
			check.call(saved.skip_event() == OK, "Simulate entire event")
		check.call(
			(
				saved.complete
				and saved.points == 0
				and saved.losses == 0
				and saved.finishes.has("Not qualified")
			),
			"Skipped results expire without losses"
		)
		check.call(
			(
				tour.restore() == OK
				and tour.ranked_points() == saved.ranked_points()
				and tour.champions == saved.champions
			),
			"Rebuild skipped events and title holders"
		)


func _check_finals(check: Callable, tour: Tour) -> void:
	var counts: Dictionary = {}
	var finalists := tour.circuit.qualifiers
	check.call(finalists.size() == 8 and tour.bracket_lines().size() == 7, "Eight Finals entries")
	for slot in finalists:
		var code := Tour.Roster.player(tour._field[slot]).association
		counts[code] = counts.get(code, 0) + 1
		check.call(counts[code] <= 2, "Finals association cap")
