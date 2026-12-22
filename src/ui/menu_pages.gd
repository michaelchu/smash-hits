extends RefCounted

const Menu := preload("res://src/ui/menu.gd")
const Item := Menu.Entry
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
	menu.show_page(&"home", "", "COURT 01     /     INDOOR BADMINTON", [
		Item.new(&"singles", "Play singles"),
		Item.new(&"doubles", "Play doubles"),
		Item.new(&"training", "Training", "4 drills"),
		Item.new(&"tour", "World tour"),
		Item.new(&"multiplayer", "Multiplayer"),
		Item.new(&"settings", "Settings"),
		Item.new(&"help", "How to play"),
		Item.new(&"quit", "Quit game"),
	], PackedStringArray(), selection)


static func setup(menu: Menu, options: Options, selection: int, mode: StringName) -> void:
	var doubles := mode == &"doubles"
	var note := "Your teammate wears blue. You play in mint." if doubles else "Choose your opponent and match length"
	menu.show_page(mode, "Doubles" if doubles else "Singles", note, [
		Item.new(&"start", "Start match"),
		Item.new(&"format", "Format", FORMATS[options.format], FORMAT_TIPS[options.format], true),
		Item.new(&"style", "Opponents" if doubles else "Opponent", Tactics.STYLES[options.style], STYLE_TIPS[options.style], true),
		Item.new(&"difficulty", "Difficulty", Tactics.LEVELS[options.difficulty],
			"Changes reaction time, positioning and accuracy.", true),
		Item.new(&"back", "Back"),
	], PackedStringArray(), selection)


static func pause(menu: Menu, replay: bool, allow_restart: bool) -> void:
	var items: Array[Item] = [Item.new(&"resume", "Resume")]
	if replay:
		items.append(Item.new(&"replay", "Instant replay"))
	if allow_restart:
		items.append(Item.new(&"restart", "Restart"))
	items.append(Item.new(&"settings", "Settings"))
	items.append(Item.new(&"help", "How to play"))
	items.append(Item.new(&"home", "Main menu"))
	menu.show_page(&"pause", "Paused", "COURT 01", items)


static func settings(menu: Menu, options: Options, selection: int, shared := false) -> void:
	var tip := "Show the predicted landing on the receiving side." if shared else "H toggles the incoming landing ring."
	menu.show_page(&"settings", "Settings", "Saved on this Mac", [
		Item.new(&"sound", "Sound", _state(options.sound), "M toggles sound on court.", true),
		Item.new(&"guide", "Landing guide", _state(options.guide), tip, true),
		Item.new(&"keys", "Key hints", _state(options.keys), "Show the control strip during a rally.", true),
		Item.new(&"back", "Back"),
	], PackedStringArray(), selection)


static func _state(value: bool) -> String:
	return "On" if value else "Off"


static func shared_controls() -> PackedStringArray:
	return PackedStringArray([
		"Controls|Mint     /     Gold", "Move|WASD     /     Arrow keys",
		"Aim|Q  E     /     U  P", "Serve or jump|Space     /     Enter",
		"Clear, drop, smash|F  G  H     /     J  K  L", "Drive, slice|R  T     /     I  O",
		"Sprint|C     /     N"
	])


static func help(menu: Menu, mode: StringName = &"") -> void:
	if mode == &"local":
		var keys := shared_controls()
		keys.append("Short serve|G     /     K")
		keys.append("Esc|Pause for replay, settings or restart")
		menu.show_page(&"help", "Two players", "Both players move in screen directions.",
			[Item.new(&"back", "Back")], keys)
		return
	var replay := "T  /  R|Instant replay  /  Restart"
	if mode == &"tour":
		replay = "T|Instant replay"
	menu.show_page(&"help", "How to play", "Move early, brake and swing near the shuttle.", [
		Item.new(&"back", "Back")
	], PackedStringArray([
		"Space  /  K|High serve or receive  /  Short serve",
		"WASD  /  Shift|Move  /  Sprint",
		"←   →|Aim the shot while pressing a stroke",
		"J  /  K|Clear or lift  /  Drop or net shot",
		"L  /  Space|Smash a high shuttle  /  Jump",
		"I  /  O|Flat drive  /  Slice",
		"H  /  M|Landing guide  /  Sound",
		replay,
		"Esc|Pause, settings and main menu",
	]))


static func training(menu: Menu, speed_index := 0, selection := 0) -> void:
	var rows: Array[Item] = []
	for i in Training.LABELS.size():
		rows.append(Item.new(&"drill", Training.LABELS[i], Training.KEYS[i], DRILL_TIPS[i]))
	rows.append(Item.new(&"speed", "Practice speed", Training.SPEED_LABELS[speed_index],
		"Slow down the drill to learn the timing.", true))
	rows.append(Item.new(&"back", "Back"))
	menu.show_page(&"training", "Training", "Eight feeds. Swing as the bar reaches mint.", rows,
		PackedStringArray(), selection)


static func tour(menu: Menu, career: Tour) -> void:
	var note := "Season %d     /     Rank %d     /     %d pts" % [career.season, career.rank, career.points]
	var next := career.next_match()
	var first := Item.new(&"season", "New season")
	if next:
		first = Item.new(&"fixture", "Play " + next.opponent, FORMATS[next.mode])
	var summary := career.last_result
	if summary == "":
		summary = "Results save after each match."
	var draw := PackedStringArray([career.round_name + "|" + summary])
	if next:
		draw.append("Opponent|" + Tactics.STYLES[next.style] + "   /   " + Tactics.LEVELS[next.difficulty])
	else:
		draw.append("Titles|%d     •     %d wins     •     %d losses" % [career.titles, career.wins, career.losses])
	menu.show_page(&"tour", "World tour" if career.complete else career.event_name, note, [
		first, Item.new(&"bracket", "Draw"), Item.new(&"standings", "Standings"), Item.new(&"back", "Back")
	], draw)
