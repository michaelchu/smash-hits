extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
const Shared := preload("res://src/controllers/shared_keyboard.gd")
const BACK := Rect2(1054, 38, 172, 46)
const ACTIONS := [&"serve", &"drop", &"clear", &"drop", &"smash", &"drive", &"slice"]
const LABELS := [
	"Serve or auto hit",
	"Short serve",
	"Clear or lift",
	"Drop or net shot",
	"Smash or kill",
	"Drive",
	"Slice"
]


static func shot_keys(action: StringName) -> Array[String]:
	var one: int = Shared.ACTIONS[0].find_key(action)
	var two: int = Shared.ACTIONS[1].find_key(action)
	var standard := "Space" if action == &"serve" else "%c" % two
	return [
		standard,
		"Space" if one == KEY_SPACE else "%c" % one,
		"Enter" if two == KEY_ENTER else "%c" % two
	]


static func _key(c: Canvas, key: String, x: float, y: float, tint: Color) -> void:
	var width := maxf(34, c.measure(key, 16, c.bold) + 22)
	c.block(x - width / 2, y - 13, width, 29, Canvas.LINE)
	c.block(x - width / 2, y - 14, width, 27, Canvas.NAVY.lightened(0.09))
	c.center(key, x, y + 5, 16, tint, c.bold)


static func _row(c: Canvas, title: String, keys: Array, y: float, tints: Array[Color]) -> void:
	c.label(title, 80, y + 6, 18, Canvas.PAPER)
	_key(c, keys[0], 389, y, Canvas.PAPER)
	_key(c, keys[1], 546, y, tints[0])
	_key(c, keys[2], 674, y, tints[1])


static func _group(c: Canvas, y: float, title: String, rows: Array) -> void:
	c.label(title, 796, y, 15, Canvas.MINT, c.bold)
	for pair: Array in rows:
		y += 37
		_key(c, pair[0], 856, y, Canvas.PAPER)
		c.label(pair[1], 937, y + 6, 16, Canvas.PAPER)


static func draw(c: Canvas, browser: bool, swapped: bool, partners: bool) -> void:
	c.block(0, 0, c.size.x, c.size.y, Canvas.INK)
	c.wordmark(54, 50, 19)
	c.label("How to play", 54, 105, 42, Canvas.PAPER, c.italic)
	c.label("RETURN RING", 473, 89, 14, Canvas.SOFT, c.bold)
	var colors := [Canvas.MINT, Canvas.GOLD, Color("ff9759")]
	for i in 3:
		var x := 617 + 126 * i
		c.draw_circle(Vector2(x, 83), 8, colors[i], false, 3, true)
		c.label(["Attack", "Net shot", "Defense"][i], x + 18, 89, 16, Canvas.PAPER)
	if OS.is_debug_build():
		c.label("F8    Tactics overlay", 1055, 110, 14, Canvas.SOFT)
	c.block(BACK.position.x, BACK.position.y, BACK.size.x, BACK.size.y, Canvas.MINT)
	c.center("Back     /     Enter", BACK.get_center().x, 67, 17, Canvas.INK, c.bold)
	c.block(54, 132, 690, 602, Canvas.NAVY)
	c.block(54, 132, 690, 3, Canvas.MINT)
	c.label("ON COURT", 80, 187, 15, Canvas.MINT, c.bold)
	c.center("STANDARD", 389, 187, 15, Canvas.PAPER, c.bold)
	c.center("SHARED KEYBOARD", 610, 163, 13, Canvas.SOFT, c.bold)
	var tints: Array[Color] = [Canvas.MINT, Color("81cdff") if partners else Canvas.GOLD]
	if swapped:
		tints.reverse()
	c.center("PLAYER 2" if swapped else "PLAYER 1", 546, 187, 15, tints[0], c.bold)
	c.center("PLAYER 1" if swapped else "PLAYER 2", 674, 187, 15, tints[1], c.bold)
	c.block(80, 202, 638, 1, Canvas.LINE)
	_row(c, "Move and aim", ["WASD", "WASD", "Arrows"], 228, tints)
	_row(
		c,
		"Aim deep / short",
		[
			"W / S",
			"S / W" if swapped and not partners else "W / S",
			"Up / Down" if partners or swapped else "Down / Up"
		],
		270,
		tints
	)
	_row(c, "Fine positioning", ["Shift", "Left Shift", "Right Shift"], 312, tints)
	for i in ACTIONS.size():
		_row(c, LABELS[i], shot_keys(ACTIONS[i]), 352 + i * 36, tints)
	c.label("Hold Shift for small steps. Release to run and auto-sprint.", 80, 608, 17, Canvas.MINT)
	c.block(80, 623, 638, 1, Canvas.LINE)
	c.label("Tap serve for a flick. Hold for 0.5 seconds for a high serve.", 80, 647, 17)
	c.label("Hold a shot to aim. Release when the cue turns green.", 80, 670, 17)
	c.label("For a jump smash, stop in the ring and smash near the peak.", 80, 693, 17)
	c.label("Dive toward a low shuttle beyond lunge range. Tap auto hit as you move.", 80, 716, 17)
	c.block(768, 132, 458, 602, Canvas.NAVY)
	c.block(768, 132, 458, 3, Canvas.GOLD)
	_group(
		c,
		167,
		"MATCH",
		[
			["P / Esc" if browser else "Esc", "Pause or go back"],
			["M", "Toggle sound"],
			["R", "Restart a friendly or drill"],
			["Space", "Receive, continue, drill or rematch"],
			["Q / E", "Mine / Yours in online doubles"],
		]
	)
	c.block(796, 382, 402, 1, Canvas.LINE)
	_group(
		c,
		411,
		"BEFORE FIRST SERVE   /   SINGLES FRIENDLY",
		[
			["F / V", "Format / difficulty"],
			["C", "Default opponent style"],
		]
	)
	c.block(796, 512, 402, 1, Canvas.LINE)
	_group(
		c,
		541,
		"REPLAY   /   OFFLINE",
		[
			["T", "Open or close replay"],
			["P / Space", "Pause / change speed"],
			["Left / Right", "Seek or step while paused"],
			["C / Esc", "Camera / exit replay"],
		]
	)
	c.label(
		"On separate keyboards, aim deep with W on the near court or S on the far court.",
		54,
		760,
		16,
		Canvas.SOFT
	)
	c.label(
		"Use standard keys online and on separate keyboards. Pause to replay locally.",
		54,
		784,
		16,
		Canvas.SOFT
	)
