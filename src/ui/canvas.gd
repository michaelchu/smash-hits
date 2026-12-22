extends Control

## Shared drawing helpers. Layout coordinates use the 1280 by 800 design size.
const INK := Color("091827")
const NAVY := Color("0e263c")
const PANEL := Color("091929f5")
const PAPER := Color("f5fafc")
const SOFT := Color("a7c0d2")
const MINT := Color("74ffcb")
const GOLD := Color("ffc165")
const LINE := Color("315069")
const WHITE := Color.WHITE

var regular: Font = ThemeDB.fallback_font
var bold := FontVariation.new()
var italic := FontVariation.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bold.base_font = regular
	bold.variation_embolden = 0.55
	italic.base_font = regular
	italic.variation_embolden = 0.8
	italic.variation_transform = Transform2D(Vector2(1, 0.16), Vector2.DOWN, Vector2.ZERO)


func label(
	s: String,
	x: float,
	y: float,
	px: int,
	color := PAPER,
	font: Font = null,
	align := HORIZONTAL_ALIGNMENT_LEFT,
	width := -1.0
) -> void:
	draw_string(
		font if font else regular, Vector2(roundf(x), roundf(y)), s, align, width, px, color
	)


func measure(s: String, px: int, font: Font = null) -> float:
	return (font if font else regular).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func center(s: String, x: float, y: float, px: int, color := PAPER, font: Font = null) -> void:
	label(s, x - measure(s, px, font) * 0.5, y, px, color, font)


func block(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func emblem(x: float, y: float, scale_factor: float = 1.0) -> void:
	draw_set_transform(Vector2(x, y), 0.63, Vector2.ONE * scale_factor)
	var tint := MINT
	for j in 3:
		var a := -11.0 + j * 8.0
		var b := -5.0 + j * 3.7
		draw_colored_polygon(
			PackedVector2Array(
				[Vector2(a, -13), Vector2(a + 6.0, -13), Vector2(b + 2.8, 4), Vector2(b, 4)]
			),
			tint
		)
		tint = PAPER
	draw_circle(Vector2(0, 10), 5.0, GOLD, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)


func wordmark(x: float, y: float, px: int) -> void:
	emblem(x + 0.7 * px, y - px * 0.35, px / 22.0)
	var left := x + 1.8 * px
	label("SMASH", left, y, px, PAPER, italic)
	label("HITS", left + measure("SMASH ", px, italic), y, px, MINT, italic)
