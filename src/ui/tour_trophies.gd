extends "res://src/ui/tour_panel.gd"

const Tour := preload("res://src/progression/tour.gd")
const LIMIT := 6
const GOLD_LIGHT := Color("fff2ac")
const GOLD_DARK := Color("b7661d")
const DURATION := 3.5


class Cup:
	var event: String
	var season: int
	var tier: String
	var points: int

	func _init(year: int, index: int, annual: bool) -> void:
		season = year
		if annual:
			var data: Array = Tour.Circuit.EVENTS[index]
			event = data[2]
			tier = data[3]
			points = data[4]
		else:
			event = Tour.EVENTS[index]
			tier = "Classic tour"


var cups: Array[Cup] = []
var winner: String
var association: String
var celebration := false
var elapsed := 0.0
var offset := 0


# A partial modern season can have exactly as many finishes as a classic season.
static func collection(career: Tour) -> Array[Cup]:
	var awards: Array[Cup] = []
	for row: Dictionary in career.archive:
		_collect(
			awards, row.season, row.finishes, row.finishes.size() == Tour.Circuit.EVENTS.size()
		)
	_collect(awards, career.season, career.finishes, career.circuit != null)
	awards.reverse()
	return awards


static func _collect(awards: Array[Cup], year: int, finishes: Array, annual: bool) -> void:
	for i in finishes.size():
		if finishes[i] == "Champion":
			awards.append(Cup.new(year, i, annual))


func advance(delta: float) -> bool:
	if not celebration or elapsed >= DURATION:
		return false
	elapsed += delta
	return true


func draw(canvas: Canvas, selected_row := 0) -> void:
	canvas.block(601, 198, 617, 517, Canvas.PANEL)
	canvas.block(601, 198, 617, 4, Canvas.GOLD)
	if cups.is_empty():
		canvas.center("Your first trophy awaits", 909, 443, 29, Canvas.GOLD, canvas.bold)
		canvas.center("Win a tournament to add it here.", 909, 489, 20, Canvas.SOFT)
		return
	var cup := cups[clampi(selected_row - offset, 0, cups.size() - 1)]
	var special := cup.tier in ["Major", "Finals"]
	var accent := Canvas.GOLD if special else Canvas.MINT
	var caption := "WORLD CHAMPIONSHIPS" if cup.tier == "Major" else cup.tier.to_upper()
	if cup.points:
		caption += "    /    %d WINNER POINTS" % cup.points
	canvas.center(
		caption, 909, 248, fit(canvas, caption, 555, 18, canvas.bold), accent, canvas.bold
	)
	var centre := Vector2(909, 407)
	for radius in range(138, 15, -6):
		canvas.draw_circle(centre, radius, Color(accent, 0.025))
	if celebration:
		_confetti(canvas, special)
	var rise := 1.0 - pow(1.0 - minf(elapsed / 0.65, 1.0), 3.0) if celebration else 1.0
	_cup(canvas, centre + Vector2.DOWN * (1.0 - rise) * 48, rise, accent, special)
	canvas.center(
		cup.event,
		909,
		581,
		fit(canvas, cup.event, 550, 33, canvas.italic),
		Canvas.PAPER,
		canvas.italic
	)
	canvas.center("SEASON %d    /    CHAMPION" % cup.season, 909, 619, 17, Canvas.GOLD, canvas.bold)
	canvas.block(635, 641, 548, 1, Canvas.LINE)
	var px := fit(canvas, winner, 490, 21, canvas.bold)
	var left := 909 - canvas.measure(winner, px, canvas.bold) / 2
	if association:
		flag(canvas, association, left - 24, 664)
		left += 20
	canvas.label(winner, left, 684, px, Canvas.PAPER, canvas.bold)


func _confetti(canvas: Canvas, special: bool) -> void:
	var colors := [Canvas.GOLD, Canvas.PAPER, Canvas.MINT, Color("ff836b")]
	for i in 100 if special else 65:
		var age := elapsed - (i * 31 % 89) / 85.0
		if age < 0:
			continue
		var y := 265 + 55 * age + 54 * age * age
		if y > 534:
			continue
		var x := 644 + i * 83 % 530 + 21 * sin(i + 4 * age)
		var angle := age * 6 + i
		var arm := Vector2.from_angle(angle) * 5
		canvas.draw_line(Vector2(x, y) - arm, Vector2(x, y) + arm, colors[i % 4], 3, true)


func _cup(canvas: Canvas, centre: Vector2, rise: float, accent: Color, special: bool) -> void:
	canvas.draw_set_transform(centre, 0, Vector2.ONE * (0.65 + 0.35 * rise))
	for side: int in [-1, 1]:
		var grip := Vector2(side * 68, -46)
		canvas.draw_circle(grip, 40, GOLD_DARK, false, 13, true)
		canvas.draw_circle(grip, 40, GOLD_LIGHT, false, 6, true)
		if special:
			for j in 3:
				var ray := Vector2.from_angle(-0.54 + j * 0.45)
				ray.x *= side
				canvas.draw_line(ray * 135, ray * 159, Canvas.GOLD, 3, true)
	canvas.block(-12, 20, 24, 62, GOLD_DARK)
	canvas.block(-9, 20, 10, 62, GOLD_LIGHT)
	canvas.draw_circle(Vector2(0, 49), 17, Canvas.GOLD, true, -1, true)
	canvas.draw_circle(Vector2(0, -36), 72, Canvas.GOLD, true, -1, true)
	canvas.block(-72, -97, 144, 61, Canvas.GOLD)
	canvas.draw_colored_polygon(
		PackedVector2Array(
			[Vector2(-60, -97), Vector2(-31, -97), Vector2(-19, 20), Vector2(-43, 8)]
		),
		GOLD_LIGHT
	)
	canvas.draw_colored_polygon(
		PackedVector2Array(
			[Vector2(44, -97), Vector2(72, -97), Vector2(72, -36), Vector2(56, 7), Vector2(21, 31)]
		),
		GOLD_DARK
	)
	canvas.block(-80, -108, 160, 13, GOLD_LIGHT)
	canvas.block(-80, -97, 160, 5, GOLD_DARK)
	canvas.draw_circle(Vector2(0, -34), 30, Canvas.NAVY, true, -1, true)
	var star := PackedVector2Array()
	for i in 10:
		star.append(
			Vector2.from_angle(i * PI / 5 - PI / 2) * (23 if i % 2 == 0 else 11) + Vector2(0, -34)
		)
	canvas.draw_colored_polygon(star, accent)
	canvas.block(-39, 72, 78, 10, GOLD_LIGHT)
	canvas.block(-58, 82, 116, 32, Canvas.LINE)
	canvas.block(-35, 89, 70, 16, accent)
	canvas.block(-68, 114, 136, 7, Canvas.GOLD)
	canvas.draw_set_transform(Vector2.ZERO)
