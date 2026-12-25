extends RefCounted

## A presentation-only snapshot. No connection or reconnect credentials reach the menu.
const Canvas := preload("res://src/ui/canvas.gd")
const Roster := preload("res://src/players/roster.gd")
const PANEL := Rect2(604, 218, 610, 396)
const COLORS := [Canvas.MINT, Canvas.GOLD, Color("81cdff"), Color("ff9185")]
const PLAYERS := ["Player 1", "Player 2", "Player 3", "Player 4"]
const TEAMS := ["Team A", "Team B"]

var local := 0
var host := 0
var humans := 0
var cpu := 0
var ready := 0
var division := Roster.Pair.MEN
var profiles := PackedInt32Array()
var summary := ""
var notice := ""


static func role(id: int, division: Roster.Pair) -> String:
	if division == Roster.Pair.OPEN:
		return PLAYERS[id]
	var woman := (
		division == Roster.Pair.WOMEN or (division == Roster.Pair.MIXED_MAN and id in [1, 2])
	)
	return PLAYERS[id] + ("   /   Woman" if woman else "   /   Man")


func draw(ui: Canvas) -> void:
	var left := PANEL.position.x
	ui.draw_rect(PANEL, Canvas.PANEL)
	ui.block(left, 218, 610, 4, Canvas.MINT)
	ui.label(summary, left + 24, 260, 18, Canvas.PAPER, ui.bold)
	for team in 2:
		var x := left + 24 + 289 * team
		ui.label(TEAMS[team].to_upper(), x, 306, 16, COLORS[team], ui.bold)
		for row in 2:
			_seat(ui, team + row * 2, x, 323 + row * 104)
	ui.label(notice, left + 24, 566, 17, Canvas.MINT, ui.bold)
	ui.label("Find partner calls in How to play.", left + 24, 594, 15, Canvas.SOFT)


func _seat(ui: Canvas, id: int, x: float, y: float) -> void:
	var human := bool(humans & (1 << id))
	var bot := bool(cpu & (1 << id))
	var title := Roster.player(profiles[id]).title if human else ("CPU" if bot else "Open seat")
	var tint: Color = COLORS[id]
	ui.block(x, y, 273, 92, Canvas.NAVY)
	ui.block(x, y, 4, 92, tint)
	ui.label(role(id, division), x + 16, y + 24, 14, tint, ui.bold)
	if human:
		ui.label(Roster.hand_name(profiles[id], id), x + 156, y + 54, 14, Canvas.SOFT)
		var state := "Ready" if ready & (1 << id) else "Choosing"
		ui.label(state, x + 181, y + 24, 14, Canvas.MINT if ready & (1 << id) else Canvas.SOFT)
	ui.label(title, x + 16, y + 55, 21, Canvas.PAPER if human else Canvas.SOFT, ui.bold)
	var tag := "Reserved for CPU" if bot else "Available to join"
	if human:
		tag = "YOU" if id == local else "CONNECTED"
		if id == host:
			tag += "   /   HOST"
	ui.label(tag, x + 16, y + 79, 14, tint if id == local else Canvas.SOFT, ui.bold)
