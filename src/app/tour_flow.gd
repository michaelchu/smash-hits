extends RefCounted

signal launch(game: Simulation)
signal portrait(id: int)
signal leave

const Simulation := preload("res://src/simulation/match.gd")
const Menu := preload("res://src/ui/menu.gd")
const Tour := preload("res://src/progression/tour.gd")
const TourPanel := preload("res://src/ui/tour_panel.gd")
const Catalog := preload("res://src/ui/tour_catalog.gd")
const Competition := preload("res://src/ui/tour_competition.gd")
const Roster := preload("res://src/players/roster.gd")
const Teams := preload("res://src/players/partnerships.gd")
const World := preload("res://src/players/international.gd")
const Trophies := preload("res://src/ui/tour_trophies.gd")
const SLOT_COUNT := 5

var career: Tour
var fixture: Tour.Fixture
var saved := false
var menu: Menu
var active := false
var _slots: Array[Tour] = []
var _errors: Array[int] = []
var _base := ""
var _slot := 0
var _country_page := 0
var _catalog := Catalog.new()
var _competition := Competition.new()
var _screen := &""
var _stack: Array[Dictionary] = []
var _message := ""
var _result := TourPanel.new()
var _last_event := 0
var _trophy_page := 0
var _award := 0
var _calendar_page := 0
var _detail_event := 0
var _last_win := false
var _score := ""
var _save_error := OK


func _init(overlay: Menu) -> void:
	menu = overlay


func open(path: String) -> void:
	if path != _base:
		_slots.clear()
	_base = path
	_stack.clear()
	_load_slots()
	_show(&"careers")


func _load_slots() -> void:
	career = null
	var memory := _base.is_empty() and _slots.size() == SLOT_COUNT
	if not memory:
		_slots.clear()
		_errors.clear()
		for i in SLOT_COUNT:
			var path := _base if i == 0 or _base.is_empty() else _base + ".slot%d" % (i + 1)
			var slot := Tour.new(27 + i, path)
			_slots.append(slot)
			_errors.append(slot.restore())


func _push(screen: StringName) -> void:
	_stack.append({"screen": _screen, "focus": menu.selected})
	_show(screen, int(screen == &"selection"))


func _back() -> void:
	if _screen == &"celebration":
		_show(&"result")
	elif _screen == &"result":
		_dashboard()
	elif _stack.is_empty():
		if _screen == &"careers":
			leave.emit()
		else:
			open(_base)
	else:
		var last: Dictionary = _stack.pop_back()
		if last.screen == &"countries":
			_catalog.page = _country_page
		_show(last.screen, last.focus)


func _dashboard() -> void:
	_stack.clear()
	_show(&"tour")


func _row(key: StringName, title: String, value := "", cycle := false) -> Menu.Entry:
	return Menu.Entry.new(key, title, value, "", cycle)


func _page(
	title: String, note: String, rows: Array[Menu.Entry], focus: int, lines := PackedStringArray()
) -> void:
	menu.show_page(_screen, title, note, rows, [], focus)
	if not lines.is_empty():
		menu.tour_panel = TourPanel.new()
		menu.tour_panel.title = "WORLD TOUR"
		menu.tour_panel.lines = lines


