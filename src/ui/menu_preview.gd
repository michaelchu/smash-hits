extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
const Training := preload("res://src/progression/training.gd")
const COURT := preload("res://data/match.tres")
const PANEL := Rect2(620, 123, 592, 583)
const GOALS := [
	"Hit the deep corners",
	"Land just beyond the net",
	"Attack the sidelines",
	"Clear across the court",
	"Save the low shuttle"
]
const KEYS := [
	"J   /   Clear", "K   /   Drop", "L   /   Smash", "J   /   Clear", "A or D  +  Space"
]
const TOUCH := [
	"Swipe up   /   Clear",
	"Swipe down   /   Drop",
	"Hold   /   Smash",
	"Swipe up   /   Clear",
	"MOVE  +  tap HIT"
]


# Project court metres from the near baseline, with positive depth toward the viewer.
static func _point(x: float, z: float, height := 0.0) -> Vector2:
	return (
		Vector2(916, 357)
		+ Vector2(42 * x, 20.2 * z - 36.8 * height) / (1.0 - 0.035 * z - 0.019 * height)
	)


static func _surface(c: Canvas, width: float, depth: float, color: Color) -> void:
	c.draw_colored_polygon(
		PackedVector2Array(
			[
				_point(-width, -depth),
				_point(width, -depth),
				_point(width, depth),
				_point(-width, depth)
			]
		),
		color
	)


static func _court(c: Canvas) -> void:
	c.draw_rect(PANEL, Canvas.PANEL)
	c.block(620, 123, 592, 4, Canvas.MINT)
	var wide := COURT.doubles_half_width
	var length := COURT.half_length
	_surface(c, wide + 0.23, length + 0.23, Color("093e46"))
	_surface(c, wide, length, Color("0b605c"))
	_surface(c, COURT.half_width, length, Color("107569"))
	var line := Color("c9f2df")
	for side in [-1.0, 1.0]:
		for x: float in [COURT.half_width, wide]:
			c.draw_line(_point(side * x, -length), _point(side * x, length), line, 1.7, true)
		for z: float in [COURT.short_service, COURT.long_service, length]:
			c.draw_line(_point(-wide, side * z), _point(wide, side * z), line, 1.7, true)
		c.draw_line(
			_point(0, side * COURT.short_service), _point(0, side * length), line, 1.7, true
		)
	_net(c, wide)


static func _net(c: Canvas, wide: float) -> void:
	var h := COURT.tape_height(wide)
	var mesh := Color("071725a0")
	c.draw_colored_polygon(
		PackedVector2Array(
			[
				_point(-wide, 0, h),
				_point(wide, 0, h),
				_point(wide, 0, h - 0.76),
				_point(-wide, 0, h - 0.76)
			]
		),
		mesh
	)
	for i in 49:
		var x := wide * (i / 24.0 - 1)
		c.draw_line(_point(x, 0, h), _point(x, 0, h - 0.76), mesh, 1, true)
	for i in 7:
		var y := h - 0.76 * i / 6
		c.draw_line(_point(-wide, 0, y), _point(wide, 0, y), mesh, 1, true)
	for x: float in [-wide, wide]:
		c.draw_line(_point(x, 0), _point(x, 0, h), Canvas.GOLD, 4, true)
		c.draw_circle(_point(x, 0), 4, Canvas.INK)
	c.draw_line(_point(-wide, 0, h), _point(wide, 0, h), Canvas.PAPER, 3, true)


static func _targets(c: Canvas, drill: int) -> void:
	var dive := drill == Training.Drill.DIVE
	var depth := COURT.clear.x
	if drill == Training.Drill.DROP:
		depth = COURT.drop.x
	if drill == Training.Drill.SMASH:
		depth = COURT.smash.x - COURT.practice_radius * 0.5
	var x := COURT.half_width - COURT.practice_radius
	var z := -minf(depth, COURT.half_length - COURT.practice_radius)
	if dive:
		x = COURT.practice_dive_origin.x
		z = COURT.practice_dive_depth
	var origin := _point(0, COURT.practice_dive_depth if dive else COURT.start_depth)
	var target := _point(-x, z)
	var bend := (
		Vector2(-18, -106 if drill == Training.Drill.DROP else -84) if not dive else Vector2.ZERO
	)
	for i in range(2, 38, 2):
		var a := i / 40.0
		var b := (i + 1) / 40.0
		c.draw_line(
			origin.lerp(target, a) + bend * 4 * a * (1 - a),
			origin.lerp(target, b) + bend * 4 * b * (1 - b),
			Canvas.MINT,
			2.3,
			true
		)
	for i in 2:
		var p := _point(-x if i == 0 else x, z)
		var tint := Canvas.GOLD if i == 0 else Canvas.PAPER
		c.draw_circle(p, 17, Canvas.INK, true, -1, true)
		c.draw_circle(p, 15, tint, false, 2.5, true)
		c.center(str(i + 1), p.x, p.y + 6, 16, tint, c.bold)
	c.draw_circle(origin, 13, Canvas.INK, true, -1, true)
	c.draw_circle(origin, 9, Canvas.MINT, true, -1, true)
	c.block(origin.x - 25, origin.y + 14, 50, 21, Canvas.INK)
	c.center("YOU", origin.x, origin.y + 30, 14, Canvas.MINT, c.bold)


static func training(c: Canvas, drill: int, tip: String, touch := false) -> void:
	_court(c)
	c.label(
		"DRILL %d OF 5    /    %d FEEDS" % [drill + 1, Training.TOTAL],
		657,
		171,
		17,
		Canvas.MINT,
		c.bold
	)
	c.label(GOALS[drill], 657, 219, 30, Canvas.PAPER, c.bold)
	var dive := drill == Training.Drill.DIVE
	_targets(c, drill)
	c.label(TOUCH[drill] if touch else KEYS[drill], 657, 568, 21, Canvas.MINT, c.bold)
	c.label(tip, 657, 606, 18, Canvas.PAPER)
	c.label(
		"One point per diving save" if dive else "One point per target hit",
		657,
		648,
		18,
		Canvas.GOLD,
		c.bold
	)
	c.label(
		"The feed alternates left and right." if dive else "Targets alternate left and right.",
		657,
		678,
		16,
		Canvas.SOFT
	)


static func local(c: Canvas, mode: int) -> void:
	_court(c)
	c.label("TEAM PREVIEW    /    TWO PLAYERS", 657, 171, 17, Canvas.MINT, c.bold)
	var together := mode == 1
	c.label("Same team" if together else "Opposing teams", 657, 219, 30, Canvas.PAPER, c.bold)
	for i in 2 if mode == 0 else 4:
		var x := 916 if mode == 0 else (858 if i < 2 else 974)
		var y := 447 if i % 2 == 0 else 272
		var human := i == 0 or i == (2 if together else 1)
		var text := ("Player 1" if i == 0 else "Player 2") if human else "CPU"
		var tint := Canvas.MINT if i % 2 == 0 else Canvas.GOLD
		c.block(x - 54, y - 17, 108, 34, tint if human else Canvas.NAVY)
		c.center(text, x, y + 7, 19, Canvas.INK if human else tint, c.bold)
	c.label("ON COURT", 657, 575, 16, Canvas.MINT, c.bold)
	c.label(
		[
			"Play head to head without partners.",
			"Team up against two CPU opponents.",
			"Each player has a CPU partner."
		][mode],
		657,
		617,
		21,
		Canvas.PAPER,
		c.bold
	)
	c.label("Choose players and assign controls on the next screen.", 657, 665, 17, Canvas.SOFT)
