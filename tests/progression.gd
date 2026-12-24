extends RefCounted

const Board := preload("res://src/simulation/scoreboard.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Tour := preload("res://src/progression/tour.gd")


func run(check: Callable, _root: Window) -> bool:
	_draw(check)
	for route in 64:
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
	var tour := Tour.new(27)
	var opener := tour.next_match()
	check.call(
		tour.rank == 8 and tour.points == 0 and opener.difficulty == Tactics.Difficulty.EASY,
		"An unranked newcomer faces a local opponent"
	)
	check.call(
		(
			tour.bracket_lines() == Tour.new(27).bracket_lines()
			and tour.bracket_lines() != Tour.new(71).bracket_lines()
		),
		"A seed reproduces the draw"
	)
	check.call(
		tour.bracket_lines().size() == 7 and tour.standings().size() == 8,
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
	var draw := tour.bracket_lines()
	tour.record_result(opener.seed_value, 0)
	var next := tour.next_match()
	check.call(
		(
			draw[0].contains(next.opponent)
			and tour.bracket_lines()[4].contains("You")
			and tour.bracket_lines()[4].contains(next.opponent)
		),
		"The adjacent winner reaches your semifinal"
	)
	check.call(
		tour.record_result(opener.seed_value, 0) != OK and tour.wins == 1 and tour.points == 10,
		"A duplicate result cannot award a second round"
	)


# Each two-bit digit is one event's number of victories (0–3). This covers
# every possible path through the three draws, with different initial seeds.
func _play_season(route: int) -> bool:
	var tour := Tour.new(route)
	var wins := 0
	var titles := 0
	var points := 0
	var seeds := {}
	for event in 3:
		var victories := (route >> (2 * event)) & 3
		var rivals := {}
		for stage in mini(victories + 1, 3):
			var fixture := tour.next_match()
			if (
				fixture == null
				or tour.event_index != event
				or tour.round_name != Tour.ROUNDS[stage]
			):
				return false
			if rivals.has(fixture.opponent) or seeds.has(fixture.seed_value):
				return false
			var expected := (
				Board.Format.FIFTEEN if event == 2 and stage == 2 else Board.Format.QUICK
			)
			if fixture.mode != expected:
				return false
			rivals[fixture.opponent] = true
			seeds[fixture.seed_value] = true
			if tour.record_result(fixture.seed_value, int(stage == victories)) != OK:
				return false
		wins += victories
		titles += int(victories == 3)
		points += [0, 10, 30, 70][victories]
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
		and tour.bracket_lines()[6].contains("beat")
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
	var tour := Tour.new(49, path)
	check.call(
		tour.restore() == ERR_FILE_NOT_FOUND and not FileAccess.file_exists(path),
		"Starting a new tour does not create a save"
	)
	for side: int in [0, 1, 0, 0, 0, 0, 0, 0]:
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
