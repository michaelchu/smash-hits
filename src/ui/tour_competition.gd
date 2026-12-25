extends RefCounted

const Tour := preload("res://src/progression/tour.gd")
const Menu := preload("res://src/ui/menu.gd")
const Catalog := preload("res://src/ui/tour_catalog.gd")
const TourPanel := preload("res://src/ui/tour_panel.gd")
const Teams := preload("res://src/players/partnerships.gd")
const Roster := preload("res://src/players/roster.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
var draw_view: Menu.TourDraw
var archive_index := 0
var history_page := 0


static func record(wins: int, losses: int) -> String:
	return (
		"%d %s   ·   %d %s"
		% [wins, "win" if wins == 1 else "wins", losses, "loss" if losses == 1 else "losses"]
	)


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
	rows.append(Menu.Entry.new(&"centre", "Tournament centre", "Rank #%d" % c.rank))
	rows.append(Menu.Entry.new(&"my_career", "My career"))
	rows.append(Menu.Entry.new(&"exit_tour", "Save & exit"))
	var note := (
		"Season %d   /   %s   /   %dW  %dL   /   Titles  %d"
		% [c.season, Catalog.DIVISIONS[Catalog.discipline(c.athlete)], c.wins, c.losses, c.titles]
	)
	menu.show_page(&"tour", Roster.player(c.athlete).title, note, rows, [], focus)
	if c.eligible and not c.complete:
		menu.tour_panel = MatchCard.new(c)
		return
	var panel := TourPanel.new()
	panel.title = (
		"EVENT %d / %d     •     %s" % [c.event_index + 1, c.event_count, c.event_name.to_upper()]
	)
	panel.lines.append(Catalog.summary(c.athlete))
	if pair:
		panel.lines.append("Partnership chemistry|%d%%" % Teams.chemistry(c.athlete))
	if c.complete:
		panel.title = "SEASON COMPLETE"
		panel.headline = "Season %d results" % c.season
		panel.lines.append("Events played|%d" % (c.losses + c.titles))
		panel.lines.append("Titles|%d" % c.titles)
		panel.lines.append("Final rank|#%d" % c.rank)
	elif not c.eligible:
		panel.headline = "You didn’t qualify"
		var details: Array = Tour.Circuit.EVENTS[c.event_index]
		panel.caption = (
			"Week %d    ·    %s    ·    %d points for the winner"
			% [details[0], details[3], details[4]]
		)
		panel.lines.append(
			(
				"Your Finals race position|#%d" % c.race_rank
				if c.event_index == Tour.Circuit.FINAL
				else "Your world rank|#%d" % c.rank
			)
		)
		panel.lines.append(
			(
				"Top eight · Two per association"
				if c.event_index == Tour.Circuit.FINAL
				else "World ranking cutoff|Top %d" % (1 << c.round_count(c.event_index))
			)
		)
		panel.lines.append("Simulate this event to advance")
	if c.last_result:
		panel.lines.append("Last result|" + c.last_result)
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
	panel.title = "MATCH PREVIEW    /    " + c.round_name.to_upper()
	panel.headline = c.event_name
	panel.caption = (
		("One game to 11" if rival.mode == Tour.Board.Format.QUICK else "Best of three to 15")
		+ "    ·    Difficulty  "
		+ Tactics.LEVELS[rival.difficulty]
	)
	var order := c.ranked_ids()
	var ids := [c.athlete, rival.athlete_id]
	panel.comparison.append(["", "YOU", "OPPONENT"])
	panel.comparison.append(
		["Entry", Catalog.name_of(c.athlete), Catalog.name_of(rival.athlete_id)]
	)
	for field in ["World rank", "Rating", "Style", "Chemistry"]:
		if field == "Chemistry" and not Teams.valid(c.athlete):
			continue
		var values := PackedStringArray([field])
		for id: int in ids:
			match field:
				"World rank":
					values.append("#%d" % (order.find(id) + 1))
				"Rating":
					values.append(str(Catalog.rating(id)))
				"Style":
					values.append(
						Catalog.role(id) + (" + " + Catalog.role(id ^ 1) if Teams.valid(id) else "")
					)
				"Chemistry":
					values.append("%d%%" % Teams.chemistry(id))
		panel.comparison.append(values)
	var wins := 0
	var losses := 0
	for season: Dictionary in c.archive + [c.summary()]:
		for i in season.opponents.size():
			if int(season.opponents[i]) == rival.athlete_id:
				wins += int(season.results[i] == "W")
				losses += int(season.results[i] == "L")
	panel.lines.append(
		"Your head-to-head record|" + (record(wins, losses) if wins + losses else "First meeting")
	)
	menu.tour_panel = panel


func locate(c: Tour, which: int) -> void:
	draw_view = Menu.TourDraw.new(c, which)


func bracket(menu: Menu) -> void:
	menu.show_page(&"bracket", "Tournament draw", "", [Menu.Entry.new(&"back", "Back")])
	menu.draw_view = draw_view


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
		"Matches played   %d   /   %dW   %dL   /   %.1f%% wins"
		% [wins + losses, wins, losses, wins * 100.0 / maxi(1, wins + losses)]
	)
	menu.show_page(&"stats", "Career statistics", note, rows, [], focus)
	var panel := TourPanel.new()
	panel.title = (
		"SEASON %d    /    %s"
		% [row.season, "CURRENT" if archive_index == c.archive.size() else "ARCHIVED"]
	)
	panel.headline = (record(row.wins, row.losses) + "   ·   Titles  %d" % row.titles)
	panel.caption = "Career titles  %d    ·    Best season rank #%d" % [titles, best]
	panel.lines.append("Season %d  ·  Rank #%d|%d pts" % [row.season, row.rank, row.points])
	if row.finishes.is_empty():
		panel.lines.append("No completed events this season")
	for i in range(history_page * 5, mini(history_page * 5 + 5, row.finishes.size())):
		var title: String = (
			Tour.EVENTS[i]
			if row.finishes.size() == 3 and (archive_index < c.archive.size() or not c.circuit)
			else c.event_title(i)
		)
		panel.lines.append(title + "|" + row.finishes[i])
	menu.tour_panel = panel


