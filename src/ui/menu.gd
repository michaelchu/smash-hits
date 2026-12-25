extends "res://src/ui/canvas.gd"

signal chosen(action: StringName, amount: int)
signal focused

const TourDraw := preload("res://src/ui/tour_draw.gd")
const TourPanel := preload("res://src/ui/tour_panel.gd")
const Cards := preload("res://src/ui/court_cards.gd")
const Help := preload("res://src/ui/how_to_play.gd")
const RoomCard := preload("res://src/ui/room_card.gd")
const Roster := preload("res://src/players/roster.gd")
const LEFT := 66.0
const WIDTH := 468.0
const FIRST := 218.0
const ROW := 58.0


class Entry:
	var id: StringName
	var title: String
	var value: String
	var hint: String
	var adjustable: bool
	var flag := ""
	var editable := false
	var disabled := false
	var warning := ""

	func _init(key: StringName, caption: String, detail := "", tip := "", cycle := false) -> void:
		id = key
		title = caption
		value = detail
		hint = tip
		adjustable = cycle


var draw_view: TourDraw
var tour_panel: TourPanel
var room: RoomCard
var browser := OS.has_feature("web")
var touch := OS.has_feature("web") and DisplayServer.is_touchscreen_available()
var athlete_id := 0
var swapped_keys := false
var partners := false
var pair_labels := PackedStringArray()
var paired_count := -1
var page: StringName
var trail := ""
var cards := Cards.new()
var settings_saved := true
var heading: String
var subtitle: String
var rows: Array[Entry] = []
var selected := 0
var details := PackedStringArray()
var _portraits: Cards.Portraits
var _veil := GradientTexture2D.new()
var _arrival := 0.0


func _ready() -> void:
	super()
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.31, 0.42, 0.58, 1.0])
	fade.colors = PackedColorArray(
		[
			Color("051626ff"),
			Color("061727f9"),
			Color("071c2ec7"),
			Color("08203919"),
			Color("08203900")
		]
	)
	_veil.gradient = fade
	_veil.width = 512
	_veil.height = 4
	_veil.fill_to = Vector2.RIGHT


func show_cards(ids: PackedInt32Array, roles: PackedStringArray, division: Roster.Pair) -> void:
	if not _portraits:
		_portraits = Cards.Portraits.new()
		add_child(_portraits)
	_portraits.configure(ids, division)
	cards.ids = ids
	cards.roles = roles
	cards.portraits = _portraits


func show_page(
	id: StringName,
	title: String,
	note: String,
	items: Array[Entry],
	lines := PackedStringArray(),
	focus_index := 0
) -> void:
	if page != id:
		_arrival = 0.0
	cards = Cards.new()
	draw_view = null
	tour_panel = null
	page = id
	heading = title
	subtitle = note
	rows = items
	selected = clampi(focus_index, 0, rows.size() - 1)
	details = lines
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	if visible and tour_panel and tour_panel.advance(delta):
		queue_redraw()
	if visible and _arrival < 1.0:
		_arrival = minf(1.0, _arrival + delta * 6.5)
		queue_redraw()


func _spacing() -> float:
	if page in [&"play", &"practice"]:
		return 106.0
	return 45.0 if rows.size() >= 10 else (49.0 if rows.size() >= 9 else ROW)


func _row_y() -> float:
	if page == &"pairing" and paired_count >= 0:
		return FIRST + 212
	if page in [&"players", &"international", &"partnerships"]:
		return 480.0
	return FIRST + (details.size() * 42.0 + 23.0 if not details.is_empty() else 0.0)


func _select(index: int) -> void:
	if index != selected:
		selected = index
		focused.emit()
		queue_redraw()


func _move_selection(direction: int) -> void:
	for offset in range(1, rows.size() + 1):
		var index := posmod(selected + offset * direction, rows.size())
		if not rows[index].disabled:
			_select(index)
			return


## Browsers can consume Escape when leaving fullscreen.
func cancel_requested(event: InputEvent) -> bool:
	return (
		event.is_action_pressed(&"ui_cancel")
		or (
			browser
			and event is InputEventKey
			and event.pressed
			and not event.echo
			and event.get_modifiers_mask() == 0
			and event.physical_keycode == KEY_P
		)
	)


