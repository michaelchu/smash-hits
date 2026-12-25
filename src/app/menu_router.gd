extends RefCounted

const Lobby := preload("res://src/app/lobby.gd")
const Options := preload("res://src/app/options.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const Menu := preload("res://src/ui/menu.gd")

const LOBBY_ACTIONS := [
	&"online_singles",
	&"lan",
	&"online_doubles",
	&"create_room",
	&"join_room",
	&"code",
	&"open_room",
	&"enter_room",
	&"dual",
	&"local",
	&"devices",
	&"pair_format",
	&"local_lineup",
	&"swap_keys",
	&"host",
	&"join",
	&"bind",
	&"address",
	&"listen",
	&"connect",
	&"cancel"
]

var menu: Menu
var lobby: Lobby
var options: Options
var _help_origin := &""


func _init(rooms: Lobby, settings: Options) -> void:
	lobby = rooms
	menu = lobby.menu
	options = settings


## Handle navigation that stays inside the menus. Court transitions belong to Game.
func route(id: StringName, direction: int) -> bool:
	if id == &"copy_invite":
		lobby.copy_invite()
		return true
	if menu.page == &"four" and id != &"cancel":
		if id == &"back" and not lobby.doubles.seat_picker:
			lobby.choose(&"cancel", 1)
		else:
			lobby.doubles.choose(
				lobby.link as Lobby.Four.Room, &"done" if id == &"back" else id, direction
			)
		return true
	match id:
		&"play", &"practice", &"solo", &"free", &"locals":
			Pages.branch(menu, id)
		&"local_singles", &"together", &"versus":
			lobby.local_mode = (
				[&"local_singles", &"together", &"versus"].find(id) as Lobby.LocalMode
			)
			lobby.choose(&"local", 1)
		var action when action in LOBBY_ACTIONS:
			lobby.choose(id, direction)
		&"settings":
			Pages.settings(menu, options, 0)
		&"help":
			_help_origin = menu.page
			Pages.help(menu)
		&"back":
			return _back()
		_:
			return false
	return true


func _back() -> bool:
	if menu.page == &"help" and _help_origin in [&"local", &"dual"]:
		lobby.choose(_help_origin, 1)
		return true
	match menu.page:
		&"home":
			return true
		&"solo", &"locals", &"multiplayer":
			var from := menu.page
			Pages.branch(menu, &"play")
			for i in menu.rows.size():
				if menu.rows[i].id == from:
					menu.selected = i
		&"training", &"free":
			Pages.branch(menu, &"practice", int(menu.page == &"training"))
		&"local", &"dual":
			Pages.branch(menu, &"locals", lobby.local_mode)
		&"host", &"join", &"connecting", &"disconnected":
			lobby.choose(&"cancel", 1)
		&"create_room", &"join_room", &"lan", &"singles_online", &"doubles_online":
			lobby.choose(&"cancel", 1)
		_:
			return false
	return true