func _show(screen: StringName, focus := 0) -> void:
	active = true
	_screen = screen
	menu.trail = "HOME   /   WORLD TOUR"
	if screen in [&"countries", &"discipline", &"selection", &"candidate", &"review"]:
		menu.trail += "   /   NEW CAREER"
	elif career:
		menu.trail += "   /   SEASON %d" % career.season
	var rows: Array[Menu.Entry] = []
	var back := _row(&"back", "Back")
	match screen:
		&"careers":
			if OK in _errors:
				rows.append(_row(&"continue", "Continue career"))
			rows.append(_row(&"new", "New career"))
			rows.append(_row(&"database", "Player database"))
			rows.append(back)
			_page("World Tour", "Five disciplines   /   International circuit", rows, focus)
		&"new", &"continue":
			_slots_page(focus)
		&"manage":
			var slot := _slots[_slot]
			_page(
				"Season %d" % slot.season,
				Catalog.name_of(slot.athlete),
				[
					_row(&"resume_slot", "Continue career"),
					_row(&"delete_slot", "Delete career"),
					back
				],
				focus,
				[
					Catalog.summary(slot.athlete),
					slot.event_name + "|" + slot.round_name,
					"Rank #%d|%d pts" % [slot.rank, slot.points]
				]
			)
		&"discipline":
			for i in Catalog.DIVISIONS.size():
				rows.append(
					_row(
						"division_" + str(i),
						Catalog.DIVISIONS[i],
						"128 players" if i < 2 else "64 pairs"
					)
				)
			rows.append(back)
			_page("Choose discipline", "New career   /   Step 1 of 3", rows, focus)
		&"countries":
			_catalog.countries(menu, focus)
		&"selection", &"database", &"standings", &"race":
			_catalog.listings(menu, screen, career, focus)
		&"profile", &"candidate":
			_catalog.show_profile(menu, screen == &"candidate", focus)
		&"review":
			var id := _catalog.profile
			var lines := PackedStringArray(
				[
					Catalog.summary(id),
					"Control|" + Roster.player(id).title,
					"Country|" + Roster.player(id).country
				]
			)
			if Teams.valid(id):
				lines.append("Partner|" + Roster.player(id ^ 1).title)
				lines.append("Chemistry|%d%%" % Teams.chemistry(id))
			var replacing := _errors[_slot] == OK
			if replacing:
				lines.append(
					"Replace " + Catalog.name_of(_slots[_slot].athlete) + " and all season history"
				)
			_page(
				"Confirm career",
				(
					"Slot %d   /   %s   /   Selection locks on save"
					% [_slot + 1, Catalog.DIVISIONS[_catalog.division]]
				),
				[_row(&"create_slot", "Overwrite career" if replacing else "Save & start"), back],
				focus if not replacing else 1,
				lines
			)
		&"delete_slot", &"rollover":
			var deleting := screen == &"delete_slot"
			_page(
				"Delete career?" if deleting else "Start next season?",
				(
					"This removes the entire slot and its history."
					if deleting
					else "Archive the season. World points carry over. The Finals race resets."
				),
				[
					back,
					_row(
						&"erase" if deleting else &"season",
						"Delete slot %d" % (_slot + 1) if deleting else "Archive & advance"
					)
				],
				0
			)
		&"skip":
			_page(
				"Skip this event?",
				career.event_name + "   /   No points earned. Results are final.",
				[back, _row(&"simulate", "Skip & simulate")],
				0
			)
		&"event_info":
			var e: Array = Tour.Circuit.EVENTS[_detail_event]
			var size := 1 << Tour.Circuit.rounds(_detail_event)
			var rule := (
				"Open entry"
				if e[6]
				else (
					"Top eight in Finals race · Max two per association"
					if size == 8
					else "Top %d by world ranking" % size
				)
			)
			_page(
				e[2],
				Tour.Circuit.description(_detail_event),
				[back],
				0,
				[
					rule,
					"Draw size|%d" % size,
					"Champion|%d pts" % e[4],
					"Runner-up|%d pts" % Tour.Circuit.award(_detail_event, 1)
				]
			)
		&"celebration", &"cabinet", &"honour":
			_trophies(focus)
		&"tour":
			Competition.dashboard(menu, career, focus)
		&"preview":
			Competition.preview(menu, career, focus)
		&"stats":
			_competition.stats(menu, career, focus)
		&"bracket":
			_competition.bracket(menu, career, focus)
		&"centre":
			_page(
				"Tournament centre",
				career.event_name,
				[
					_row(&"bracket", "Tournament draw"),
					_row(&"calendar", "Event results"),
					_row(&"standings", "Rankings"),
					back
				],
				focus,
				[career.round_name, career.last_result if career.last_result else "Opening round"]
			)
		&"calendar", &"summary":
			_calendar(focus)
		&"result":
			_page(
				"Victory" if _last_win else "Defeat",
				career.event_title(_last_event),
				[
					_row(&"after_match", "Season summary" if career.complete else "Continue"),
					_row(&"result_draw", "View draw"),
					_row(&"stats", "Career statistics")
				],
				focus
			)
			menu.tour_panel = _result
		&"error":
			_page("Career unavailable", _message, [back, _row(&"reload", "Reload slots")], 0)
	portrait.emit(
		(
			_catalog.profile
			if screen in [&"profile", &"candidate", &"review"]
			else (career.athlete if career else 0)
		)
	)