func _scroll_list(event: InputEvent) -> bool:
	if (
		event is InputEventMouseButton
		and event.pressed
		and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]
	):
		if page == &"standings":
			chosen.emit(&"list_page", 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
			return true
		for row in rows:
			if row.id == &"list_page":
				chosen.emit(row.id, 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
				return true
	return false


func handle(event: InputEvent) -> void:
	# Use the same hit regions for taps, cards and clicks. Web mouse emulation
	# is disabled so one tap cannot activate a row on the next page too.
	if event is InputEventScreenTouch:
		if not event.pressed or event.canceled:
			return
		touch = true
		if page == &"standings" and event.position.y >= size.y - 57:
			chosen.emit(&"list_page", -1 if event.position.x < size.x / 2 else 1)
			return
		var click := InputEventMouseButton.new()
		click.position = event.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		event = click
	if visible and draw_view:
		if not (
			event is InputEventKey
			or event is InputEventMouseButton
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			return
		var action := &"back" if cancel_requested(event) else draw_view.input(event)
		if action:
			chosen.emit(action, 1)
		queue_redraw()
		return
	_handle_menu_input(event)


func _handle_menu_input(event: InputEvent) -> void:
	if (
		not visible
		or rows.is_empty()
		or _scroll_list(event)
		or (not cards.ids.is_empty() and _card_input(event))
	):
		return
	if event is InputEventMouse:
		var at: Vector2 = event.position
		if page == &"help":
			if (
				event is InputEventMouseButton
				and event.pressed
				and event.button_index == MOUSE_BUTTON_LEFT
				and Help.BACK.has_point(at)
			):
				chosen.emit(&"back", 0)
			return
		var row := floori((at.y - _row_y()) / _spacing())
		if (
			row < 0
			or row >= rows.size()
			or at.x < LEFT
			or at.x > LEFT + WIDTH
			or rows[row].disabled
		):
			return
		_select(row)
		if (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		):
			if rows[row].editable:
				chosen.emit(rows[row].id, 0)
				return
			var back := rows[row].adjustable and at.x < LEFT + WIDTH - 36 and at.x > LEFT + 204
			chosen.emit(rows[row].id, -1 if back else 1)
		return
	# Space belongs to the native device pairing handshake, even when mapped to ui_accept.
	if page == &"pairing" and event is InputEventKey and event.keycode == KEY_SPACE:
		return
	if cancel_requested(event):
		chosen.emit(&"back", 0)
	elif event.is_action_pressed(&"ui_down", true):
		_move_selection(1)
	elif event.is_action_pressed(&"ui_up", true):
		_move_selection(-1)
	elif event.is_action_pressed(&"ui_accept") and not rows[selected].disabled:
		chosen.emit(rows[selected].id, 1)
	elif page == &"standings" and not rows[selected].adjustable:
		if event.is_action_pressed(&"ui_left", true):
			chosen.emit(&"list_page", -1)
		elif event.is_action_pressed(&"ui_right", true):
			chosen.emit(&"list_page", 1)
	elif rows[selected].adjustable and not rows[selected].disabled:
		if event.is_action_pressed(&"ui_left", true):
			chosen.emit(rows[selected].id, -1)
		elif event.is_action_pressed(&"ui_right", true):
			chosen.emit(rows[selected].id, 1)


func _draw() -> void:
	if rows.is_empty():
		return
	if page == &"help":
		Help.draw(self, browser, swapped_keys, partners)
		return
	var fade := 1.0 - pow(1.0 - _arrival, 3.0)
	draw_texture_rect(_veil, Rect2(Vector2.ZERO, size), false)
	if draw_view:
		draw_view.draw(self)
		return
	draw_set_transform(Vector2(-18.0 * (1.0 - fade), 0.0))
	if page == &"home":
		wordmark(LEFT, 139, 56)
	else:
		wordmark(LEFT, 69, 22)
		label(trail, 300, 67, 15, MINT, bold)
		if not cards.ids.is_empty():
			cards.draw(self)
		label(heading, LEFT, 144, TourPanel.fit(self, heading, 720, 45, italic), PAPER, italic)
	label(subtitle, LEFT + 2, 182, 18, SOFT)
	if page in [&"players", &"international", &"partnerships"]:
		_ratings()
	if tour_panel:
		tour_panel.draw(self, selected)
	if page == &"four" and room:
		room.draw(self)
	if page == &"pairing" and paired_count >= 0:
		_pairing_cards()
	var y := FIRST
	var column := 150.0
	for entry: String in details:
		if entry.contains("|"):
			column = maxf(column, measure(entry.get_slice("|", 0), 17, bold) + 20)
	for entry: String in details:
		var data := entry.split("|", true, 1)
		if data.size() == 2:
			label(data[0], LEFT + 3, y + 26, 17, MINT, bold)
			label(data[1], LEFT + column, y + 26, 17, PAPER)
		else:
			var mine := entry.contains("You")
			var font := bold if mine else regular
			var px := 18
			while px > 12 and measure(entry, px, font) > WIDTH:
				px -= 1
			label(entry, LEFT + 3, y + 26, px, MINT if mine else PAPER, font)
		block(LEFT, y + 39, WIDTH, 1, Color(LINE, 0.6))
		y += 42
	for i in rows.size():
		_row(rows[i], _row_y() + i * _spacing(), i == selected and cards.seat < 0)
	var tip := rows[selected].hint if cards.seat < 0 else ""
	if not rows[0].warning.is_empty():
		tip = ""
		label(
			rows[0].warning,
			LEFT + 2,
			_row_y() + rows.size() * _spacing() + 36,
			16,
			Color("ff6868"),
			bold
		)
	if not tip.is_empty():
		var bottom := _row_y() + rows.size() * _spacing() + 36.0
		label(tip, LEFT + 2, bottom, 16, MINT)
	draw_set_transform(Vector2.ZERO)
	block(0, size.y - 57, size.x, 57, PANEL)
	if touch and page == &"standings":
		center("‹   Previous rankings", size.x * 0.25, size.y - 22, 18, MINT, bold)
		center("Next rankings   ›", size.x * 0.75, size.y - 22, 18, MINT, bold)
		return
	if touch:
		var hint := "Tap a menu item to select it"
		if not cards.ids.is_empty():
			hint = "Tap the arrows on a card to change player or tap the hand to switch sides"
		elif page == &"join_room":
			hint = "Tap Room code to enter your code, then tap Connect"
		elif rows[selected].adjustable:
			hint = "Tap the arrows to change the setting"
		label(hint, LEFT, size.y - 22, 18, PAPER, bold)
		return
	if cards.seat >= 0:
		var action := "Left/Right    Change player" if cards.editing else "Arrows    Choose card"
		label(action, LEFT, size.y - 22, 16, PAPER, bold)
		label(
			"ENTER    Done" if cards.editing else "ENTER    Edit",
			LEFT + 278,
			size.y - 22,
			16,
			PAPER,
			bold
		)
		label("H    Switch hand", LEFT + 665, size.y - 22, 16, MINT, bold)
		label("TAB    Settings", LEFT + 483, size.y - 22, 16, MINT, bold)
		label(
			"Changes saved automatically" if settings_saved else "Saved for this session only",
			935,
			size.y - 22,
			16,
			SOFT
		)
		return
	label("Up/Down    Choose" if browser else "↑  ↓    Choose", LEFT, size.y - 22, 16, PAPER, bold)
	label("ENTER    Select", LEFT + 160, size.y - 22, 16, PAPER, bold)
	if page != &"home":
		var allow_p := browser and rows[selected].id != &"code"
		label(
			"P / ESC    Back" if allow_p else "ESC    Back", LEFT + 338, size.y - 22, 16, SOFT, bold
		)
	if page == &"standings" and not rows[selected].adjustable:
		label(
			"Left/Right    Scroll" if browser else "←   →    Scroll",
			size.x - 223,
			size.y - 22,
			16,
			SOFT,
			bold
		)
	elif rows[selected].adjustable:
		label(
			"Left/Right    Change" if browser else "←   →    Change",
			size.x - 223,
			size.y - 22,
			16,
			SOFT,
			bold
		)


func _pairing_cards() -> void:
	for side in 2:
		var y := FIRST + side * 96
		var tint := MINT if side == 0 else GOLD
		var active := paired_count == side
		var ready := paired_count > side
		block(LEFT, y, WIDTH, 84, NAVY if active else PANEL)
		block(LEFT, y, 5, 84, tint if active or ready else LINE)
		label("KEYBOARD %d" % (side + 1), LEFT + 21, y + 31, 16, tint, bold)
		label(pair_labels[side], LEFT + 21, y + 60, 17, SOFT)
		if active:
			block(LEFT + WIDTH - 176, y + 21, 155, 42, tint)
			label("Press SPACE", LEFT + WIDTH - 157, y + 49, 18, INK, bold)
		else:
			label(
				"Ready" if ready else "Waiting",
				LEFT + WIDTH - 115,
				y + 49,
				19,
				tint if ready else SOFT,
				bold
			)


func _row(entry: Entry, y: float, active: bool) -> void:
	var fg := INK if active else PAPER
	var accent := INK if active else SOFT
	var left := LEFT + 1.0
	var right := LEFT + WIDTH
	if entry.id == &"code":
		label(entry.title, left + 25, y + 36, 23, PAPER, bold)
		for i in 6:
			var x := right - 258 + i * 44
			var box := Rect2(x, y + 3, 38, 47)
			var cursor := active and i == entry.value.length()
			draw_rect(box, NAVY)
			draw_rect(
				box,
				MINT if cursor or (active and entry.value.length() == 6) else SOFT,
				false,
				2.0 if cursor else 1.0
			)
			if i < entry.value.length():
				center(entry.value[i], x + 19, y + 35, 22, PAPER, bold)
			elif cursor:
				block(x + 18, y + 14, 2, 25, MINT)
			else:
				block(x + 12, y + 36, 14, 2, SOFT)
		return
	if entry.disabled:
		label(entry.title, left + 25, y + 36, 23, Color(SOFT, 0.55), bold)
		block(left + 14, y + _spacing() - 3, WIDTH - 29, 1, Color(LINE, 0.63))
		return
	if page in [&"play", &"practice"] and entry.id != &"back":
		block(left, y, WIDTH, 94, MINT if active else NAVY)
		var number := rows.find(entry) + 1
		draw_circle(Vector2(left + 44, y + 47), 23, Color(fg, 0.12))
		center("0%d" % number, left + 44, y + 53, 17, fg, bold)
		label(entry.title, left + 86, y + 41, 24, fg, bold)
		label(entry.value, left + 86, y + 68, 16, accent)
		_chevron(right - 26, y + 47, 1, fg)
		return
	if entry.id in [&"start", &"start_local", &"pair_keys", &"practice_rally"] and not active:
		block(left, y, WIDTH, _spacing() - 5, NAVY)
		block(left, y, 4, _spacing() - 5, MINT)
		fg = MINT
	if page == &"pairing" and paired_count in [0, 1]:
		label(entry.title, left + 24, y + 36, 19, SOFT, bold)
		return
	if active:
		draw_colored_polygon(
			PackedVector2Array(
				[
					Vector2(left + 5, y),
					Vector2(right + 6, y),
					Vector2(right - 3, y + _spacing() - 5),
					Vector2(left - 4, y + _spacing() - 5)
				]
			),
			MINT
		)
	else:
		block(left + 14, y + _spacing() - 3, WIDTH - 29, 1, Color(LINE, 0.63))
	var value := entry.value + ("_" if active and entry.editable else "")
	var offset := 25 if entry.flag.is_empty() else 62
	TourPanel.flag(self, entry.flag, left + 17, y + 15)
	var width := WIDTH - offset - 80 - measure(value, 17, bold)
	label(
		entry.title,
		left + offset,
		y + 36,
		TourPanel.fit(self, entry.title, width, 23, bold),
		fg,
		bold
	)
	if value != "":
		var w := measure(value, 17, bold)
		label(value, right - w - 48, y + 34, 17, accent, bold)
		if entry.adjustable:
			_chevron(right - w - 66, y + 27, -1.0, accent)
	if active or entry.adjustable:
		_chevron(right - 26, y + 27, 1.0, fg)


func _chevron(x: float, y: float, side: float, color: Color) -> void:
	var points := PackedVector2Array(
		[Vector2(x - side * 3, y - 6), Vector2(x + side * 3, y), Vector2(x - side * 3, y + 6)]
	)
	draw_polyline(points, color, 2.5, true)


func _ratings() -> void:
	var athlete := Roster.player(athlete_id)
	block(LEFT, 205, WIDTH, 260, Color(INK, 0.86))
	if page in [&"international", &"partnerships"]:
		TourPanel.flag(self, athlete.association, LEFT + 20, 217)
		var detail := "POTENTIAL   %d" % athlete.potential
		if page == &"partnerships":
			detail = "CHEMISTRY   %d%%" % Roster.Teams.chemistry(athlete_id)
		label(detail, LEFT + 80, 237, 17, SOFT, bold)
	else:
		label("ATTRIBUTES", LEFT + 18, 237, 14, SOFT, bold)
	label(
		(
			("Rating   %d" if page in [&"international", &"partnerships"] else "OVR   %d")
			% athlete.overall()
		),
		LEFT + 350,
		237,
		17,
		MINT,
		bold
	)
	for i in athlete.ratings.size():
		var y := 264 + i * 26
		var rating := athlete.ratings[i]
		var accent := MINT if rating >= 85 else (GOLD if rating < 70 else PAPER)
		label(Roster.Profile.LABELS[i], LEFT + 18, y, 16, PAPER)
		block(LEFT + 128, y - 10, 260, 7, LINE)
		block(LEFT + 128, y - 10, 2.6 * rating, 7, accent)
		center(str(rating), LEFT + 425, y, 16, accent, bold)


func _card_input(event: InputEvent) -> bool:
	if cards.seat < 0 and not rows[selected].adjustable and event.is_action_pressed(&"ui_right"):
		cards.seat = 0
		focused.emit()
		queue_redraw()
		return true
	var previous := cards.seat
	var step := cards.input(event, cancel_requested(event))
	if step:
		chosen.emit(&"court_hand" if step == Cards.TOGGLE_HAND else &"court_player", step)
	if previous != cards.seat:
		focused.emit()
	if previous >= 0 or cards.seat >= 0:
		if not (
			event is InputEventKey
			or event is InputEventMouseButton
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			return true
		queue_redraw()
		return cards.seat >= 0 or not event is InputEventMouseButton
	return false
