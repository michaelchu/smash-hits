extends RefCounted

## Opening setup menus never creates a socket. Creating a room, joining by
## code or opening an invite link starts the connection.
enum LocalMode { SINGLES, TOGETHER, VERSUS }
const MODES := ["Singles", "Doubles together", "Doubles versus"]
const MODE_TIPS := [
	"One player on each side.", "Both players face a CPU pair.", "Each player has a CPU partner."
]
const Selection := preload("res://src/players/selection.gd")
const Menu := preload("res://src/ui/menu.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const SessionBase := preload("res://src/network/session_base.gd")
const Session := preload("res://src/network/session.gd")
const Four := preload("res://src/app/doubles_lobby.gd")
const Board := preload("res://src/simulation/scoreboard.gd")

var local_mode := LocalMode.SINGLES
var division := Selection.Roster.Pair.MEN
var swapped := false
var selection := Selection.new()
var local_profiles: PackedInt32Array:
	get:
		return local_roster().slice(0, 2)
var menu: Menu
var doubles: Four
var athlete := 0
var link: SessionBase
var format := Board.Format.QUICK
var address := Session.LOCAL
var port := Session.PORT
var code := ""
var _four := false
var _copy_success: JavaScriptObject
var _copy_failure: JavaScriptObject
var _local := PackedStringArray()
var _replace := true


func _init(overlay: Menu) -> void:
	menu = overlay
	doubles = Four.new(menu)


func show(focus := 0) -> void:
	close()
	code = ""
	_four = false
	menu.trail = "HOME   /   QUICK MATCH"
	var items: Array[Menu.Entry] = [
		Menu.Entry.new(&"online_singles", "Singles", "2 players"),
		Menu.Entry.new(&"online_doubles", "Doubles", "2–4 players")
	]
	if not menu.browser:
		items.append(Menu.Entry.new(&"lan", "Local network singles", "LAN"))
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"multiplayer",
		"Online multiplayer",
		"Choose a match type.",
		items,
		PackedStringArray(),
		focus
	)


func show_singles(page: StringName, focus := 0) -> void:
	var lan := page == &"lan"
	var items: Array[Menu.Entry] = []
	if lan:
		items.append(Menu.Entry.new(&"host", "Host a match"))
		items.append(Menu.Entry.new(&"join", "Join a match"))
	else:
		items.append(Menu.Entry.new(&"create_room", "Create room"))
		items.append(Menu.Entry.new(&"join_room", "Join room"))
	items.append(
		Menu.Entry.new(
			&"online_player", "Your player", _player_name(), "Choose your online athlete.", true
		)
	)
	items.append(
		Menu.Entry.new(
			&"online_hand",
			"Racket hand",
			Selection.Roster.hand_name(athlete) if athlete else "Auto · Near R / Far L",
			"Default uses right on the near side and left on the far side.",
			true
		)
	)
	items.append(Menu.Entry.new(&"cancel", "Back"))
	menu.show_page(
		page,
		"LAN singles" if lan else "Online singles",
		"Play on the same local network." if lan else "Create a private match or join with a code.",
		items,
		PackedStringArray(),
		focus
	)


func local_pair() -> Selection.Roster.Pair:
	return Selection.Roster.Pair.OPEN if local_mode == LocalMode.SINGLES else division


func local_key() -> StringName:
	return &"local_singles" if local_mode == LocalMode.SINGLES else Selection.LOCAL[division]


func local_roster() -> PackedInt32Array:
	var key := local_key()
	if selection.saved.has(key):
		return selection.players(key)
	var ids := selection.players(&"multiplayer")
	ids.resize(Selection.count(key))
	for i in 2:
		if not Selection.allowed(key, i, ids[i]):
			ids[i] = 0
	return ids


func local_index(seat: int) -> int:
	return 3 - seat if local_mode == LocalMode.TOGETHER and seat in [1, 2] else seat


func court_roster() -> PackedInt32Array:
	var ids := local_roster()
	var seats := PackedInt32Array()
	for seat in ids.size():
		seats.append(ids[local_index(seat)])
	return seats