func _trophies(focus: int) -> void:
	var panel := Trophies.new()
	var awards := Trophies.collection(career)
	panel.winner = Catalog.name_of(career.athlete)
	panel.association = Roster.player(career.athlete).association
	var division: String = Catalog.DIVISIONS[Catalog.discipline(career.athlete)]
	var rows: Array[Menu.Entry] = []
	if _screen == &"cabinet":
		var pages := maxi(1, ceili(awards.size() / float(Trophies.LIMIT)))
		_trophy_page = posmod(_trophy_page, pages)
		if pages > 1:
			rows.append(_row(&"trophy_page", "Page", "%d / %d" % [_trophy_page + 1, pages], true))
		panel.offset = rows.size()
		var first := _trophy_page * Trophies.LIMIT
		panel.cups = awards.slice(first, first + Trophies.LIMIT)
		for i in panel.cups.size():
			var cup := panel.cups[i]
			rows.append(_row("award_%d" % (first + i), cup.event, "Season %d" % cup.season))
		rows.append(_row(&"back", "Back"))
		var count := "1 title" if awards.size() == 1 else "%d titles" % awards.size()
		_page("Trophy cabinet", division + "   /   " + count, rows, focus)
	else:
		var live := _screen == &"celebration"
		panel.celebration = true
		panel.cups.append(awards[0 if live else _award])
		var cup := panel.cups[0]
		var heading := "Champions" if Teams.valid(career.athlete) else "Champion"
		if cup.tier == "Major":
			heading = "World " + heading.to_lower()
		if live:
			rows.append(_row(&"back", "Match report"))
			rows.append(_row(&"cabinet", "Trophy cabinet"))
		else:
			rows.append(_row(&"back", "Back to cabinet"))
		_page(heading, division + "   /   Season %d" % cup.season, rows, focus)
		if live:
			menu.details = PackedStringArray(
				["Final|" + _score, "Career titles|%d" % awards.size()]
			)
	menu.tour_panel = panel


func _calendar(focus: int) -> void:
	var rows: Array[Menu.Entry] = []
	var lines := PackedStringArray()
	var pages := ceili(career.event_count / 5.0)
	_calendar_page = posmod(_calendar_page, pages)
	if pages > 1:
		rows.append(
			_row(&"calendar_page", "Schedule", "%d / %d" % [_calendar_page + 1, pages], true)
		)
	for i in range(_calendar_page * 5, mini(career.event_count, _calendar_page * 5 + 5)):
		var status := "Upcoming"
		if i < career.finishes.size():
			status = career.finishes[i]
			lines.append(career.event_title(i) + "|" + career.champions[i])
		elif i == career.event_index:
			status = career.round_name if career.eligible else "Not qualified"
		var title := career.event_title(i)
		if career.circuit:
			var e: Array = Tour.Circuit.EVENTS[i]
			title = "W%02d   %s" % [e[0], title]
			if i > career.event_index:
				status = e[3]
		var row := _row("event_" + str(i), title, status)
		if career.circuit:
			row.flag = Tour.Circuit.EVENTS[i][1]
		row.disabled = not career.circuit and i > career.event_index
		rows.append(row)
	if career.circuit:
		lines.insert(
			0, "Event winners" if lines.size() > 0 else "Select an event to see entry rules"
		)
	if career.complete:
		rows.append(_row(&"standings", "Final rankings"))
		rows.append(_row(&"rollover", "Start next season"))
	rows.append(_row(&"back", "Back"))
	_page(
		"Season complete" if career.complete else "Season calendar",
		(
			"Rank #%d   /   %d pts   /   %dW   %dL   /   %d titles"
			% [career.rank, career.points, career.wins, career.losses, career.titles]
		),
		rows,
		focus,
		lines
	)


func _slots_page(focus: int) -> void:
	var rows: Array[Menu.Entry] = []
	var lines := PackedStringArray()
	for i in SLOT_COUNT:
		var slot := _slots[i]
		var used := _errors[i] == OK
		var title := "Empty" if _errors[i] == ERR_FILE_NOT_FOUND else "Unreadable"
		if used:
			title = Catalog.name_of(slot.athlete)
			lines.append(
				(
					"%d   %s   ·   S%d|Rank #%d"
					% [
						i + 1,
						Catalog.DIVISIONS[Catalog.discipline(slot.athlete)],
						slot.season,
						slot.rank
					]
				)
			)
		var row := _row("slot_" + str(i), "%d   %s" % [i + 1, title])
		if used:
			row.flag = Roster.player(slot.athlete).association
		row.disabled = not used and (_screen == &"continue" or _errors[i] != ERR_FILE_NOT_FOUND)
		rows.append(row)
	rows.append(_row(&"back", "Back"))
	while rows[focus].disabled:
		focus += 1
	_page(
		"Continue career" if _screen == &"continue" else "New career",
		"Select a save slot",
		rows,
		focus,
		lines
	)


