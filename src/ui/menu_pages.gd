extends RefCounted

const Menu := preload("res://src/ui/menu.gd")
const Options := preload("res://src/app/options.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Tour := preload("res://src/progression/tour.gd")
const Training := preload("res://src/progression/training.gd")
const FORMATS := ["Classic 21", "Fifteen", "Quick 11"]
const FORMAT_TIPS := [
	"Best of three games to 21. Win by two, capped at 30.",
	"Best of three games to 15. Win by two, capped at 21.",
	"One game to 11. Win by two, capped at 15.",
]
const STYLE_TIPS := [
	"Mixes long rallies, net play and quick attacks.",
	"Looks for an early smash or a high net finish.",
	"Plays high clears and makes you work for a winner.",
	"Draws you forward with drops, slices and net shots.",
	"Turns your attack into a fast, flat exchange.",
]
const DRILL_TIPS := [
	"Clear deep into alternating corners with J.",
	"Bring the shuttle down near the net with K.",
	"Move to alternating back corners and smash with L.",
	"Move side to side and clear diagonally with J.",
	"Stay centred. Tap A or D with Space on NOW to dive.",
]


static func home(menu: Menu, selection: int) -> void:
	var items: Array[Menu.Entry] = [
		Menu.Entry.new(&"play", "Play", "Solo / Local / Online"),
		Menu.Entry.new(&"practice", "Practice", "Free rally / Drills"),
		Menu.Entry.new(&"tour", "World Tour"),
		Menu.Entry.new(&"settings", "Settings"),
		Menu.Entry.new(&"help", "How to play"),
	]
	if not menu.browser:
		items.append(Menu.Entry.new(&"quit", "Quit game"))
	menu.show_page(
		&"home", "", "COURT 01     /     INDOOR BADMINTON", items, PackedStringArray(), selection
	)


static func branch(menu: Menu, page: StringName, focus := 0) -> void:
	var items: Array[Menu.Entry] = []
	var title := "Single player"
	var note := "Choose a match against the CPU."
	menu.trail = "HOME   /   PLAY"
	match page:
		&"play":
			menu.trail = "HOME"
			title = "Play"
			note = "Who’s playing?"
			items.assign(
				[
					Menu.Entry.new(&"solo", "Single player", "Play against the CPU"),
					Menu.Entry.new(&"locals", "Local multiplayer", "Two players on this device"),
					Menu.Entry.new(
						&"multiplayer", "Online multiplayer", "Private rooms with friends"
					)
				]
			)
		&"practice":
			menu.trail = "HOME"
			title = "Practice"
			note = "Choose a way to train."
			items.assign(
				[
					Menu.Entry.new(&"free", "Free rally", "Singles or doubles without scoring"),
					Menu.Entry.new(
						&"training", "Training drills", "Clears, drops, smashes, footwork and dives"
					)
				]
			)
		&"locals":
			title = "Local multiplayer"
			note = "Choose how to play with a second player."
			items.assign(
				[
					Menu.Entry.new(&"local_singles", "Singles", "Head to head"),
					Menu.Entry.new(&"together", "Doubles together", "Against a CPU pair"),
					Menu.Entry.new(&"versus", "Doubles versus", "CPU partners")
				]
			)
		_:
			if page == &"free":
				menu.trail = "HOME   /   PRACTICE"
				title = "Free rally"
				note = "Keep the shuttle in play. No scoring."
			items.assign(
				[
					Menu.Entry.new(&"singles", "Singles", "1 vs 1"),
					Menu.Entry.new(&"doubles", "Doubles", "Men’s · Mixed · Women’s · Open")
				]
			)
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(page, title, note, items, PackedStringArray(), focus)


static func lineup_entry(id: StringName, division: Menu.Roster.Pair) -> Menu.Entry:
	var hints := [
		"Two men on each team.",
		"One woman and one man on each team.",
		"Two women on each team.",
		"Choose any combination of players."
	]
	return Menu.Entry.new(id, "Division", Menu.Roster.LINEUPS[division], hints[division], true)


static func setup(
	menu: Menu, options: Options, selection: int, mode: StringName, free := false
) -> void:
	menu.trail = "PRACTICE   /   FREE RALLY" if free else "PLAY   /   SINGLE PLAYER"
	var doubles := mode == &"doubles"
	var title := "Doubles" if doubles else "Singles"
	var note := "Choose your opponent and match length"
	var items: Array[Menu.Entry] = [Menu.Entry.new(&"start", "Start match")]
	if free:
		items[0] = Menu.Entry.new(&"practice_rally", "Start rally")
		note = "Keep the shuttle in play. No scoring."
	if doubles:
		note = "You are Player 1. Your partner is Player 3."
		title = (
			"Open Doubles"
			if options.division == Menu.Roster.Pair.OPEN
			else Menu.Roster.LINEUPS[options.division]
		)
		items.append(lineup_entry(&"lineup", options.division))
		if options.mixed:
			if options.play_as_woman:
				note = "You are Player 3. Your partner is Player 1."
			items.append(
				Menu.Entry.new(
					&"play_as_woman",
					"Play as",
					"Woman   /   Player 3" if options.play_as_woman else "Man   /   Player 1",
					"Both partners rotate. Profiles influence coverage.",
					true
				)
			)
	var roster := options.lineup(mode)
	if not free:
		items.append(
			Menu.Entry.new(
				&"format", "Format", FORMATS[options.format], FORMAT_TIPS[options.format], true
			)
		)
	var first := Menu.Roster.identity(roster[1])
	var second := Menu.Roster.identity(roster[3]) if doubles else 0
	if not first or (doubles and not second):
		var label := "CPU style"
		if doubles and (first or second):
			label = "Default CPU style"
		items.append(
			Menu.Entry.new(
				&"style", label, Tactics.STYLES[options.style], STYLE_TIPS[options.style], true
			)
		)
	var hint := (
		"Opponents only. Your partner plays at Normal."
		if doubles
		else "Changes reaction time, positioning and accuracy."
	)
	items.append(
		Menu.Entry.new(&"difficulty", "Difficulty", Tactics.LEVELS[options.difficulty], hint, true)
	)
	var you := Options.Selection.Roster.player(roster[0]).title
	var rival := Options.Selection.Roster.player(roster[1]).title
	if not doubles and first:
		note = "%s   vs   %s" % [you, rival]
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(mode, title, note, items, PackedStringArray(), selection)
	var labels := PackedStringArray(["You", "Opponent"])
	if doubles:
		labels = PackedStringArray(["You", "Opponent 1", "Partner", "Opponent 2"])
	menu.show_cards(roster, labels, options.pairing if doubles else Menu.Roster.Pair.OPEN)


static func pause(menu: Menu, replay: bool, allow_restart: bool, venue: String) -> void:
	var items: Array[Menu.Entry] = [Menu.Entry.new(&"resume", "Resume")]
	if replay:
		items.append(Menu.Entry.new(&"replay", "Instant replay"))
	if allow_restart:
		items.append(Menu.Entry.new(&"restart", "Restart"))
	items.append(Menu.Entry.new(&"settings", "Settings"))
	items.append(Menu.Entry.new(&"help", "How to play"))
	items.append(Menu.Entry.new(&"home", "Main menu"))
	menu.show_page(&"pause", "Paused", venue, items)


static func settings(menu: Menu, options: Options, selection: int) -> void:
	var tip := "Show position, timing and predicted shot."
	var storage := "Saved on this Mac"
	if menu.browser:
		storage = "Saved in this browser" if OS.is_userfs_persistent() else "This session only"
	(
		menu
		. show_page(
			&"settings",
			"Settings",
			storage,
			[
				Menu.Entry.new(
					&"sound", "Sound", _state(options.sound), "M toggles sound on court.", true
				),
				Menu.Entry.new(&"guide", "Return guide", _state(options.guide), tip, true),
				Menu.Entry.new(
					&"effects_volume",
					"Effects",
					"%d%%" % options.effects_volume,
					"Rackets, court contact and footsteps.",
					true
				),
				Menu.Entry.new(
					&"crowd_volume",
					"Crowd",
					"%d%%" % options.crowd_volume,
					"Applause after points and games.",
					true
				),
				Menu.Entry.new(
					&"ui_volume",
					"Menu sounds",
					"%d%%" % options.ui_volume,
					"Menu selection and back sounds.",
					true
				),
				Menu.Entry.new(&"back", "Back"),
			],
			PackedStringArray(),
			selection
		)
	)


static func _state(value: bool) -> String:
	return "On" if value else "Off"


static func help(menu: Menu) -> void:
	menu.show_page(&"help", "How to play", "", [Menu.Entry.new(&"back", "Back")])


static func training(menu: Menu, speed_index := 0, selection := 0, id := 0) -> void:
	var rows: Array[Menu.Entry] = []
	for i in Training.LABELS.size():
		rows.append(
			Menu.Entry.new(
				&"drill",
				Training.LABELS[i],
				(
					"A/D + Space"
					if i == Training.Drill.DIVE
					else String(Training.STROKES[i]).capitalize()
				),
				DRILL_TIPS[i]
			)
		)
	rows.append(
		Menu.Entry.new(&"players", "Player profile", Options.Selection.Roster.player(id).title)
	)
	rows.append(
		Menu.Entry.new(
			&"speed",
			"Practice speed",
			Training.SPEED_LABELS[speed_index],
			"Slow down the drill to learn the timing.",
			true
		)
	)
	rows.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"training",
		"Training drills",
		"Eight feeds. Tap on green to play the shot.",
		rows,
		PackedStringArray(),
		selection
	)


