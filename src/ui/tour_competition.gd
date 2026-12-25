extends RefCounted

const Tour := preload("res://src/progression/tour.gd")
const Menu := preload("res://src/ui/menu.gd")
const Catalog := preload("res://src/ui/tour_catalog.gd")
const TourPanel := preload("res://src/ui/tour_panel.gd")
const Teams := preload("res://src/players/partnerships.gd")
const Roster := preload("res://src/players/roster.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
var event := 0
var stage := 0
var matchup := 0
var archive_index := 0
var history_page := 0
var inspected: Array[int] = []


static func dashboard(menu: Menu, c: Tour, focus: int) -> void:
	var pair := Teams.valid(c.athlete)
	var rows: Array[Menu.Entry] = []
	if c.complete:
		rows.append(Menu.Entry.new(&"summary", "Season summary"))
	elif not c.eligible:
		rows.append(Menu.Entry.new(&"simulate", "Simulate event", "Not qualified"))
	else:
		rows.append(
			Menu.Entry.new(
				&"preview",
				"Enter event" if c.circuit and c.current_stage() == 0 else "Next match",
				c.round_name
			)
		)
	rows.append(Menu.Entry.new(&"centre", "Tournament centre"))
	rows.append(Menu.Entry.new(&"standings", "Rankings", "#%d  ·  %d pts" % [c.rank, c.points]))
	if c.circuit:
		rows.append(
			Menu.Entry.new(
				&"race", "Finals race", "#%d  ·  %d pts" % [c.race_rank, c.circuit.race[0]]
			)
		)
	rows.append(Menu.Entry.new(&"calendar", "Season calendar"))
	rows.append(Menu.Entry.new(&"mine", "My partnership" if pair else "My player"))
	rows.append(Menu.Entry.new(&"database", "Player database"))
	rows.append(Menu.Entry.new(&"stats", "Career statistics"))
	rows.append(Menu.Entry.new(&"cabinet", "Trophy cabinet"))
	rows.append(Menu.Entry.new(&"exit_tour", "Save & exit"))
	var note := (
		"Season %d   /   %s   /   %dW  %dL   /   %d titles"
		% [c.season, Catalog.DIVISIONS[Catalog.discipline(c.athlete)], c.wins, c.losses, c.titles]
	)
	menu.show_page(&"tour", Roster.player(c.athlete).title, note, rows, [], focus)
	var panel := TourPanel.new()
	panel.title = (
		"EVENT %d / %d     •     %s" % [c.event_index + 1, c.event_count, c.event_name.to_upper()]
	)
	panel.lines.append(Catalog.summary(c.athlete))
	if pair:
		panel.lines.append("Partnership chemistry|%d%%" % Teams.chemistry(c.athlete))
	if c.complete:
		panel.title = "SEASON COMPLETE"
		panel.lines.append("Events played|%d" % (c.losses + c.titles))
		panel.lines.append("Titles|%d" % c.titles)
		panel.lines.append("Final rank|#%d" % c.rank)
	elif not c.eligible:
		panel.lines.append(Tour.Circuit.description(c.event_index))
		panel.lines.append("Outside the qualifying field")
		panel.lines.append(
			(
				"Top eight · Two per association"
				if c.event_index == Tour.Circuit.FINAL
				else "World ranking cutoff|Top %d" % (1 << c.round_count(c.event_index))
			)
		)
		panel.lines.append("Simulate this event to advance")
	else:
		var next := c.next_match()
		if c.circuit:
			panel.lines.append(Tour.Circuit.description(c.event_index))
			if not c.circuit.previous.is_empty() and c.current_stage() == 0:
				panel.lines.append("Points to defend|%d" % c.circuit.previous[c.event_index][0])
		panel.lines.append(
			(
				c.round_name
				+ "|"
				+ ("Quick 11" if next.mode == Tour.Board.Format.QUICK else "Best of three to 15")
			)
		)
		panel.lines.append(Catalog.summary(next.athlete_id))
		panel.lines.append("Opponent level|" + Tactics.LEVELS[next.difficulty])
	if c.last_result:
		panel.lines.append(c.last_result)
	menu.tour_panel = panel


static func preview(menu: Menu, c: Tour, focus: int) -> void:
	var rival := c.next_match()
	var rows: Array[Menu.Entry] = [
		Menu.Entry.new(&"fixture", "Play match"),
		Menu.Entry.new(&"rival", "Scout opponent"),
		Menu.Entry.new(&"bracket", "View draw"),
		Menu.Entry.new(&"back", "Back")
	]
	if c.circuit and c.current_stage() == 0:
		rows.insert(3, Menu.Entry.new(&"skip", "Skip event"))
	menu.show_page(
		&"preview",
		c.round_name,
		c.event_name + "   /   " + Tactics.LEVELS[rival.difficulty],
		rows,
		[],
		focus
	)
	var panel := TourPanel.new()
	panel.title = (
		"MATCH PREVIEW     /     "
		+ ("QUICK 11" if rival.mode == Tour.Board.Format.QUICK else "BEST OF THREE TO 15")
	)
	var order := c.ranked_ids()
	for id: int in [c.athlete, rival.athlete_id]:
		panel.lines.append(Catalog.summary(id))
		var style := Catalog.role(id)
		if Teams.valid(id):
			style += " + " + Catalog.role(id ^ 1)
			panel.lines.append("Chemistry|%d%%" % Teams.chemistry(id))
		panel.lines.append(style + "|Rank #%d" % (order.find(id) + 1))
	var wins := 0
	var losses := 0
	for season: Dictionary in c.archive + [c.summary()]:
		for i in season.opponents.size():
			if int(season.opponents[i]) == rival.athlete_id:
				wins += int(season.results[i] == "W")
				losses += int(season.results[i] == "L")
	panel.lines.append("Head to head|%dW   %dL" % [wins, losses])
	menu.tour_panel = panel


func locate(c: Tour, which: int) -> void:
	event = which
	stage = c.current_stage() if which == c.event_index else c.round_count(which) - 1
	matchup = c.path_position(event, stage)


func bracket(menu: Menu, c: Tour, focus: int) -> void:
	var count := 1 << (c.round_count(event) - stage - 1)
	matchup = posmod(matchup, count)
	var rows: Array[Menu.Entry] = [
		Menu.Entry.new(&"tour_event", "Event", c.event_title(event), "", true),
		Menu.Entry.new(
			&"tour_round", "Round", Tour.Model.ROUNDS[stage + 6 - c.round_count(event)], "", true
		),
		Menu.Entry.new(&"tour_match", "Match", "%d / %d" % [matchup + 1, count], "", true),
		Menu.Entry.new(&"path", "My path")
	]
	var selected := c.match_info(event, stage, matchup)
	inspected = selected.ids
	for i in inspected.size():
		if inspected[i] < 0:
			continue
		rows.append(Menu.Entry.new("scout_" + str(i), Catalog.name_of(inspected[i]), "Profile"))
	rows.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"bracket", "Tournament draw", "Scores show the winning side first", rows, [], focus
	)
	var panel := TourPanel.new()
	panel.title = c.event_title(event).to_upper() + "    /    " + selected.score
	panel.selected = matchup % 2
	var first := matchup - matchup % 2
	for n in 1 if count == 1 else 3:
		var info := c.match_info(event, stage + int(n == 2), first + n if n < 2 else first >> 1)
		var line := PackedStringArray(["TBD", "TBD", info.score, "", ""])
		for side in info.ids.size():
			var id: int = info.ids[side]
			if id < 0:
				line[side] = "Bye"
				continue
			line[side] = "You" if id == c.athlete else Catalog.name_of(id)
			line[side + 3] = Roster.player(id).association
		panel.tree.append(line)
	menu.tour_panel = panel