func change_local(player: int, direction: int, hand := false) -> void:
	var ids := local_roster()
	ids[player] = (
		Selection.Roster.toggle(ids[player], local_index(player))
		if hand
		else Selection.next_profile(local_key(), ids, player, direction)
	)
	selection.saved[local_key()] = ids
	_keyboard(menu.selected, menu.page == &"dual")


func choose(action: StringName, direction: int) -> void:
	if (
		menu.browser
		and action in [&"lan", &"host", &"bind", &"join", &"address", &"listen", &"connect"]
	):
		return
	match action:
		&"local", &"dual":
			_keyboard(0, action == &"dual")
		&"local_lineup":
			division = Selection.Roster.cycle(division, direction)
			_keyboard(menu.selected, menu.page == &"dual")
		&"devices":
			_keyboard(menu.selected, menu.page != &"dual")
		&"swap_keys":
			swapped = not swapped
			_keyboard(menu.selected, menu.page == &"dual")
		&"first_keys", &"second_keys":
			change_local(int(action == &"second_keys") ^ int(swapped), direction)
		&"lan", &"online_singles":
			_four = false
			code = ""
			menu.trail = "PLAY   /   ONLINE MULTIPLAYER"
			show_singles(&"lan" if action == &"lan" else &"singles_online")
		&"online_doubles":
			menu.trail = "PLAY   /   ONLINE MULTIPLAYER"
			_four = true
			code = ""
			menu.show_page(
				&"doubles_online",
				"Online doubles",
				"Play with friends. Open seats fill with CPU.",
				[
					Menu.Entry.new(
						&"open_room", "Create room", "", "Invite friends and choose the teams."
					),
					Menu.Entry.new(
						&"join_room", "Join room", "", "Enter the host’s six-character code."
					),
					Menu.Entry.new(&"cancel", "Back")
				]
			)
		&"create_room":
			_create_room(0)
		&"join_room":
			_join_room()
		&"code":
			if direction != 0:
				_open_room(false)
			elif menu.touch and OS.has_feature("web"):
				var browser := JavaScriptBridge.get_interface("window")
				var entered: Variant = browser.prompt("Enter the six-character room code", code)
				if entered is String:
					var value := String(entered).strip_edges().to_upper()
					if value.is_empty() or Session.valid_code(value):
						code = value
						_join_room()
					else:
						_join_room("Use six letters or digits except I, O, 1 and 0.")
		&"open_room", &"enter_room":
			_open_room(action == &"open_room")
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
			if menu.page in [&"local", &"dual"]:
				_keyboard(menu.selected, menu.page == &"dual")
			elif menu.page == &"create_room":
				_create_room(menu.selected)
			elif menu.page == &"host":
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
			var pair := Session.new()
			link = pair
			var result := (
				pair.host(11, format, port, address, athlete)
				if action == &"listen"
				else pair.join(address, port, athlete)
			)
			if result != OK:
				problem(link.status)
				return
			menu.show_page(
				&"connecting",
				"Multiplayer",
				link.status,
				[Menu.Entry.new(&"cancel", "Cancel")],
				PackedStringArray(["Address|" + address, "TCP port|" + str(pair.port)])
			)
		&"cancel":
			var joining := menu.page in [&"join", &"join_room"]
			close()
			match menu.page:
				&"host", &"join":
					choose(&"lan", 1)
					menu.selected = int(joining)
				&"join_room", &"create_room", &"four":
					choose(&"online_doubles" if _four else &"online_singles", 1)
					menu.selected = int(joining)
				_:
					show(maxi(0, [&"singles_online", &"doubles_online", &"lan"].find(menu.page)))


func _player_name() -> String:
	return Session.Lockstep.Roster.player(athlete).title


