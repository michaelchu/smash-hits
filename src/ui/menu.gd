extends "res://src/ui/canvas.gd"

signal chosen(action: StringName, amount: int)
signal focused

const TourDraw := preload("res://src/ui/tour_draw.gd")
const TourPanel := preload("res://src/ui/tour_panel.gd")
const Cards := preload("res://src/ui/court_cards.gd")
const Preview := preload("res://src/ui/menu_preview.gd")
const Help := preload("res://src/ui/how_to_play.gd")
const RoomCard := preload("res://src/ui/room_card.gd")
const PhoneLayout := preload("res://src/ui/phone_layout.gd")
const Roster := preload("res://src/players/roster.gd")
const Hall := preload("res://src/presentation/hall.gd")
const VENUES := ["Court 01", "Harbor Open", "Summit Masters"]
const PHOTOS := ["club", "harbor", "summit"]
const LEFT := 66.0
const WIDTH := 468.0
const FIRST := 218.0
const ROW := 58.0
const PHONE_FOOTER := 92.0
# About 11 CSS pixels on a 390 pixel tall phone.
const PHONE_TEXT := 22.0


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


var venue := 0
var guide := Help.new()
var drill_focus := 0
var draw_view: TourDraw
var tour_panel: TourPanel
var room: RoomCard
var browser := OS.has_feature("web")
var touch := OS.has_feature("web") and DisplayServer.is_touchscreen_available()
var phone := false:
	set(value):
		phone = value
		legible = PHONE_TEXT if phone else 0.0
		queue_redraw()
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
var _photos: Dictionary[int, Texture2D] = {}
var _portraits: Cards.Portraits
var _veil := GradientTexture2D.new()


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
	if id == &"help":
		guide.tab = 0
		guide.shared = page == &"local" or (page == &"pause" and guide.shared)
		guide.swapped = swapped_keys if guide.shared else false
		guide.partners = partners if guide.shared else false
	if id == &"training" and focus_index < 5:
		drill_focus = focus_index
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


func _top(index: int) -> float:
	var extra := 0.0
	match page:
		&"training":
			if index in [5, 6]:
				return FIRST + 5 * ROW + 45
			if index == 7:
				return FIRST + 5 * ROW + 145
		&"settings":
			if index >= 4:
				extra = 37
		&"pause":
			if rows[index].id == &"home":
				extra = 24
			elif index > 0 and rows[index].id != &"replay":
				extra = 10
		&"home":
			if index >= 3:
				extra = 12
		&"multiplayer", &"lan", &"singles_online":
			if index >= 2:
				extra = 22
	return _row_y() + index * _spacing() + extra


func _footer() -> float:
	if not phone:
		return 57.0
	return PHONE_FOOTER if page == &"standings" else 0.0


# The side panel each page draws, in the desktop coordinates.
func _side_panel() -> Rect2:
	if not cards.ids.is_empty():
		return Cards.PANEL
	if tour_panel:
		return TourPanel.PANEL
	if page in [&"training", &"locals"]:
		return Preview.PANEL
	return RoomCard.PANEL if page == &"four" and room else Rect2()


func _phone_layout() -> PhoneLayout:
	var ratings := page in [&"players", &"international", &"partnerships"]
	var top := 205.0 if ratings else FIRST
	var bottom := _top(rows.size() - 1) + _spacing()
	# Reserve the tip line even when the selected row has none, so rows keep
	# their size as the selection moves.
	if not rows[0].warning.is_empty():
		bottom += 44.0
	elif cards.ids.is_empty() and page != &"training":
		for row in rows:
			if not row.hint.is_empty():
				bottom += 38.0
				break
	return PhoneLayout.new(size, Rect2(LEFT, top, WIDTH, bottom - top), _side_panel(), _footer())


func _select(index: int) -> void:
	if index != selected:
		selected = index
		if page == &"training" and index < 5:
			drill_focus = index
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
		if page == &"standings" and event.position.y >= size.y - _footer():
			chosen.emit(&"list_page", -1 if event.position.x < size.x / 2 else 1)
			return
		var click := InputEventMouseButton.new()
		click.position = event.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = true
		event = click
	if phone and page != &"help" and not draw_view and not rows.is_empty():
		event = _phone_layout().to_layout(event)
	_dispatch(event)


