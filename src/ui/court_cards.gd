extends RefCounted

const TOGGLE_HAND := 2
const Canvas := preload("res://src/ui/canvas.gd")
const Roster := preload("res://src/players/roster.gd")
const Portraits := preload("res://src/presentation/court_portraits.gd")
const Tactics := preload("res://src/controllers/tactics.gd")

var ids := PackedInt32Array()
var roles := PackedStringArray()
var portraits: Portraits
var seat := -1
var editing := false


func bounds(index: int) -> Rect2:
	var x := 815 if ids.size() == 2 else (684 if index < 2 else 946)
	return Rect2(x, 353 if index % 2 == 0 else 187, 244, 94)


# Return a profile step or TOGGLE_HAND. Navigation never changes the roster.
func input(event: InputEvent, cancel: bool) -> int:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		return _click(event.position)
	if event.is_action_pressed(&"ui_focus_next") or event.is_action_pressed(&"ui_focus_prev"):
		seat = 0 if seat < 0 else -1
		editing = false
	elif seat >= 0:
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
			return TOGGLE_HAND
		if cancel:
			if not editing:
				seat = -1
			editing = false
		elif event.is_action_pressed(&"ui_accept"):
			editing = not editing
		else:
			var horizontal := (
				int(event.is_action_pressed(&"ui_right", true))
				- int(event.is_action_pressed(&"ui_left", true))
			)
			var vertical := (
				int(event.is_action_pressed(&"ui_down", true))
				- int(event.is_action_pressed(&"ui_up", true))
			)
			if editing and horizontal:
				return horizontal
			_move(horizontal, vertical)
	return 0


func _move(horizontal: int, vertical: int) -> void:
	var next := seat
	if horizontal < 0:
		next = seat - 2
	elif horizontal > 0 and ids.size() == 4 and seat < 2:
		next = seat + 2
	elif vertical:
		next = (seat & 2) + int(vertical < 0)
	if next != seat:
		editing = false
	seat = maxi(-1, next)


func _click(at: Vector2) -> int:
	for i in ids.size():
		var rect := bounds(i)
		if not rect.has_point(at):
			continue
		seat = i
		editing = true
		if _hand_rect(i).has_point(at):
			return TOGGLE_HAND
		var dx := at.x - rect.get_center().x
		if absf(dx) > 92:
			return signi(int(dx))
		return 0
	seat = -1
	editing = false
	return 0


func draw(ui: Canvas) -> void:
	ui.block(650, 92, 574, 630, Canvas.PANEL)
	ui.label("ON COURT", 676, 131, 17, Canvas.MINT, ui.bold)
	var hint := (
		"Click a card or press Tab"
		if seat < 0
		else ("Changing player" if editing else "Select a player")
	)
	ui.label(hint, 1198 - ui.measure(hint, 16), 131, 16, Canvas.SOFT)
	ui.block(672, 156, 530, 322, Color("10665f"))
	var paint := Color(Canvas.PAPER, 0.37)
	for x in [672, 696, 936, 1176, 1200]:
		ui.block(x, 156, 2, 322, paint)
	for y in [156, 174, 294, 338, 458, 476]:
		ui.block(672, y, 530, 2, paint)
	ui.block(664, 314, 546, 6, Canvas.PAPER)
	for i in ids.size():
		_card(ui, i)
	_stats(ui, maxi(0, seat))


func _hand_rect(index: int) -> Rect2:
	return Rect2(bounds(index).position + Vector2(94, 58), Vector2(124, 28))


func _card(ui: Canvas, i: int) -> void:
	var r := bounds(i)
	var p := r.position
	var active := i == seat
	var tint := Canvas.MINT if i % 2 == 0 else Canvas.GOLD
	var fg := Canvas.INK if active else Canvas.PAPER
	ui.draw_rect(r, Canvas.MINT if active else Canvas.INK)
	ui.block(p.x, p.y, r.size.x, 4, tint if not active else Canvas.MINT)
	if active and editing:
		ui.draw_rect(r.grow(-5), Color(Canvas.INK, 0.5), false, 2)
	portraits.draw_card(ui, i, p + Vector2(59, 47))
	ui.label(roles[i].to_upper(), p.x + 96, p.y + 24, 13, Canvas.INK if active else tint, ui.bold)
	ui.label(Roster.player(ids[i]).title, p.x + 96, p.y + 49, 18, fg, ui.bold)
	var button := _hand_rect(i)
	var color := Canvas.INK if active else tint
	ui.draw_rect(button, Color(color, 0.13))
	ui.draw_rect(Rect2(button.position + Vector2(3, 3), Vector2(22, 22)), color)
	ui.center(
		"L" if Roster.left(ids[i], i) else "R",
		p.x + 108,
		p.y + 77,
		14,
		Canvas.MINT if active else Canvas.INK,
		ui.bold
	)
	ui.label(Roster.hand_name(ids[i], i), p.x + 125, p.y + 77, 13, fg, ui.bold)
	for side in [-1, 1]:
		var c := r.get_center() + Vector2(side * 104, 0)
		var points := PackedVector2Array(
			[c + Vector2(-3 * side, -6), c + Vector2(3 * side, 0), c + Vector2(-3 * side, 6)]
		)
		ui.draw_polyline(points, fg if active else Canvas.SOFT, 2, true)


func _stats(ui: Canvas, i: int) -> void:
	var player := Roster.player(ids[i])
	var info := player.title
	if Roster.identity(ids[i]):
		info += "   /   " + Tactics.STYLES[player.style]
	info += "   /   " + Roster.hand_name(ids[i], i)
	ui.label(info, 676, 518, 18, Canvas.PAPER, ui.bold)
	ui.label("OVR  %d" % player.overall(), 1126, 518, 16, Canvas.MINT, ui.bold)
	ui.label(player.summary, 676, 545, 16, Canvas.SOFT)
	for n in player.ratings.size():
		var x := 676 + (n >> 2) * 274
		var y := 580 + (n % 4) * 35
		var rating := player.ratings[n]
		var tint := Canvas.MINT if rating >= 85 else (Canvas.GOLD if rating < 70 else Canvas.PAPER)
		ui.label(Roster.Profile.LABELS[n], x, y, 15, Canvas.SOFT)
		ui.block(x + 85, y - 9, 116, 6, Canvas.LINE)
		ui.block(x + 85, y - 9, 1.16 * rating, 6, tint)
		ui.center(str(rating), x + 226, y, 15, tint, ui.bold)
