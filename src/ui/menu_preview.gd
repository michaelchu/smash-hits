extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
const Training := preload("res://src/progression/training.gd")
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


static func _court(c: Canvas) -> void:
	c.block(620, 123, 592, 583, Canvas.PANEL)
	c.block(620, 123, 592, 4, Canvas.MINT)
	c.block(657, 255, 518, 269, Color("0b615c"))
	var line := Color(Canvas.PAPER, 0.43)
	for x in [668, 706, 916, 1126, 1164]:
		c.block(x, 265, 2, 249, line)
	for y in [265, 283, 346, 432, 495, 514]:
		c.block(668, y, 498, 2, line)
	c.block(650, 388, 532, 4, Canvas.PAPER)


static func training(c: Canvas, drill: int, tip: String) -> void:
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
	var y: int = [290, 367, 327, 290, 455][drill]
	for i in 2:
		var p := Vector2(741 + 350 * i, y)
		var tint := Canvas.GOLD if i == 0 else Canvas.PAPER
		c.draw_circle(p, 23, Color(tint, 0.18))
		c.draw_circle(p, 23, tint, false, 3, true)
		c.center(str(i + 1), p.x, p.y + 6, 17, tint, c.bold)
	var origin := Vector2(916, 458)
	c.draw_dashed_line(origin, Vector2(765, y + 5), Canvas.MINT, 2, 8)
	c.draw_circle(origin, 11, Canvas.MINT)
	c.center("YOU", 916, 493, 14, Canvas.PAPER, c.bold)
	c.label(KEYS[drill], 657, 568, 21, Canvas.MINT, c.bold)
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
		var x := 916 if mode == 0 else (792 if i < 2 else 1040)
		var y := 457 if i % 2 == 0 else 320
		var human := i == 0 or i == (2 if together else 1)
		var text := ("Player 1" if i == 0 else "Player 2") if human else "CPU"
		var tint := Canvas.MINT if i % 2 == 0 else Canvas.GOLD
		c.block(x - 87, y - 24, 174, 48, tint if human else Canvas.NAVY)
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