func _error(status: int) -> void:
	_message = (
		"Save changed. Reload slots before continuing."
		if status == ERR_BUSY
		else error_string(status)
	)
	_push(&"error")


func _storage(action: StringName) -> void:
	var status := OK
	match action:
		&"resume_slot":
			career = _slots[_slot]
		&"create_slot":
			var target := _slots[_slot]
			status = target.create(_catalog.profile)
			if status == OK:
				_errors[_slot] = OK
				career = target
		&"erase":
			status = _slots[_slot].erase()
			if status == OK:
				_errors[_slot] = ERR_FILE_NOT_FOUND
				_slots[_slot] = Tour.new(27 + _slot)
				open(_base)
				return
		&"season":
			status = career.next_season()
	if status != OK:
		_error(status)
		return
	_dashboard()


func input(event: InputEvent) -> bool:
	if not _catalog.searching or not event is InputEventKey or not event.pressed:
		return false
	if event.keycode == KEY_ESCAPE:
		_catalog.query = ""
		_catalog.searching = false
	elif event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_catalog.searching = false
	elif event.keycode == KEY_BACKSPACE:
		_catalog.query = _catalog.query.left(-1)
	elif event.unicode >= 32 and _catalog.query.length() < 18:
		_catalog.query += String.chr(event.unicode)
	else:
		return true
	_catalog.page = 0
	_show(_screen, menu.selected)
	return true


func choose(action: StringName, step: int) -> void:
	_catalog.searching = false
	var key := String(action)
	var index := key.get_slice("_", 1).to_int()
	if key.begins_with("slot_"):
		_slot = index
		_push(&"manage" if _screen == &"continue" else &"discipline")
	elif key.begins_with("division_"):
		_catalog.reset(index)
		_push(&"countries")
	elif key.begins_with("country_") or action == &"all_countries":
		_country_page = _catalog.page
		_catalog.country = key.trim_prefix("country_") if action != &"all_countries" else ""
		_catalog.query = ""
		_catalog.page = 0
		_push(&"selection")
	elif key.begins_with("entry_"):
		_catalog.profile = index
		_push(&"candidate" if _screen == &"selection" else &"profile")
	elif key.begins_with("award_"):
		_award = index
		_push(&"honour")
	elif key.begins_with("event_"):
		if index > career.event_index:
			_detail_event = index
			_push(&"event_info")
		else:
			_competition.locate(career, index)
			_push(&"bracket")
	elif key.begins_with("scout_"):
		_catalog.profile = _competition.inspected[index]
		_push(&"profile")
	else:
		_action(action, step)


func _after_event_step() -> void:
	_dashboard()
	if career.complete:
		_calendar_page = floori(career.event_index / 5.0)
		_push(&"summary")


func _action(action: StringName, step: int) -> void:
	match action:
		&"back":
			_back()
		&"exit_tour":
			leave.emit()
		&"reload":
			open(_base)
		&"resume_slot", &"create_slot", &"erase", &"season":
			_storage(action)
		&"fixture":
			active = false
			_launch()
		&"after_match":
			_after_event_step()
		&"standings", &"database", &"race":
			_catalog.reset(Catalog.discipline(career.athlete) if career else 0)
			if action != &"database":
				var position := career.race_rank if action == &"race" else career.rank
				_catalog.page = floori(float(position - 1) / Catalog.LIMIT)
			_push(action)
		&"cabinet":
			_trophy_page = 0
			_push(action)
		&"stats":
			_competition.history_page = 0
			_competition.archive_index = career.archive.size()
			_push(action)
		&"mine", &"rival":
			_catalog.profile = (
				career.athlete if action == &"mine" else career.next_match().athlete_id
			)
			_push(&"profile")
		&"bracket", &"result_draw":
			_competition.locate(
				career, _last_event if action == &"result_draw" else career.event_index
			)
			_push(&"bracket")
		&"new", &"continue", &"delete_slot", &"review", &"rollover", &"preview":
			_push(action)
		&"centre", &"skip":
			_push(action)
		&"calendar", &"summary":
			_calendar_page = floori(career.event_index / 5.0)
			_push(action)
		&"simulate":
			var status := career.skip_event()
			if status != OK:
				_error(status)
			else:
				_after_event_step()
		_:
			_adjust(action, step)


