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
]


static func home(menu: Menu, selection: int) -> void:
	var items: Array[Menu.Entry] = [
		Menu.Entry.new(&"singles", "Play singles"),
		Menu.Entry.new(&"doubles", "Play doubles", "Open / Mixed"),
		Menu.Entry.new(&"training", "Training", "4 drills"),
		Menu.Entry.new(&"tour", "World tour"),
		Menu.Entry.new(&"multiplayer", "Multiplayer", "Online / Local"),
		Menu.Entry.new(&"settings", "Settings"),
		Menu.Entry.new(&"help", "How to play"),
	]
	if not menu.browser:
		items.append(Menu.Entry.new(&"quit", "Quit game"))
	menu.show_page(
		&"home", "", "COURT 01     /     INDOOR BADMINTON", items, PackedStringArray(), selection
	)


static func setup(menu: Menu, options: Options, selection: int, mode: StringName) -> void:
	var doubles := mode == &"doubles"
	var title := "Doubles" if doubles else "Singles"
	var note := "Choose your opponent and match length"
	var items: Array[Menu.Entry] = [Menu.Entry.new(&"start", "Start match")]
	if doubles:
		note = "You wear mint. Your teammate wears blue."
		items.append(
			Menu.Entry.new(
				&"mixed",
				"Lineup",
				"Mixed" if options.mixed else "Open",
				"Mixed pairs one woman and one man on each team.",
				true
			)
		)
		if options.mixed:
			title = "Mixed doubles"
			if options.play_as_woman:
				note = "You wear blue. Your teammate wears mint."
			items.append(
				Menu.Entry.new(
					&"play_as_woman",
					"Play as",
					"Woman   /   Blue" if options.play_as_woman else "Man   /   Mint",
					"Both partners rotate. Profiles influence coverage.",
					true
				)
			)
	var roster := options.lineup(mode)
	items.append(
		Menu.Entry.new(
			&"format", "Format", FORMATS[options.format], FORMAT_TIPS[options.format], true
		)
	)
	if not roster[1] or (doubles and not roster[3]):
		var label := "Opponents" if doubles else "Opponent"
		if doubles and (roster[1] or roster[3]):
			label = "Classic rival"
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
	if not doubles and roster[1]:
		note = "%s   vs   %s" % [you, rival]
	items.append(Menu.Entry.new(&"players", "Players", you, "Choose an athlete for each position."))
	items.append(
		Menu.Entry.new(
			&"practice_rally",
			"Practice rally",
			"No score",
			"Keep the shuttle going. Beat your longest rally."
		)
	)
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(mode, title, note, items, PackedStringArray(), selection)


static func pause(menu: Menu, replay: bool, allow_restart: bool) -> void:
	var items: Array[Menu.Entry] = [Menu.Entry.new(&"resume", "Resume")]
	if replay:
		items.append(Menu.Entry.new(&"replay", "Instant replay"))
	if allow_restart:
		items.append(Menu.Entry.new(&"restart", "Restart"))
	items.append(Menu.Entry.new(&"settings", "Settings"))
	items.append(Menu.Entry.new(&"help", "How to play"))
	items.append(Menu.Entry.new(&"home", "Main menu"))
	menu.show_page(&"pause", "Paused", "COURT 01", items)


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
					&"keys",
					"Key hints",
					_state(options.keys),
					"Show the control strip during a rally.",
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


static func dual_controls() -> PackedStringArray:
	return PackedStringArray(
		[
			"Both players|Same keys on each keyboard",
			"Move and aim|WASD     •     Shift to sprint",
			"Serve or hit|Space tap flick, hold high  •  K short",
			"Clear, drop, smash|J     K     L",
			"Drive, slice|I     O",
			"Esc|Pause, replay or restart"
		]
	)


static func shared_controls(browser := false) -> PackedStringArray:
	return PackedStringArray(
		[
			"Controls|Mint     /     Gold",
			"Move and aim|WASD     /     Arrow keys",
			"Deep, short|W  S     /     " + ("Down  Up" if browser else "↓  ↑"),
			"Serve or hit|Space     /     Enter",
			"Clear, drop, smash|F  G  H     /     J  K  L",
			"Drive, slice|R  T     /     I  O",
			"Sprint|C     /     N"
		]
	)


static func help(menu: Menu, mode: StringName = &"") -> void:
	var pause_key := "P or Esc" if menu.browser else "Esc"
	if mode == &"dual":
		menu.show_page(
			&"help",
			"Two keyboards",
			"Hold any shot key to aim. Release on mint.",
			[Menu.Entry.new(&"back", "Back")],
			dual_controls()
		)
		return
	if mode == &"local":
		var keys := shared_controls(menu.browser)
		keys.append("Short serve|G     /     K")
		keys.append(pause_key + "|Pause for replay, settings or restart")
		menu.show_page(
			&"help",
			"Two players",
			"Hold any shot key to aim. Release on mint.",
			[Menu.Entry.new(&"back", "Back")],
			keys
		)
		return
	var replay := "T  /  R|Instant replay  /  Restart"
	if mode == &"tour":
		replay = "T|Instant replay"
	(
		menu
		. show_page(
			&"help",
			"How to play",
			"Hold any shot key to aim. Release on mint.",
			[Menu.Entry.new(&"back", "Back")],
			PackedStringArray(
				[
					"Space  /  K|Tap flick, hold 0.5s high  /  Short",
					"Space in rallies|Automatic shot selection",
					"WASD  /  Shift|Move  /  Sprint",
					"Aim with WASD|A D left/right, W S deep/short",
					"Ring colors|Green attack, yellow net, orange safe",
					"J  /  K|Clear or lift  /  Drop or net shot",
					"L|Smash / Auto jump on high returns",
					"I  /  O|Flat drive  /  Slice",
					"M  /  " + pause_key + "|Mute  /  Pause and settings",
					replay,
				]
			)
		)
	)


static func training(menu: Menu, speed_index := 0, selection := 0, id := 0) -> void:
	var rows: Array[Menu.Entry] = []
	for i in Training.LABELS.size():
		rows.append(Menu.Entry.new(&"drill", Training.LABELS[i], Training.KEYS[i], DRILL_TIPS[i]))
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
		"Training",
		"Eight feeds. Tap on mint to play the shot.",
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