func _dispatch(event: InputEvent) -> void:
	guide.phone = phone
	guide.touch = touch
	if visible and page == &"help" and guide.handle(event):
		queue_redraw()
		return
	if (
		visible
		and page == &"training"
		and (event.is_action_pressed(&"ui_focus_next") or event.is_action_pressed(&"ui_focus_prev"))
	):
		_select(drill_focus if selected in [5, 6] else 5)
		return
	if visible and cards.local and cards.seat < 0:
		var shortcut: bool = (
			event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_X
		)
		var tapped: bool = (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
			and Cards.SWAP.has_point(event.position)
		)
		if shortcut or tapped:
			chosen.emit(&"swap_keys", 1)
			return
	if visible and draw_view:
		if not (
			event is InputEventKey
			or event is InputEventMouseButton
			or event is InputEventJoypadButton
			or event is InputEventJoypadMotion
		):
			return
		draw_view.phone = phone
		var action := &"back" if cancel_requested(event) else draw_view.input(event, size)
		if action:
			chosen.emit(action, 1)
		queue_redraw()
		return
	_handle_menu_input(event)


func _setup_pointer(event: InputEventMouse) -> bool:
	for i in [5, 6]:
		var bounds := _setup_box(i)
		if not bounds.has_point(event.position):
			continue
		_select(i)
		if (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
		):
			chosen.emit(
				rows[i].id, -1 if i == 6 and event.position.x < bounds.get_center().x else 1
			)
		return true
	return false


func _setup_box(index: int) -> Rect2:
	return Rect2(LEFT + (index - 5) * 240, _top(index), 228, 80)


func _setup_button(index: int) -> void:
	var bounds := _setup_box(index)
	var active := index == selected
	var pos := bounds.position
	draw_rect(bounds, MINT if active else NAVY)
	var tint := INK if active else PAPER
	label(rows[index].title.to_upper(), pos.x + 16, pos.y + 27, 14, INK if active else SOFT, bold)
	var value := rows[index].value
	if index == 6:
		_chevron(pos.x + 19, pos.y + 56, -1, tint)
		_chevron(pos.x + 209, pos.y + 56, 1, tint)
		center(value, pos.x + 114, pos.y + 62, 19, tint, bold)
	else:
		label(value, pos.x + 16, pos.y + 62, TourPanel.fit(self, value, 174, 19, bold), tint, bold)
		_chevron(pos.x + 209, pos.y + 56, 1, tint)


func _pointer(event: InputEventMouse) -> void:
	var at: Vector2 = event.position
	if page == &"help":
		if (
			event is InputEventMouseButton
			and event.pressed
			and event.button_index == MOUSE_BUTTON_LEFT
			and guide.target(Help.BACK).has_point(at)
		):
			chosen.emit(&"back", 0)
		return
	if page == &"training" and _setup_pointer(event):
		return
	var row := -1
	for i in rows.size():
		if page == &"training" and i in [5, 6]:
			continue
		if at.y >= _top(i) and at.y < _top(i) + _spacing():
			row = i
			break
	if row < 0 or row >= rows.size() or at.x < LEFT or at.x > LEFT + WIDTH or rows[row].disabled:
		return
	_select(row)
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if rows[row].editable:
			chosen.emit(rows[row].id, 0)
			return
		var back := rows[row].adjustable and at.x < LEFT + WIDTH - 36 and at.x > LEFT + 204
		chosen.emit(rows[row].id, -1 if back else 1)


func _handle_menu_input(event: InputEvent) -> void:
	if (
		not visible
		or rows.is_empty()
		or _scroll_list(event)
		or (not cards.ids.is_empty() and _card_input(event))
	):
		return
	if event is InputEventMouse:
		_pointer(event)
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
		guide.touch = touch
		guide.draw(self, browser)
		return
	draw_texture_rect(_veil, Rect2(Vector2.ZERO, size), false)
	if draw_view:
		draw_view.phone = phone
		# The draw packs names into fixed boxes, so keep its own text sizes.
		legible = 0.0
		draw_view.draw(self)
		legible = PHONE_TEXT if phone else 0.0
		return
	var layout := _phone_layout() if phone else null
	if layout:
		_phone_heading(layout)
		use_layout(layout.panel)
	elif page == &"home":
		wordmark(LEFT, 139, 56)
	else:
		wordmark(LEFT, 69, 22)
		label(trail, 300, 67, 15, MINT, bold)
		label(heading, LEFT, 144, TourPanel.fit(self, heading, 720, 45, italic), PAPER, italic)
	if not layout:
		label(subtitle, LEFT + 2, 182, 18, SOFT)
	_draw_side()
	if layout:
		use_layout(layout.column)
	_draw_column()
	use_layout(Transform2D.IDENTITY)
	_draw_footer()


func _phone_heading(layout: PhoneLayout) -> void:
	if page == &"home":
		wordmark(LEFT, 60, 46)
	else:
		var width := WIDTH * layout.column.get_scale().x
		label(heading, LEFT, 64, TourPanel.fit(self, heading, width, 48, italic), PAPER, italic)
	label(subtitle, LEFT + 2, 102, 20, SOFT)