func _create_room(index: int) -> void:
	(
		menu
		. show_page(
			&"create_room",
			"Create room",
			"Online singles     /     " + _player_name(),
			[
				Menu.Entry.new(
					&"open_room", "Create room", "", "Copy an invite link after the room opens."
				),
				Menu.Entry.new(
					&"pair_format", "Format", Pages.FORMATS[format], Pages.FORMAT_TIPS[format], true
				),
				Menu.Entry.new(&"cancel", "Back"),
			],
			PackedStringArray(),
			index
		)
	)


func _join_room(warning := "") -> void:
	var field := Menu.Entry.new(
		&"code",
		"Room code",
		code,
		(
			"Tap to enter the six-character code."
			if menu.touch
			else "Type the six-character code and press Enter."
		)
	)
	field.warning = warning
	field.editable = true
	var connect_button := Menu.Entry.new(&"enter_room", "Connect")
	connect_button.disabled = not Session.valid_code(code)
	menu.show_page(
		&"join_room",
		"Join room",
		("Online doubles" if _four else "Online singles") + "     /     " + _player_name(),
		[field, connect_button, Menu.Entry.new(&"cancel", "Back")]
	)


static func invite_url(base: String, room_code: String) -> String:
	return base + "join/" + room_code


func join_invite(fragment: String) -> void:
	var parts := fragment.split("/")
	if (
		parts.size() != 3
		or parts[0] != "#join"
		or parts[1] not in ["singles", "doubles"]
		or not Session.valid_code(parts[2])
	):
		problem("Invalid invite link. Ask for a new link or enter a room code.")
		return
	menu.trail = "PLAY   /   ONLINE MULTIPLAYER"
	_four = parts[1] == "doubles"
	code = parts[2]
	_open_room(false)


static func _room_url(four := false) -> String:
	var path := "/doubles" if four else "/rooms"
	if not OS.has_feature("web"):
		return "wss://smash-hits.fly.dev" + path
	var location := JavaScriptBridge.get_interface("location")
	var host := String(location.host)
	return ("wss://" if location.protocol == "https:" else "ws://") + host + path


func _open_room(create: bool) -> void:
	if not create and not Session.valid_code(code):
		_join_room("Enter all six characters to join the room.")
		return
	close()
	link = Four.Room.new() if _four else Session.new()
	if link.open_room(_room_url(_four), "" if create else code, format, athlete) != OK:
		problem(link.status)
		return
	refresh_room()


func refresh_room() -> void:
	if link is Four.Room:
		if menu.page not in [&"connecting", &"four"]:
			menu.show_page(
				&"connecting",
				"Online doubles",
				"Connecting…",
				[Menu.Entry.new(&"cancel", "Cancel")]
			)
		doubles.refresh(link)
		return
	var invitation := link.side == 0 and not link.room_code.is_empty()
	var title := "Room " + link.room_code if invitation else "Online singles"
	if menu.heading == title and menu.subtitle == link.status:
		return
	var details := PackedStringArray()
	var actions: Array[Menu.Entry] = []
	if invitation:
		actions.append(Menu.Entry.new(&"copy_invite", "Copy invite link"))
		details.append("Send the invite link to a friend to start.")
		details.append("Format|" + Pages.FORMATS[format])
	actions.append(Menu.Entry.new(&"cancel", "Cancel"))
	menu.show_page(&"connecting", title, link.status, actions, details)


func copy_invite() -> void:
	if not link or not Session.valid_code(link.room_code):
		return
	var room_code := link.room_code
	var base := "https://smash-hits.fly.dev/"
	if OS.has_feature("web"):
		var location := JavaScriptBridge.get_interface("location")
		base = String(location.origin) + "/"
	var invite := invite_url(base, room_code)
	if OS.has_feature("web"):
		var navigator := JavaScriptBridge.get_interface("navigator")
		if navigator.clipboard == null:
			_copy_result([], room_code, false)
			return
		_copy_success = JavaScriptBridge.create_callback(_copy_result.bind(room_code, true))
		_copy_failure = JavaScriptBridge.create_callback(_copy_result.bind(room_code, false))
		navigator.clipboard.writeText(invite).then(_copy_success, _copy_failure)
	else:
		DisplayServer.clipboard_set(invite)
		_copy_result([], room_code, DisplayServer.clipboard_get() == invite)


