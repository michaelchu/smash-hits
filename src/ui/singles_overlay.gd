extends "res://src/ui/canvas.gd"

## Floor projections of the CPU's own estimates. Only present in debug play.
const Frame := preload("res://src/presentation/match_frame.gd")
const COLORS := [GOLD, Color("89d4ff"), Color("ff9c9c")]
const NAMES := ["Base", "Intercept", "Aim"]

var plan := Frame.SinglesPlan.new()
var _points := PackedVector2Array()


func sync(camera: Camera3D) -> void:
	_points.clear()
	for spot: Vector3 in [plan.recovery, plan.interception, plan.target]:
		var point := Vector2.INF
		if spot.is_finite():
			point = camera.unproject_position(spot.slide(Vector3.UP))
		_points.append(point)
	queue_redraw()


func _draw() -> void:
	block(24, 192, 252, 312, PANEL)
	block(24, 192, 252, 32, NAVY)
	label("SINGLES AI", 40, 214, 14, PAPER, bold)
	label("F8", 241, 214, 14, SOFT, bold)
	_row("STATE", plan.state, 249, GOLD)
	_row("RALLY PLAN", plan.intent, 303)
	_row("SHOT", plan.shot, 357)
	_row("PLAYER HABIT", plan.tendency, 411)
	block(40, 455, 220, 1, LINE)
	for id in _points.size():
		var x: int = [46, 112, 217][id]
		var color: Color = COLORS[id] if _points[id].is_finite() else LINE
		draw_circle(Vector2(x, 479), 5, color, true, -1, true)
		label(NAMES[id], x + 10, 484, 13, SOFT, bold)
		if _points[id].is_finite():
			_marker(id, _points[id])


func _row(title: String, value: String, y: float, tint := PAPER) -> void:
	label(title, 40, y, 12, SOFT, bold)
	var text := value if not value.is_empty() else "—"
	var px := 16
	while px > 12 and measure(text, px, bold) > 220:
		px -= 1
	label(text, 40, y + 22, px, tint, bold, HORIZONTAL_ALIGNMENT_LEFT, 220)


func _marker(id: int, point: Vector2) -> void:
	var radius := 12.0 - id * 3.0
	draw_circle(point, radius, INK, false, 5, true)
	draw_circle(point, radius, COLORS[id], false, 2.5, true)
	if id == 2:
		draw_circle(point, 2.5, COLORS[id], true, -1, true)