func _adjust(action: StringName, step: int) -> void:
	match action:
		&"list_page":
			_catalog.page += step
		&"search":
			_catalog.searching = true
		&"filter_division":
			_catalog.reset(posmod(_catalog.division + step, 5))
		&"filter_country":
			var codes := [""] + World.COUNTRIES.keys()
			_catalog.country = codes[posmod(codes.find(_catalog.country) + step, codes.size())]
			_catalog.page = 0
		&"clear_filters":
			_catalog.reset(_catalog.division)
		&"swap_member":
			_catalog.profile ^= 1
		&"trophy_page":
			_trophy_page += step
		&"calendar_page":
			_calendar_page += step
		&"history_page":
			_competition.history_page += step
		&"history":
			_competition.history_page = 0
			_competition.archive_index += step
		&"tour_event":
			_competition.locate(career, posmod(_competition.event + step, career.event_index + 1))
		&"tour_round":
			_competition.stage = posmod(
				_competition.stage + step, career.round_count(_competition.event)
			)
			_competition.matchup = career.path_position(_competition.event, _competition.stage)
		&"tour_match":
			_competition.matchup += step
		&"path":
			_competition.locate(career, _competition.event)
	_show(_screen, menu.selected)


func _launch() -> void:
	fixture = career.next_match()
	if fixture:
		saved = false
		var ids := PackedInt32Array([career.athlete, fixture.athlete_id])
		var pair := Simulation.Lineup.Pair.OPEN
		if Tour.Teams.valid(career.athlete):
			pair = [
				Simulation.Lineup.Pair.MEN,
				Simulation.Lineup.Pair.WOMEN,
				Simulation.Lineup.Pair.MIXED_MAN
			][Tour.Teams.division(career.athlete)]
			if pair == Simulation.Lineup.Pair.MIXED_MAN:
				if Tour.Teams.player(career.athlete).woman:
					pair = Simulation.Lineup.Pair.MIXED_WOMAN
				ids[1] ^= 1
			ids.append_array(PackedInt32Array([ids[0] ^ 1, ids[1] ^ 1]))
		launch.emit(
			Simulation.new(
				fixture.seed_value,
				null,
				fixture.mode,
				fixture.difficulty,
				fixture.style,
				Simulation.Kind.DOUBLES if ids.size() == 4 else Simulation.Kind.SINGLES,
				pair,
				ids
			)
		)


func finish(winner: int, game: Simulation) -> void:
	if saved or not fixture:
		return
	_last_event = career.event_index
	_last_win = winner == 0
	_score = Tour.Model.scoreline(game.board) if game.board.winner >= 0 else ""
	var before := career.points
	_save_error = career.record_result(fixture.seed_value, winner, _score)
	saved = _save_error == OK
	if not saved:
		return
	_result = TourPanel.new()
	_result.title = "MATCH REPORT    /    YOU  ·  OPPONENT"
	var totals := game.stats.totals
	var games := PackedStringArray()
	for score in game.board.history:
		games.append("%d–%d" % [score.x, score.y])
	_result.lines.append(fixture.opponent + "|" + ", ".join(games))
	for i in 3:
		_result.lines.append(
			(
				["Winners", "Forced errors", "Unforced errors"][i]
				+ "|%d   /   %d" % [totals[i].x, totals[i].y]
			)
		)
	_result.lines.append(
		"%+d points   ·   %d total|Rank #%d" % [career.points - before, career.points, career.rank]
	)
	if _last_event < career.finishes.size():
		_result.lines.append("Finish|" + career.finishes[_last_event])
		_result.lines.append("Champion|" + career.champions[_last_event])
	if career.eligible:
		_result.lines.append("Next   ·   " + career.event_name + "|" + career.next_match().opponent)


func report() -> void:
	_stack.clear()
	var champion := (
		_last_win
		and _last_event < career.finishes.size()
		and career.finishes[_last_event] == "Champion"
	)
	_show(&"celebration" if champion else &"result")


func save_problem() -> void:
	menu.show_page(
		&"problem",
		"World Tour",
		"The result could not be saved.",
		[_row(&"retry", "Retry"), _row(&"home", "Leave without saving")],
		[error_string(_save_error)]
	)