func stats(menu: Menu, c: Tour, focus: int) -> void:
	var history := c.archive + [c.summary()]
	archive_index = posmod(archive_index, history.size())
	var row: Dictionary = history[archive_index]
	var wins := 0
	var losses := 0
	var titles := 0
	var best := 129
	for data: Dictionary in history:
		wins += int(data.wins)
		losses += int(data.losses)
		titles += int(data.titles)
		best = mini(best, int(data.rank))
	var rows: Array[Menu.Entry] = [
		Menu.Entry.new(&"history", "Season", str(int(row.season)), "", true),
		Menu.Entry.new(&"back", "Back")
	]
	var pages := maxi(1, ceili(row.finishes.size() / 5.0))
	history_page = posmod(history_page, pages)
	if pages > 1:
		rows.insert(
			1,
			Menu.Entry.new(
				&"history_page", "Results", "%d / %d" % [history_page + 1, pages], "", true
			)
		)
	var note := (
		"%d matches   /   %dW   %dL   /   %.1f%% wins"
		% [wins + losses, wins, losses, wins * 100.0 / maxi(1, wins + losses)]
	)
	menu.show_page(&"stats", "Career statistics", note, rows, [], focus)
	var panel := TourPanel.new()
	panel.title = "CAREER    /    %d TITLES    /    BEST SEASON RANK #%d" % [titles, best]
	panel.lines.append("Season %d  ·  Rank #%d|%d pts" % [row.season, row.rank, row.points])
	panel.lines.append("%d wins  ·  %d losses|%d titles" % [row.wins, row.losses, row.titles])
	for i in range(history_page * 5, mini(history_page * 5 + 5, row.finishes.size())):
		var title: String = (
			Tour.EVENTS[i]
			if row.finishes.size() == 3 and (archive_index < c.archive.size() or not c.circuit)
			else c.event_title(i)
		)
		panel.lines.append(title + "|" + row.finishes[i])
	menu.tour_panel = panel
