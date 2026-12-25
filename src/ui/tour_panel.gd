extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
# Draw commands refer to a texture RID until the next canvas redraw.
static var flags: Dictionary[String,Texture2D] = {}
var title: String
var lines := PackedStringArray()
var tree: Array[PackedStringArray] = []
var selected := 0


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


func draw(canvas: Canvas, _selected_row := 0) -> void:
	canvas.block(601, 198, 617, 517, Canvas.PANEL)
	canvas.block(601, 198, 617, 4, Canvas.MINT)
	canvas.label(title, 628, 244, 20, Canvas.MINT, canvas.bold)
	if not tree.is_empty():
		_bracket(canvas)
		return
	var gap := minf(82, 436.0 / maxi(1, lines.size()))
	for i in lines.size():
		var y := 259 + i * gap
		var parts := lines[i].split("|")
		var code := parts[2] if parts.size() > 2 else ""
		var start := 628 if code.is_empty() else 672
		flag(canvas, code, 628, y + gap * 0.5 - 11)
		var value := parts[1] if parts.size() > 1 else ""
		var px := fit(canvas, value, 255, 18, canvas.bold)
		var w := canvas.measure(value, px, canvas.bold)
		canvas.label(
			parts[0],
			start,
			y + gap * 0.5 + 7,
			fit(canvas, parts[0], 1170 - start - w, 21, canvas.bold),
			Canvas.PAPER,
			canvas.bold
		)
		canvas.label(value, 1190 - w, y + gap * 0.5 + 7, px, Canvas.GOLD, canvas.bold)
		canvas.block(628, y + gap - 1, 562, 1, Canvas.LINE)


func _bracket(canvas: Canvas) -> void:
	# Two adjacent matches feed one match in the following round.
	for i in tree.size():
		var x := 625 if i < 2 else 930
		var y := 288 + i * 196 if i < 2 else 386
		if i < 2 and tree.size() == 3:
			canvas.draw_polyline(
				PackedVector2Array(
					[
						Vector2(897, y + 72),
						Vector2(912, y + 72),
						Vector2(912, 458),
						Vector2(930, 458)
					]
				),
				Canvas.MINT,
				2
			)
		var data := tree[i]
		canvas.block(x, y, 272, 144, Canvas.NAVY)
		canvas.block(x, y, 4, 144, Canvas.GOLD if selected == i else Canvas.LINE)
		for side in 2:
			var name := data[side]
			flag(canvas, data[side + 3], x + 12, y + 12 + 43 * side)
			canvas.label(
				name,
				x + 52,
				y + 31 + 43 * side,
				fit(canvas, name, 210, 17, canvas.bold),
				Canvas.MINT if name.begins_with("You") else Canvas.PAPER,
				canvas.bold
			)
		canvas.label(data[2], x + 14, y + 122, 16, Canvas.GOLD, canvas.bold)
