extends "res://src/ui/canvas.gd"

## Debug only. Numbered markers are plans, never movement commands.
const Seats := preload("res://src/simulation/seats.gd")
const Frame := preload("res://src/presentation/match_frame.gd")
const COLORS := [MINT, GOLD, Color("81cdff"), Color("ff9185")]
const Card := preload("res://src/ui/room_card.gd")

var plan := Frame.DoublesPlan.new()
var _blue := false
var _owner := -1
var _feet := PackedVector2Array()
var _goals := PackedVector2Array()


func sync(frame: Frame, camera: Camera3D) -> void:
	_blue = frame.human_blue
	_owner = frame.assigned
	_feet.clear()
	_goals.clear()
	for at: Vector3 in [frame.human, frame.cpu, frame.ally, frame.rival]:
		_feet.append(camera.unproject_position(at))
	for goal in plan.targets:
		_goals.append(camera.unproject_position(goal.slide(Vector3.UP)))
	queue_redraw()


func _seat(id: int) -> int:
	return Seats.partner_of(id) if _blue and Seats.team_of(id) == 0 else id


func _color(id: int) -> Color:
	return COLORS[_seat(id)]


func _draw() -> void:
	block(24, 192, 252, 260, PANEL)
	block(24, 192, 252, 32, NAVY)
	label("TEAM TARGETS", 40, 214, 14, PAPER, bold)
	_team(1, 249)
	block(40, 336, 220, 1, LINE)
	_team(0, 362)
	for id in 4:
		if _feet[id].distance_to(_goals[id]) > 15.0:
			draw_dashed_line(_feet[id], _goals[id], INK, 4.0, 6.0)
			draw_dashed_line(_feet[id], _goals[id], _color(id), 2.0, 6.0)
			draw_circle(_feet[id], 4, _color(id), true, -1, true)
	for id in 4:
		if id != _owner:
			_badge(id, _goals[id])
	_badge(_owner, _goals[_owner])


func _team(team: int, y: float) -> void:
	var pair := "YOUR PAIR" if team == 0 else "CPU PAIR"
	var state := plan.formations[team].to_upper()
	label(pair, 40, y, 13, SOFT, bold)
	label(state, 260 - measure(state, 14, bold), y, 14, _color(team), bold)
	for id in [team, team + 2]:
		y += 32
		_badge(id, Vector2(51, y - 5))
		label("You" if id == 0 else Card.PLAYERS[_seat(id)], 69, y, 13, PAPER, bold)
		label(plan.roles[id], 129, y, 14, SOFT)
		if id == _owner:
			block(217, y - 16, 43, 21, _color(id))
			center("TAKE", 238, y, 12, INK, bold)


func _badge(id: int, point: Vector2) -> void:
	draw_circle(point, 12, INK, true, -1, true)
	var owned := id == _owner
	draw_circle(point, 10, _color(id), owned, -1 if owned else 2, true)
	center(str(_seat(id) + 1), point.x, point.y + 5, 13, INK if owned else _color(id), bold)
