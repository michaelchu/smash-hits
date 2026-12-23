extends RefCounted

## No socket is created until a player chooses Host or Connect. Addresses
## stay in memory. There is no matchmaking service or background discovery.
const Menu := preload("res://src/ui/menu.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const Session := preload("res://src/network/session.gd")
const Board := preload("res://src/simulation/scoreboard.gd")

var menu: Menu
var athlete := 0
var link: Session
var format := Board.Format.QUICK
var address := Session.LOCAL
var port := Session.PORT
var _local := PackedStringArray()
var _replace := true


func _init(overlay: Menu) -> void:
	menu = overlay


func show() -> void:
	close()
	var items: Array[Menu.Entry] = [
		Menu.Entry.new(&"local", "Share a keyboard", "", "Play together on one keyboard.")
	]
	if not menu.browser:
		items.append(
			Menu.Entry.new(&"host", "Host a match", "", "Invite a player on your private network.")
		)
		items.append(
			Menu.Entry.new(
				&"join", "Join a match", "", "Connect using the host’s local IPv4 address."
			)
		)
	var hint := (
		"Choose both players." if menu.browser else "You choose your online player and local P2."
	)
	items.append(
		Menu.Entry.new(&"players", "Players", Session.Lockstep.Roster.player(athlete).title, hint)
	)
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(&"multiplayer", "Multiplayer", "Two-player singles", items)


func choose(action: StringName, direction: int) -> void:
	if menu.browser and action not in [&"local", &"pair_format", &"cancel"]:
		return
	match action:
		&"local":
			_keyboard(0)
		&"host":
			_local = PackedStringArray([Session.LOCAL])
			for ip in IP.get_local_addresses():
				if Session.valid_address(ip) and not _local.has(ip):
					_local.append(ip)
			address = _local[0]
			_host(0)
		&"bind":
			address = _local[posmod(_local.find(address) + direction, _local.size())]
			_host(menu.selected)
		&"pair_format":
			format = posmod(format + direction, Board.Format.size()) as Board.Format
			if menu.page == &"local":
				_keyboard(menu.selected)
			else:
				_host(menu.selected)
		&"join":
			address = Session.LOCAL
			_replace = true
			_join(0)
		&"address":
			_replace = true
			# A click focuses the field. Enter advances to Connect.
			_join(0 if direction == 0 else 1)
		&"listen", &"connect":
			close()
			link = Session.new()
			var result := (
				link.host(11, format, port, address, athlete)
				if action == &"listen"
				else link.join(address, port, athlete)
			)
			if result != OK:
				problem(link.status)
				return
			menu.show_page(
				&"connecting",
				"Multiplayer",
				link.status,
				[Menu.Entry.new(&"cancel", "Cancel")],
				PackedStringArray(["Address|" + address, "TCP port|" + str(link.port)])
			)
		&"cancel":
			show()


func _keyboard(index: int) -> void:
	(
		menu
		. show_page(
			&"local",
			"Two players",
			"Shared court. Both players move in screen directions.",
			[
				Menu.Entry.new(&"start_local", "Start match"),
				Menu.Entry.new(&"pair_format", "Format", Pages.FORMATS[format], "", true),
				Menu.Entry.new(&"cancel", "Back"),
			],
			Pages.shared_controls(menu.browser),
			index
		)
	)


func _host(index: int) -> void:
	(
		menu
		. show_page(
			&"host",
			"Host a match",
			"Use a trusted private network. One guest can join.",
			[
				Menu.Entry.new(
					&"bind", "Address", address, "127.0.0.1 connects two games on this Mac.", true
				),
				Menu.Entry.new(
					&"pair_format", "Format", Pages.FORMATS[format], Pages.FORMAT_TIPS[format], true
				),
				Menu.Entry.new(&"listen", "Start hosting"),
				Menu.Entry.new(&"cancel", "Back"),
			],
			PackedStringArray(),
			index
		)
	)


func _join(index: int) -> void:
	var field := Menu.Entry.new(
		&"address", "Address", address, "Type to replace. Backspace erases a digit."
	)
	field.editable = true
	(
		menu
		. show_page(
			&"join",
			"Join a match",
			"Enter the host’s private IPv4 address.",
			[
				field,
				Menu.Entry.new(&"connect", "Connect"),
				Menu.Entry.new(&"cancel", "Back"),
			],
			PackedStringArray(),
			index
		)
	)


func type_address(event: InputEvent) -> bool:
	if (
		menu.page != &"join"
		or menu.selected != 0
		or event is not InputEventKey
		or not event.pressed
	):
		return false
	if event.keycode == KEY_BACKSPACE:
		address = address.left(maxi(0, address.length() - 1))
	elif event.unicode == 46 or (event.unicode >= 48 and event.unicode <= 57):
		if _replace:
			address = ""
		address = (address + String.chr(event.unicode)).left(15)
	else:
		return false
	_replace = false
	_join(0)
	return true


func problem(status: String) -> void:
	close()
	menu.show_page(&"disconnected", "Multiplayer", status, [Menu.Entry.new(&"cancel", "Back")])


func close() -> void:
	if link:
		link.close()
		link = null
