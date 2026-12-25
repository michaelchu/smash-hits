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
# Smallest size for text after the layout transform. Zero leaves sizes alone.
var legible := 0.0
var _layout := Transform2D.IDENTITY


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bold.base_font = regular
	bold.variation_embolden = 0.55
	italic.base_font = regular
	italic.variation_embolden = 0.8
	italic.variation_transform = Transform2D(Vector2(1, 0.16), Vector2.DOWN, Vector2.ZERO)


## Draw everything that follows inside this transform.
func use_layout(at: Transform2D) -> void:
	_layout = at
	draw_set_transform_matrix(at)


## Add a local transform for one shape. Finish with end_place.
func place(at: Vector2, angle: float, zoom: float) -> void:
	draw_set_transform_matrix(_layout * Transform2D(angle, Vector2.ONE * zoom, 0.0, at))


func end_place() -> void:
	draw_set_transform_matrix(_layout)


## Raise small text toward the legible size. The limit keeps it inside
## spaces laid out for the original size.
func _readable(px: int) -> int:
	const LIMIT := 1.35
	if legible <= 0.0:
		return px
	var wanted := ceili(legible / _layout.get_scale().x)
	return clampi(wanted, px, roundi(px * LIMIT))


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
	# Rasterize enlarged text at its final size. Zero keeps the viewport default.
	px = _readable(px)
	var zoom := _layout.get_scale().x
	var detail := 0.0 if is_equal_approx(zoom, 1.0) else zoom * get_viewport().get_oversampling()
	draw_string(
		font if font else regular,
		Vector2(roundf(x), roundf(y)),
		s,
		align,
		width,
		px,
		color,
		TextServer.JUSTIFICATION_KASHIDA | TextServer.JUSTIFICATION_WORD_BOUND,
		TextServer.DIRECTION_AUTO,
		TextServer.ORIENTATION_HORIZONTAL,
		detail
	)


func measure(s: String, px: int, font: Font = null) -> float:
	px = _readable(px)
	return (font if font else regular).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


func center(s: String, x: float, y: float, px: int, color := PAPER, font: Font = null) -> void:
	label(s, x - measure(s, px, font) * 0.5, y, px, color, font)


func block(x: float, y: float, w: float, h: float, color: Color) -> void:
	draw_rect(Rect2(x, y, w, h), color)


func emblem(x: float, y: float, scale_factor: float = 1.0) -> void:
	place(Vector2(x, y), 0.63, scale_factor)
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
	end_place()


func wordmark(x: float, y: float, px: int) -> void:
	emblem(x + 0.7 * px, y - px * 0.35, px / 22.0)
	var left := x + 1.8 * px
	label("SMASH", left, y, px, PAPER, italic)
	label("HITS", left + measure("SMASH ", px, italic), y, px, MINT, italic)
