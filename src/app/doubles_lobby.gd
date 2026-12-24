extends RefCounted

const Menu := preload("res://src/ui/menu.gd")
const Card := preload("res://src/ui/room_card.gd")
const Pages := preload("res://src/ui/menu_pages.gd")
const Room := preload("res://src/network/four_session.gd")
const Selection := preload("res://src/players/selection.gd")
const LEVELS := Pages.Tactics.LEVELS

var seat_picker := false
var _last := []
var _vacant := PackedInt32Array()
var _menu: Menu


func _init(menu: Menu) -> void:
	_menu = menu


func choose(room: Room, action: StringName, direction: int) -> void:
	match action:
		&"ready":
			room.toggle_ready()
		&"begin":
			room.begin()
		&"seats", &"done":
			seat_picker = action == &"seats"
			refresh(room, room.side if seat_picker else 1)
		&"seat":
			var seat := _menu.selected
			if seat != room.side or room.swaps[room.side] >= 0:
				room.switch_seat(seat)
			seat_picker = false
			refresh(room, 1)
		&"reserve":
			room.toggle_cpu(_vacant[_menu.selected - 4])
		&"hand":
			room.set_profile(Selection.Roster.toggle(room.profiles[room.side], room.side))
		&"athlete":
			room.set_profile(_next_profile(room, direction))
		&"format":
			room.set_format(posmod(room.mode + direction, Pages.FORMATS.size()))
		&"lineup":
			room.set_lineup(Selection.Roster.cycle(room.division, direction))
		&"difficulty":
			room.set_level(posmod(room.level + direction, LEVELS.size()))


func _next_profile(room: Room, direction: int) -> int:
	var page: StringName = Selection.Roster.KEYS[room.division]
	return Selection.next_profile(page, room.profiles, room.side, direction)


func refresh(room: Room, focus := -1) -> void:
	if (
		room.room_code.is_empty()
		or room.host_seat < 0
		or room.profiles.size() != 4
		or not room.humans
	):
		return
	if _menu.page != &"four":
		seat_picker = false
		focus = 0
	var state := [
		room.room_code,
		room.side,
		room.host_seat,
		room.humans,
		room.cpu,
		room.ready_mask,
		room.division,
		room.mode,
		room.level,
		room.status,
		room.reconnecting,
		room.profiles.duplicate(),
		room.swaps.duplicate()
	]
	if focus < 0 and _last == state:
		return
	_last = state
	var card := Card.new()
	card.local = room.side
	card.host = room.host_seat
	card.humans = room.humans
	card.cpu = room.cpu
	card.ready = room.ready_mask
	card.division = room.division
	card.profiles = room.profiles.duplicate()
	card.summary = (
		"%s    /    %s    /    %s CPU"
		% [Selection.Roster.LINEUPS[room.division], Pages.FORMATS[room.mode], LEVELS[room.level]]
	)
	card.notice = _notice(room)
	_menu.room = card
	_menu.show_page(
		&"four",
		"Room " + room.room_code,
		"Share the invite link. Open seats fill with CPU.",
		_seat_rows(room) if seat_picker else _rows(room),
		PackedStringArray(),
		_menu.selected if focus < 0 else focus
	)


func _notice(room: Room) -> String:
	if room.reconnecting:
		return "Connection lost. Checking the room…"
	if not room.status.is_empty():
		return room.status
	var from := room.swaps.find(room.side)
	if from >= 0:
		return Card.PLAYERS[from] + " wants to swap. Select their seat to accept."
	if room.humans == 1 << room.side:
		return "Invite at least one other player to start."
	if room.ready_mask == room.humans:
		return "Everyone is ready. The host can start the match."
	return "Ready up when you’re happy with the teams."


func _rows(room: Room) -> Array[Menu.Entry]:
	var host := room.host_seat == room.side
	var ready := bool(room.ready_mask & (1 << room.side))
	var launch := (
		host and ready and room.humans == room.ready_mask and room.humans != 1 << room.side
	)
	var items: Array[Menu.Entry] = [
		Menu.Entry.new(
			&"begin" if launch else &"ready",
			"Start match" if launch else ("Cancel ready" if ready else "Ready up")
		),
		Menu.Entry.new(
			&"seats",
			"Choose seat",
			Card.TEAMS[room.side % 2] + "  /  " + Card.PLAYERS[room.side],
			"Move teams, swap places or manage CPU seats."
		),
		Menu.Entry.new(
			&"athlete",
			"Player",
			Selection.Roster.player(room.profiles[room.side]).title,
			"Named athletes can only play in one seat.",
			true
		)
	]
	items.append(
		Menu.Entry.new(
			&"hand",
			"Racket hand",
			Selection.Roster.hand_name(room.profiles[room.side], room.side),
			"",
			true
		)
	)
	if host:
		items.append(Pages.lineup_entry(&"lineup", room.division))
		items.append(
			Menu.Entry.new(
				&"format", "Format", Pages.FORMATS[room.mode], Pages.FORMAT_TIPS[room.mode], true
			)
		)
		items.append(Menu.Entry.new(&"difficulty", "CPU difficulty", LEVELS[room.level], "", true))
	items.append(Menu.Entry.new(&"copy_invite", "Copy invite link"))
	items.append(Menu.Entry.new(&"cancel", "Leave room"))
	return items


func _seat_rows(room: Room) -> Array[Menu.Entry]:
	var rows: Array[Menu.Entry] = []
	for id in 4:
		var value := "Move here"
		if id == room.side:
			value = "Cancel swap" if room.swaps[id] >= 0 else "You"
		elif room.humans & (1 << id):
			value = "Accept swap" if room.swaps[id] == room.side else "Request swap"
		elif room.cpu & (1 << id):
			value = "CPU seat"
		rows.append(Menu.Entry.new(&"seat", Card.TEAMS[id % 2] + " / " + Card.PLAYERS[id], value))
	_vacant.clear()
	if room.host_seat == room.side:
		for id in 4:
			if room.humans & (1 << id):
				continue
			_vacant.append(id)
			var value := "CPU" if room.cpu & (1 << id) else "Open"
			rows.append(
				Menu.Entry.new(
					&"reserve",
					Card.PLAYERS[id] + " seat",
					value,
					"Reserve an empty seat for the CPU or reopen it.",
					true
				)
			)
	rows.append(Menu.Entry.new(&"done", "Back"))
	return rows