func _draw_side() -> void:
	if _previewing():
		_draw_venue()
	elif not cards.ids.is_empty():
		var row := rows[selected]
		cards.touch = touch
		cards.draw(self, row.id, row.title, row.value, row.hint)
	if page == &"training":
		Preview.training(self, drill_focus, rows[drill_focus].hint, touch)
	if page == &"locals":
		Preview.local(self, mini(selected, 2))
	if tour_panel:
		tour_panel.draw(self, selected)
	if page == &"four" and room:
		room.draw(self)


func _draw_column() -> void:
	if page in [&"players", &"international", &"partnerships"]:
		_ratings()
	if page == &"training":
		label(
			"DRILL SETUP" if touch else "DRILL SETUP    /    TAB",
			LEFT + 18,
			_top(5) - 10,
			15,
			MINT,
			bold
		)
	if page == &"settings":
		label("GAMEPLAY", LEFT + 18, _top(4) - 12, 15, MINT, bold)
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
		if page == &"training" and i in [5, 6]:
			_setup_button(i)
			continue
		_row(rows[i], _top(i), i == selected and cards.seat < 0)
	var tip := rows[selected].hint if cards.ids.is_empty() and page != &"training" else ""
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
		var bottom := _top(rows.size() - 1) + _spacing() + 30.0
		label(tip, LEFT + 2, bottom, 16, MINT)


func _draw_footer() -> void:
	if phone:
		if page == &"standings":
			var y := size.y - PHONE_FOOTER
			block(0, y, size.x, PHONE_FOOTER, PANEL)
			center("‹   Previous rankings", size.x * 0.25, y + 56, 26, MINT, bold)
			center("Next rankings   ›", size.x * 0.75, y + 56, 26, MINT, bold)
		return
	block(0, size.y - 57, size.x, 57, PANEL)
	if touch and page == &"standings":
		center("‹   Previous rankings", size.x * 0.25, size.y - 22, 18, MINT, bold)
		center("Next rankings   ›", size.x * 0.75, size.y - 22, 18, MINT, bold)
		return
	if touch:
		var hint := "Tap a menu item to select it"
		if _previewing():
			hint = "Tap the arrows to change courts"
		elif not cards.ids.is_empty():
			hint = "Tap a player to show arrows, or tap their racket hand to change it."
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
	if page == &"settings" and entry.id in [&"effects_volume", &"crowd_volume", &"ui_volume"]:
		var muted := rows[0].value == "Off"
		var tint := INK if active else (SOFT if muted else MINT)
		block(left + 202, y + 23, 108, 8, Color(tint, 0.21))
		block(left + 202, y + 23, 1.08 * entry.value.to_int(), 8, tint)
		if muted:
			label("Muted", left + 202, y + 47, 13, tint, bold)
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
	label("Rating   %d" % athlete.overall(), LEFT + 350, 237, 17, MINT, bold)
	for i in athlete.ratings.size():
		var y := 264 + i * 26
		var rating := athlete.ratings[i]
		var accent := MINT if rating >= 85 else (GOLD if rating < 70 else PAPER)
		label(Roster.Profile.LABELS[i], LEFT + 18, y, 16, PAPER)
		block(LEFT + 128, y - 10, 260, 7, LINE)
		block(LEFT + 128, y - 10, 2.6 * rating, 7, accent)
		center(str(rating), LEFT + 425, y, 16, accent, bold)


func _previewing() -> bool:
	return rows[selected].id == &"venue" and cards.seat < 0


func _arrow(side: int) -> Vector2:
	return Vector2(937 + side * 233, 651)


func _draw_venue() -> void:
	if not _photos.has(venue):
		var path := "res://assets/courts/%s.webp" % PHOTOS[venue]
		if OS.has_feature("editor") and FileAccess.file_exists(path):
			var image := Image.new()
			image.load_webp_from_buffer(FileAccess.get_file_as_bytes(path))
			_photos[venue] = ImageTexture.create_from_image(image)
		else:
			_photos[venue] = load(path)
	block(649, 92, 576, 632, INK)
	block(649, 92, 576, 4, MINT)
	label("Court preview", 676, 145, 27, PAPER, bold)
	label("%02d  /  %02d" % [venue + 1, VENUES.size()], 1120, 143, 17, SOFT, bold)
	draw_texture(_photos[venue], Vector2(649, 175))
	center(VENUES[venue], 937, 663, 32, PAPER, italic)
	for side: int in [-1, 1]:
		var pos := _arrow(side)
		draw_circle(pos, 25, NAVY)
		_chevron(pos.x, pos.y, side, MINT)
	for i in VENUES.size():
		draw_circle(Vector2(917 + i * 20, 696), 4, MINT if i == venue else LINE)


func _card_input(event: InputEvent) -> bool:
	if _previewing() and event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			for side: int in [-1, 1]:
				if event.position.distance_to(_arrow(side)) <= 30:
					chosen.emit(&"venue", side)
					return true
		return false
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
