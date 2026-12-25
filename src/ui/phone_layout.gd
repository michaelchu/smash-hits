extends RefCounted

## Enlarges the menu column and its side panel to fill a short phone screen.
## Drawing and taps share these transforms, so both keep the desktop
## coordinates and always agree.
const TOP := 126.0
const MARGIN := 14.0
const GAP := 28.0
# Clear of the browser's own buttons on the right edge.
const TOOLS := 126.0
const MAX_SCALE := 1.6

var column := Transform2D.IDENTITY
var panel := Transform2D.IDENTITY
var _split := INF


func _init(area: Vector2, rows: Rect2, side := Rect2(), footer := 0.0) -> void:
	var grow := (area.y - TOP - MARGIN - footer) / rows.size.y
	if side.has_area():
		grow = minf(grow, (area.x - rows.position.x - GAP - TOOLS - side.size.x) / rows.size.x)
	grow = clampf(grow, 1.0, MAX_SCALE)
	column = _fit(rows.position, Vector2(rows.position.x, TOP), grow)
	if side.has_area():
		_split = rows.position.x + rows.size.x * grow + GAP * 0.5
		var left := _split + GAP * 0.5
		var room := Vector2(area.x - left - TOOLS, area.y - MARGIN * 2 - footer)
		var zoom := clampf(minf(room.x / side.size.x, room.y / side.size.y), 1.0, MAX_SCALE)
		var top := MARGIN + maxf(0.0, room.y - side.size.y * zoom) * 0.5
		panel = _fit(side.position, Vector2(left, top), zoom)


func to_layout(event: InputEvent) -> InputEvent:
	if not event is InputEventMouse:
		return event
	var region := panel if event.position.x >= _split else column
	return event.xformed_by(region.affine_inverse())


static func _fit(from: Vector2, to: Vector2, zoom: float) -> Transform2D:
	return Transform2D(0.0, Vector2.ONE * zoom, 0.0, to - from * zoom)
