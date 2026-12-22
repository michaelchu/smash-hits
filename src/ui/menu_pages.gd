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
	"Meet the shuttle early and attack with L.",
	"Move side to side and clear diagonally with J.",
]


static func home(menu: Menu, selection: int) -> void:
	(
		menu
		. show_page(
			&"home",
			"",
			"COURT 01     /     INDOOR BADMINTON",
			[
				Menu.Entry.new(&"singles", "Play singles"),
				Menu.Entry.new(&"doubles", "Play doubles"),
				Menu.Entry.new(&"training", "Training", "4 drills"),
				Menu.Entry.new(&"tour", "World tour"),
				Menu.Entry.new(&"multiplayer", "Multiplayer"),
				Menu.Entry.new(&"settings", "Settings"),
				Menu.Entry.new(&"help", "How to play"),
				Menu.Entry.new(&"quit", "Quit game"),
			],
			PackedStringArray(),
			selection
		)
	)


static func setup(menu: Menu, options: Options, selection: int, mode: StringName) -> void:
	var doubles := mode == &"doubles"
	var note := (
		"Your teammate wears blue. You play in mint."
		if doubles
		else "Choose your opponent and match length"
	)
	(
		menu
		. show_page(
			mode,
			"Doubles" if doubles else "Singles",
			note,
			[
				Menu.Entry.new(&"start", "Start match"),
				Menu.Entry.new(
					&"format", "Format", FORMATS[options.format], FORMAT_TIPS[options.format], true
				),
				Menu.Entry.new(
					&"style",
					"Opponents" if doubles else "Opponent",
					Tactics.STYLES[options.style],
					STYLE_TIPS[options.style],
					true
				),
				Menu.Entry.new(
					&"difficulty",
					"Difficulty",
					Tactics.LEVELS[options.difficulty],
					(
						"Opponents only. Your partner plays at Normal."
						if doubles
						else "Changes reaction time, positioning and accuracy."
					),
					true
				),
				Menu.Entry.new(&"back", "Back"),
			],
			PackedStringArray(),
			selection
		)
	)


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
	(
		menu
		. show_page(
			&"settings",
			"Settings",
			"Saved on this Mac",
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


static func shared_controls() -> PackedStringArray:
	return PackedStringArray(
		[
			"Controls|Mint     /     Gold",
			"Move and aim|WASD     /     Arrow keys",
			"Deep, short|W  S     /     ↓  ↑",
			"Serve or hit|Space     /     Enter",
			"Clear, drop, smash|F  G  H     /     J  K  L",
			"Drive, slice|R  T     /     I  O",
			"Sprint, jump|C  V     /     N  B"
		]
	)


static func help(menu: Menu, mode: StringName = &"") -> void:
	if mode == &"local":
		var keys := shared_controls()
		keys.append("Short serve|G     /     K")
		keys.append("Esc|Pause for replay, settings or restart")
		menu.show_page(
			&"help",
			"Two players",
			"Hold Hit to charge, aim and release to swing.",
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
			"Move into the ring. Hold Space to plant and aim.",
			[Menu.Entry.new(&"back", "Back")],
			PackedStringArray(
				[
					"Space  /  K|High serve or receive  /  Short serve",
					"Space in rallies|Tap to hit or release on mint",
					"WASD  /  Shift|Move  /  Sprint",
					"Aim with WASD|A D left/right, W S deep/short",
					"Ring colors|Green attack, yellow net, orange safe",
					"J  /  K|Clear or lift  /  Drop or net shot",
					"L  /  U|Smash a high shuttle  /  Jump",
					"I  /  O|Flat drive  /  Slice",
					"M  /  Esc|Mute  /  Pause and settings",
					replay,
				]
			)
		)
	)


static func training(menu: Menu, speed_index := 0, selection := 0) -> void:
	var rows: Array[Menu.Entry] = []
	for i in Training.LABELS.size():
		rows.append(Menu.Entry.new(&"drill", Training.LABELS[i], Training.KEYS[i], DRILL_TIPS[i]))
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
		"Eight feeds. Swing as the bar reaches mint.",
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
	menu.show_page(
		&"tour",
		"World tour" if career.complete else career.event_name,
		note,
		[
			first,
			Menu.Entry.new(&"bracket", "Draw"),
			Menu.Entry.new(&"standings", "Standings"),
			Menu.Entry.new(&"back", "Back")
		],
		draw
	)
