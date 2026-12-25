extends RefCounted

const PANEL := Rect2(650, 92, 574, 630)
const SWAP := Rect2(675, 646, 524, 54)
# Tap width of the change arrows at each end of a selected card.
const ARROW := 52.0
const TOGGLE_HAND := 2
const Canvas := preload("res://src/ui/canvas.gd")
const Roster := preload("res://src/players/roster.gd")
const Portraits := preload("res://src/presentation/court_portraits.gd")
const Tactics := preload("res://src/controllers/tactics.gd")

var rules: String
var opposition: String
var level: String
var local := false
var ids := PackedInt32Array()
var roles := PackedStringArray()
var portraits: Portraits
var seat := -1
var editing := false
var touch := false


func bounds(index: int) -> Rect2:
	var x := 676 if index < 2 else 943
	return Rect2(x, 359 if index % 2 == 0 else 196, 522 if ids.size() == 2 else 255, 104)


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
		var focused := seat == i
		seat = i
		editing = true
		if _hand_rect(i).has_point(at):
			return TOGGLE_HAND
		var dx := at.x - rect.get_center().x
		if focused and absf(dx) > rect.size.x / 2 - ARROW:
			return signi(int(dx))
		return 0
	seat = -1
	editing = false
	return 0


func draw(ui: Canvas, action: StringName, title: String, value: String, tip: String) -> void:
	ui.draw_rect(PANEL, Canvas.PANEL)
	ui.block(650, 92, 574, 4, Canvas.MINT)
	ui.label("Lineup", 676, 139, 28, Canvas.PAPER, ui.bold)
	var hint := (
		("Tap a player to change" if touch else "Select a player   /   Tab")
		if seat < 0
		else ("Changing player" if editing else ("Tap to edit" if touch else "Enter to edit"))
	)
	ui.label(hint, 1198 - ui.measure(hint, 16), 137, 16, Canvas.SOFT)
	var split := local and roles[1].begins_with("P2")
	var top := "PLAYER 2" if split else "OPPONENT"
	var bottom := "PLAYER 1" if split else "YOU"
	if ids.size() == 4:
		top = "PLAYER 2’S TEAM" if split else "OPPONENTS"
		bottom = "PLAYER 1’S TEAM" if split else "YOUR TEAM"
	_team(ui, top, 181, Canvas.GOLD)
	_team(ui, bottom, 344, Canvas.MINT)
	ui.block(676, 487, 522, 1, Canvas.LINE)
	for i in ids.size():
		_card(ui, i)
	if seat >= 0:
		_stats(ui, seat)
	else:
		_summary(ui, action, title, value, tip)


func _summary(ui: Canvas, action: StringName, title: String, value: String, tip: String) -> void:
	var overview := (
		action in [&"start", &"practice_rally", &"start_local", &"pair_keys", &"back", &"help"]
	)
	var lines := PackedStringArray()
	if overview:
		lines.append(opposition if local else "Against   " + opposition)
		lines.append(rules)
		if level:
			lines.append("Opponent difficulty   ·   " + level)
	else:
		lines.append(value)
		if tip:
			lines.append(tip)
		if action == &"difficulty":
			lines.append(
				(
					"Changes reaction time, positioning and accuracy."
					if ids.size() == 4
					else "Applies to your opponent."
				)
			)
	ui.label("MATCH OVERVIEW" if overview else title.to_upper(), 676, 519, 16, Canvas.MINT, ui.bold)
	for i in lines.size():
		ui.label(
			lines[i],
			676,
			560 + i * 36,
			19 if i == 0 else 17,
			Canvas.PAPER if i == 0 else Canvas.SOFT,
			ui.bold if i == 0 else ui.regular
		)
	if local:
		ui.draw_rect(SWAP, Canvas.NAVY)
		ui.center("X    Swap controls", 937, 680, 18, Canvas.MINT, ui.bold)
	else:
		ui.block(676, 659, 520, 1, Canvas.LINE)
		ui.label(
			"Select a player card to view ratings or edit the lineup.", 676, 694, 17, Canvas.SOFT
		)


func _team(ui: Canvas, text: String, y: int, tint: Color) -> void:
	ui.label(text, 676, y, 15, tint, ui.bold)
	var x := 692 + ui.measure(text, 15, ui.bold)
	ui.block(x, y - 6, 1198 - x, 1, Canvas.LINE)


func _hand_rect(index: int) -> Rect2:
	return Rect2(bounds(index).position + Vector2(106, 65), Vector2(119, 34))


func _card(ui: Canvas, i: int) -> void:
	var r := bounds(i)
	var p := r.position
	var active := i == seat
	var tint := Canvas.MINT if i % 2 == 0 else Canvas.GOLD
	var player := Roster.player(ids[i])
	var name := player.title
	var role := roles[i].to_upper()
	if not Roster.identity(ids[i]):
		if role.begins_with("P1") or role.begins_with("P2"):
			name = "Player " + role.substr(1, 1)
			role = role.get_slice("·", 1).strip_edges()
		elif role == "CPU":
			name = (
				"Opponent %d" % (1 + (i >> 1))
				if roles[1] == "CPU" and roles[3] == "CPU"
				else "Partner"
			)
		else:
			name = roles[i]
			role = "CPU" if i != 0 else "PLAYER"
	ui.draw_rect(r, Color("19384f") if active else Canvas.NAVY)
	var shift := 12 if active else 0
	portraits.draw_card(ui, i, p + Vector2(52 + shift, 54))
	if active:
		ui.draw_rect(r, Canvas.MINT, false, 2)
	var x := p.x + 106 + shift
	ui.label(role, x, p.y + 27, 14, tint, ui.bold)
	var px := 20
	while px > 12 and ui.measure(name, px, ui.bold) > r.end.x - x - (29 if active else 8):
		px -= 1
	ui.label(name, x, p.y + 56, px, Canvas.PAPER, ui.bold)
	var hand := Roster.hand_name(ids[i], i)
	ui.label(hand, x, p.y + 84, 15, Canvas.MINT if active else Canvas.SOFT)
	if active:
		ui.block(x, p.y + 88, ui.measure(hand, 15), 1, Canvas.MINT)
		for side in [-1, 1]:
			var c := r.get_center() + Vector2(side * (r.size.x / 2 - 14), 0)
			var points := PackedVector2Array(
				[c + Vector2(-3 * side, -6), c + Vector2(3 * side, 0), c + Vector2(-3 * side, 6)]
			)
			ui.draw_polyline(points, Canvas.MINT, 2, true)


func _stats(ui: Canvas, i: int) -> void:
	var player := Roster.player(ids[i])
	var info := player.title
	if Roster.identity(ids[i]):
		info += "   /   " + Tactics.STYLES[player.style]
	info += "   /   " + Roster.hand_name(ids[i], i)
	ui.label(info, 676, 518, 18, Canvas.PAPER, ui.bold)
	ui.label("Rating  %d" % player.overall(), 1112, 518, 16, Canvas.MINT, ui.bold)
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