static func tour(menu: Menu, career: Tour) -> void:
	var note := (
		"Season %d     /     Rank %d     /     %d pts" % [career.season, career.rank, career.points]
	)
	var next := career.next_match()
	var first := Menu.Entry.new(&"season", "New season")
	if next:
		first = Menu.Entry.new(&"fixture", "Play " + next.opponent, FORMATS[next.mode])
	var summary := career.last_result
	if summary == "":
		summary = "Results save after each match."
	var draw := PackedStringArray([career.round_name + "|" + summary])
	if next:
		draw.append(
			"Opponent|" + Tactics.STYLES[next.style] + "   /   " + Tactics.LEVELS[next.difficulty]
		)
	else:
		draw.append(
			(
				"Titles|%d     •     %d wins     •     %d losses"
				% [career.titles, career.wins, career.losses]
			)
		)
	var items: Array[Menu.Entry] = [
		first, Menu.Entry.new(&"bracket", "Draw"), Menu.Entry.new(&"standings", "Standings")
	]
	var who := Tour.Roster.player(career.athlete).title
	if career.can_choose:
		items.append(
			Menu.Entry.new(
				&"players",
				"Player profile",
				who,
				"Your first result sets your player for the season."
			)
		)
	else:
		draw.append("Player|" + who)
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"tour", "World tour" if career.complete else career.event_name, note, items, draw
	)