func _copy_result(_args: Array, invite: String, success: bool) -> void:
	if not link or link.room_code != invite:
		return
	for row in menu.rows:
		if row.id == &"copy_invite":
			row.value = "Copied!" if success else "Copy failed"
			menu.queue_redraw()


func _keyboard(index: int, dual := false) -> void:
	menu.swapped_keys = swapped
	menu.partners = local_mode == LocalMode.TOGETHER
	var items: Array[Menu.Entry] = [
		(
			Menu.Entry.new(&"pair_keys", "Pair keyboards")
			if dual
			else Menu.Entry.new(&"start_local", "Start match")
		),
		Menu.Entry.new(
			&"pair_format", "Format", Pages.FORMATS[format], Pages.FORMAT_TIPS[format], true
		),
	]
	if local_mode != LocalMode.SINGLES:
		items.insert(1, Pages.lineup_entry(&"local_lineup", division))
	if not menu.browser and OS.has_feature("macos"):
		items.append(
			Menu.Entry.new(
				&"devices",
				"Controls",
				"Two keyboards" if dual else "Shared keyboard",
				"Pair two devices or share one keyboard.",
				true
			)
		)
	items.append(Menu.Entry.new(&"help", "How to play"))
	items.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"dual" if dual else &"local",
		MODES[local_mode],
		MODE_TIPS[local_mode],
		items,
		PackedStringArray(),
		index
	)
	menu.trail = "PLAY   /   LOCAL MULTIPLAYER"
	var labels := PackedStringArray(["Player 1", "Player 2"])
	if local_mode != LocalMode.SINGLES:
		labels.insert(1 if menu.partners else 2, "CPU")
		labels.append("CPU")
	for seat in labels.size():
		if labels[seat] == "CPU":
			continue
		var player := local_index(seat)
		var device := player ^ int(swapped)
		var keys := "Keyboard %d" % (device + 1) if dual else ("WASD" if device == 0 else "Arrows")
		labels[seat] = "P%d   ·   %s" % [player + 1, keys]
	menu.show_cards(court_roster(), labels, local_pair())
	menu.cards.local = true
	menu.cards.rules = Pages.FORMAT_TIPS[format]
	menu.cards.opposition = MODE_TIPS[local_mode]


func _host(index: int) -> void:
	(
		menu
		. show_page(
			&"host",
			"Host a match",
			"Use a trusted private network. One guest can join.",
			[
				Menu.Entry.new(
					&"bind",
					"Address",
					address,
					(
						"This device only. Choose a LAN address for a guest."
						if address == Session.LOCAL
						else "Share this address with the guest on your network."
					),
					true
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


func type_field(event: InputEvent) -> bool:
	if (
		menu.page not in [&"join", &"join_room"]
		or menu.selected != 0
		or event is not InputEventKey
		or not event.pressed
	):
		return false
	if menu.page == &"join_room":
		return _type_code(event)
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


func _type_code(event: InputEventKey) -> bool:
	if event.keycode == KEY_BACKSPACE:
		code = code.left(maxi(0, code.length() - 1))
	else:
		if event.ctrl_pressed or event.meta_pressed or event.alt_pressed:
			return false
		var point := event.unicode if event.unicode else event.keycode
		if point < 32 or point > 126:
			return false
		var character := String.chr(point).to_upper()
		if character not in Session.ALPHABET:
			_join_room("Use letters and digits except I, O, 1 and 0.")
			return true
		if not event.echo:
			code = (code + character).left(6)
	_join_room()
	return true


func problem(status: String) -> void:
	close()
	if status in ["Room not found", "Doubles room not found"] and Session.valid_code(code):
		var rejected := code
		code = ""
		_join_room("Invalid room code (%s). Check with the host and try again." % rejected)
		return
	menu.show_page(&"disconnected", "Multiplayer", status, [Menu.Entry.new(&"cancel", "Back")])


func close() -> void:
	menu.room = null
	if link:
		link.close()
		link = null
