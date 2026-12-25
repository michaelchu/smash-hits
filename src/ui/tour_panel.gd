extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
const PANEL := Rect2(601, 198, 617, 517)
# Draw commands refer to a texture RID until the next canvas redraw.
static var flags: Dictionary[String,Texture2D] = {}
var title: String
var headline: String
var caption: String
var choices: Dictionary = {}
var comparison: Array[PackedStringArray] = []
var lines := PackedStringArray()


static func flag(canvas: Canvas, code: String, x: float, y: float) -> void:
	if code.is_empty():
		return
	var path := "res://assets/flags/%s.svg" % code
	if not flags.has(code) and ResourceLoader.exists(path):
		flags[code] = load(path)
	if flags.has(code):
		canvas.draw_texture_rect(flags[code], Rect2(x, y, 32, 24), false)


static func fit(canvas: Canvas, s: String, width: float, px: int, font: Font) -> int:
	return clampi(floori(px * width / maxf(1, canvas.measure(s, px, font))), 11, px)


func advance(_delta: float) -> bool:
	return false


func draw(canvas: Canvas, selected_row := 0) -> void:
	if choices.has(selected_row):
		choices[selected_row].draw(canvas)
		return
	canvas.draw_rect(PANEL, Canvas.PANEL)
	canvas.block(601, 198, 617, 4, Canvas.MINT)
	canvas.label(
		title, 628, 239, fit(canvas, title, 562, 17, canvas.bold), Canvas.MINT, canvas.bold
	)
	var top := 258.0
	if headline:
		canvas.label(
			headline,
			628,
			283,
			fit(canvas, headline, 562, 31, canvas.bold),
			Canvas.PAPER,
			canvas.bold
		)
		top = 307
	if caption:
		canvas.label(
			caption, 628, top + 11, fit(canvas, caption, 562, 18, canvas.regular), Canvas.SOFT
		)
		top += 36
	if not comparison.is_empty():
		canvas.block(620, top, 579, comparison.size() * 37 + 12, Canvas.NAVY)
		for i in comparison.size():
			var row := comparison[i]
			var y := top + 31 + i * 37
			canvas.label(row[0], 637, y, 17, Canvas.SOFT, canvas.bold)
			for side in 2:
				var value := row[side + 1]
				canvas.center(
					value,
					903 + side * 188,
					y,
					fit(canvas, value, 178, 18, canvas.bold),
					Canvas.MINT if i == 0 else Canvas.PAPER,
					canvas.bold
				)
		top += comparison.size() * 37 + 24
	var gap := minf(72, (699 - top) / maxi(1, lines.size()))
	for i in lines.size():
		var y := top + i * gap
		var parts := lines[i].split("|")
		var code := parts[2] if parts.size() > 2 else ""
		var start := 637 if code.is_empty() else 681
		var value := parts[1] if parts.size() > 1 else ""
		var px := fit(canvas, value, 300, 20, canvas.bold)
		var w := canvas.measure(value, px, canvas.bold)
		if i == 0 and comparison.is_empty():
			canvas.block(620, y, 579, gap, Canvas.NAVY)
		elif i > 0:
			canvas.block(637, y, 545, 1, Canvas.LINE)
		if not code and px < 16 and gap >= 48:
			canvas.label(parts[0], start, y + gap * 0.5 - 5, 15, Canvas.SOFT, canvas.bold)
			canvas.label(
				value,
				start,
				y + gap * 0.5 + 17,
				fit(canvas, value, 545, 18, canvas.bold),
				Canvas.PAPER,
				canvas.bold
			)
			continue
		flag(canvas, code, 637, y + gap * 0.5 - 11)
		canvas.label(
			parts[0],
			start,
			y + gap * 0.5 + 7,
			fit(canvas, parts[0], 1168 - start - w, 19, canvas.bold),
			Canvas.SOFT if value and not code else Canvas.PAPER,
			canvas.bold
		)
		canvas.label(
			value,
			1182 - w,
			y + gap * 0.5 + 7,
			px,
			Canvas.GOLD if i == 0 or code else Canvas.PAPER,
			canvas.bold
		)
