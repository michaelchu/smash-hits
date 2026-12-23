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
	"Smash",
	"Drive",
	"Slice"
]


static func shot_keys(action: StringName) -> Array[String]:
	var mint: int = Shared.ACTIONS[0].find_key(action)
	var gold: int = Shared.ACTIONS[1].find_key(action)
	var standard := "Space" if action == &"serve" else "%c" % gold
	return [
		standard,
		"Space" if mint == KEY_SPACE else "%c" % mint,
		"Enter" if gold == KEY_ENTER else "%c" % gold
	]


static func _key(c: Canvas, key: String, x: float, y: float, tint: Color) -> void:
	var width := maxf(34, c.measure(key, 16, c.bold) + 22)
	c.block(x - width / 2, y - 13, width, 29, Canvas.LINE)
	c.block(x - width / 2, y - 14, width, 27, Canvas.NAVY.lightened(0.09))
	c.center(key, x, y + 5, 16, tint, c.bold)


static func _row(c: Canvas, title: String, keys: Array, y: float) -> void:
	c.label(title, 80, y + 6, 18, Canvas.PAPER)
	_key(c, keys[0], 389, y, Canvas.PAPER)
	_key(c, keys[1], 546, y, Canvas.MINT)
	_key(c, keys[2], 674, y, Canvas.GOLD)


static func _group(c: Canvas, y: float, title: String, rows: Array) -> void:
	c.label(title, 796, y, 15, Canvas.MINT, c.bold)
	for pair: Array in rows:
		y += 37
		_key(c, pair[0], 856, y, Canvas.PAPER)
		c.label(pair[1], 937, y + 6, 16, Canvas.PAPER)


static func draw(c: Canvas, browser: bool) -> void:
	c.block(0, 0, 1280, 800, Canvas.INK)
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
	c.center("MINT", 546, 187, 15, Canvas.MINT, c.bold)
	c.center("GOLD", 674, 187, 15, Canvas.GOLD, c.bold)
	c.block(80, 202, 638, 1, Canvas.LINE)
	_row(c, "Move and aim", ["WASD", "WASD", "Arrows"], 228)
	_row(c, "Aim deep / short", ["W / S", "W / S", "Down / Up"], 270)
	_row(c, "Sprint", ["Shift", "C", "N"], 312)
	for i in ACTIONS.size():
		_row(c, LABELS[i], shot_keys(ACTIONS[i]), 354 + i * 42)
	c.block(80, 635, 638, 1, Canvas.LINE)
	c.label("Tap serve for a flick. Hold for 0.5 seconds for a high serve.", 80, 665, 17)
	c.label("Hold a shot to aim. Release when the cue turns mint.", 80, 691, 17)
	c.label("For a jump smash, stop in the ring and smash near the peak.", 80, 717, 17)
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
			["C", "Classic opponent style"],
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
		(
			"Standard keys apply online and on separate keyboards. "
			+ "For local two-player matches, use the pause menu for replay and restart."
		),
		54,
		772,
		16,
		Canvas.SOFT
	)