class MatchCard:
	extends TourPanel
	var heading: String
	var details: String
	var players: Array[int]
	var format: String
	var difficulty: String
	var previous: String
	var extras := PackedStringArray()

	func _init(c: Tour) -> void:
		var rival := c.next_match()
		title = c.event_name
		heading = "NEXT MATCH    /    EVENT %d OF %d" % [c.event_index + 1, c.event_count]
		details = c.round_name
		if c.circuit:
			var event: Array = Tour.Circuit.EVENTS[c.event_index]
			heading += "    /    WEEK %d" % event[0]
			details += "    ·    %s    ·    %d points for the winner" % [event[3], event[4]]
			if not c.circuit.previous.is_empty() and c.current_stage() == 0:
				extras.append("%d points to defend" % c.circuit.previous[c.event_index][0])
		if Teams.valid(c.athlete):
			extras.append("Partnership chemistry  %d%%" % Teams.chemistry(c.athlete))
		players = [c.athlete, rival.athlete_id]
		format = (
			"One game to 11" if rival.mode == Tour.Board.Format.QUICK else "Best of three to 15"
		)
		difficulty = Tactics.LEVELS[rival.difficulty]
		previous = c.last_result

	func draw(canvas: Canvas, _selected_row := 0) -> void:
		canvas.draw_rect(PANEL, Canvas.PANEL)
		canvas.block(601, 198, 617, 4, Canvas.MINT)
		canvas.label(heading, 628, 239, 16, Canvas.MINT, canvas.bold)
		canvas.label(
			title, 628, 283, fit(canvas, title, 562, 34, canvas.bold), Canvas.PAPER, canvas.bold
		)
		canvas.label(details, 628, 315, fit(canvas, details, 562, 19, canvas.regular), Canvas.SOFT)
		canvas.block(620, 339, 579, 152, Canvas.NAVY)
		canvas.block(637, 414, 544, 1, Canvas.LINE)
		for i in 2:
			var y := 385 + 76 * i
			var id := players[i]
			var player := Catalog.name_of(id)
			var role := "YOU" if i == 0 else "OPPONENT"
			canvas.label(
				role,
				637,
				y - 3,
				fit(canvas, role, 98, 15, canvas.bold),
				Canvas.MINT if i == 0 else Canvas.SOFT,
				canvas.bold
			)
			flag(canvas, Roster.player(id).association, 741, y - 20)
			canvas.label(
				player, 786, y, fit(canvas, player, 289, 23, canvas.bold), Canvas.PAPER, canvas.bold
			)
			canvas.label(
				"Rating %d" % Catalog.rating(id), 1088, y - 1, 18, Canvas.GOLD, canvas.bold
			)
		canvas.label("MATCH FORMAT", 628, 528, 15, Canvas.SOFT, canvas.bold)
		canvas.label("OPPONENT DIFFICULTY", 923, 528, 15, Canvas.SOFT, canvas.bold)
		canvas.label(format, 628, 558, 21, Canvas.PAPER, canvas.bold)
		canvas.label(difficulty, 923, 558, 21, Canvas.PAPER, canvas.bold)
		canvas.label("    ·    ".join(extras), 628, 592, 17, Canvas.SOFT)
		if previous:
			canvas.block(628, 611, 562, 1, Canvas.LINE)
			canvas.label("LAST RESULT", 628, 646, 15, Canvas.SOFT, canvas.bold)
			canvas.label(
				previous,
				628,
				680,
				fit(canvas, previous, 562, 20, canvas.bold),
				Canvas.PAPER,
				canvas.bold
			)
