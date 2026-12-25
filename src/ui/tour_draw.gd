extends RefCounted

const Canvas := preload("res://src/ui/canvas.gd")
const PanelView := preload("res://src/ui/tour_panel.gd")
const Tour := preload("res://src/progression/tour.gd")
const Roster := preload("res://src/players/roster.gd")
const LABELS := ["R64", "R32", "R16", "QF", "SF", "F"]
const FOOT := [
	"↑    Match    ↓", "←    Round    →", "Tab  Player", "Enter  Profile", "M  My path", "Esc  Back"
]
const PHONE_FOOT := ["↑    Match    ↓", "←    Round    →", "Player", "Profile", "My path", "Back"]
const FOOTER := 53.0
# Phones drop the logo line and give its height to the footer buttons.
const PHONE_LIFT := 44.0
var phone := false
var lift: float:
	get:
		return PHONE_LIFT if phone else 0.0
var footer: float:
	get:
		return FOOTER + lift
var career: Tour
var event: int
var stage: int
# Retain the opening match when moving right so Left retraces the same branch.
var leaf: int
var side: int
var rounds: int
var mine: int
var last_stage: int
var matchup: int:
	get:
		return leaf >> stage
var first: int:
	get:
		return maxi(0, stage - 3)
var start: int:
	get:
		return ((leaf >> first) >> 3) * 8


func _init(c: Tour, index: int) -> void:
	career = c
	locate(index)


func locate(index: int) -> void:
	event = index
	rounds = career.round_count(event)
	mine = career.path_position(event, 0)
	last_stage = -1
	for r in rounds:
		var info := career.match_info(event, r, mine >> r)
		if info.ids.has(career.athlete) or (last_stage >= 0 and info.ids.is_empty()):
			last_stage = r
		else:
			break
	home()


func home() -> void:
	leaf = mine
	stage = career.current_stage() if event == career.event_index else rounds - 1
	if last_stage >= 0:
		stage = mini(stage, last_stage)
	_pick()


func _pick() -> void:
	var ids: Array = career.match_info(event, stage, matchup).ids
	side = int(ids.size() == 2 and (ids[0] < 0 or (ids[0] == career.athlete and ids[1] >= 0)))


func move_match(delta: int) -> void:
	leaf = posmod(leaf + (delta << stage), 1 << (rounds - 1))
	_pick()


func move_round(delta: int) -> void:
	stage = clampi(stage + delta, 0, rounds - 1)
	_pick()


func _profile() -> StringName:
	var ids: Array = career.match_info(event, stage, matchup).ids
	if ids.size() > side and ids[side] >= 0:
		return StringName("entry_%d" % ids[side])
	return &""


func input(e: InputEvent, area: Vector2) -> StringName:
	if e is InputEventMouseButton and e.pressed:
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				move_match(-1)
			MOUSE_BUTTON_WHEEL_DOWN:
				move_match(1)
			MOUSE_BUTTON_LEFT:
				return _click(e.position, area)
	elif e.is_action_pressed(&"ui_up", true):
		move_match(-1)
	elif e.is_action_pressed(&"ui_down", true):
		move_match(1)
	elif e.is_action_pressed(&"ui_left", true):
		move_round(-1)
	elif e.is_action_pressed(&"ui_right", true):
		move_round(1)
	elif e.is_action_pressed(&"ui_accept"):
		return _profile()
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_M:
				home()
			KEY_TAB:
				_switch()
			KEY_Q:
				locate(posmod(event - 1, career.event_index + 1))
			KEY_E:
				locate(posmod(event + 1, career.event_index + 1))
	return &""


func _switch() -> void:
	var ids: Array = career.match_info(event, stage, matchup).ids
	if ids.size() == 2 and ids[1 - side] >= 0:
		side = 1 - side


func _click(at: Vector2, area: Vector2) -> StringName:
	if at.y >= area.y - footer:
		var width := area.x / FOOT.size()
		var item := clampi(int(at.x / width), 0, FOOT.size() - 1)
		var delta := -1 if fmod(at.x, width) < width / 2 else 1
		match item:
			0:
				move_match(delta)
			1:
				move_round(delta)
			2:
				_switch()
			3:
				return _profile()
			4:
				home()
			5:
				return &"back"
	elif at.y < (90.0 if phone else 68.0) and at.x >= 950:
		locate(posmod(event + (-1 if at.x < 1095 else 1), career.event_index + 1))
	else:
		return _hit_match(at)
	return &""


func _hit_match(at: Vector2) -> StringName:
	for r in range(first, mini(first + 4, rounds)):
		var col := r - first
		if at.x < 43 + 306 * col or at.x > 315 + 306 * col:
			continue
		if at.y >= 125 - lift and at.y < 179 - lift:
			move_round(r - stage)
			break
		for i in _count(col):
			var y := _center(col, i)
			if absf(at.y - y) > 30:
				continue
			var index := (start >> col) + i
			if leaf >> r != index:
				leaf = index << r
			stage = r
			side = int(at.y >= y)
			return _profile()
	return &""


func _count(col: int) -> int:
	return mini(8, 1 << (rounds - first - 1)) >> col


func _center(col: int, i: int) -> float:
	return 179 - lift + 560.0 * (i + 0.5) / _count(col)


func draw(m: Canvas) -> void:
	m.block(0, 0, m.size.x, m.size.y, Color("051525ad"))
	if not phone:
		m.wordmark(43, 50, 21)
		m.label("WORLD TOUR    /    TOURNAMENT DRAW", 288, 49, 15, m.MINT, m.bold)
	m.label(career.event_title(event), 42, 111 - lift, 40, m.PAPER, m.italic)
	m.center(
		"‹  Q     EVENT %d OF %d     E  ›" % [event + 1, career.event_count],
		1095,
		49,
		16,
		m.SOFT,
		m.bold
	)
	var groups := maxi(1, (1 << (rounds - first - 1)) >> 3)
	var section := "SECTION %d OF %d" % [1 + (start >> 3), groups] if groups > 1 else "FINAL ROUNDS"
	m.label(section, 660, 47, 16, m.SOFT, m.bold)
	var info := career.match_info(event, stage, matchup)
	var status := "Match %d    /    %s" % [matchup + 1, info.score]
	m.label(
		status, 660, 101 - lift * 0.5, PanelView.fit(m, status, 350, 18, m.bold), m.GOLD, m.bold
	)
	if last_stage >= 0:
		m.block(1040, 94 - lift * 0.5, 35, 3, m.MINT)
		m.label("Your path", 1090, 102 - lift * 0.5, 18, m.PAPER, m.bold)
	for r in range(first, mini(first + 4, rounds)):
		_column(m, r)
	m.block(0, m.size.y - footer, m.size.x, footer, m.INK)
	for j in FOOT.size():
		var hint: String = PHONE_FOOT[j] if phone else FOOT[j]
		if j == 4 and last_stage < 0:
			hint = "Reset view" if phone else "M  Reset view"
		if j == 3 and _profile() == &"":
			hint = "Awaiting players"
		m.center(
			hint,
			(j + 0.5) * m.size.x / FOOT.size(),
			m.size.y - footer * 0.5 + 6,
			22 if phone else 17,
			m.PAPER,
			m.bold
		)


func _column(m: Canvas, r: int) -> void:
	var col := r - first
	var x := 43 + col * 306
	var ink := Canvas.MINT if r == stage else Canvas.SOFT
	m.label(Tour.Model.ROUNDS[r + 6 - rounds].to_upper(), x, 156 - lift, 17, ink, m.bold)
	m.block(x, 169 - lift, 272, 2, ink if r == stage else Canvas.LINE)
	for i in _count(col):
		var index: int = (start >> col) + i
		var y := _center(col, i)
		var path := r <= last_stage and index == mine >> r
		if col < 3 and r + 1 < rounds:
			var dest := _center(col + 1, i >> 1)
			var active := path and r < last_stage
			var color := Canvas.MINT if active else Color("557792")
			m.draw_polyline(
				PackedVector2Array(
					[Vector2(x + 272, y), Vector2(x + 289, y), Vector2(x + 289, dest)]
				),
				color,
				3 if active else 1.5
			)
			if i % 2 == 0:
				var route := r < last_stage and index >> 1 == mine >> (r + 1)
				m.block(x + 289, dest - 1, 17, 2, Canvas.MINT if route else Color("557792"))
			m.label(
				str(index + 1), x + 275, y - 6 if i % 2 == 0 else y + 17, 12, Canvas.SOFT, m.bold
			)
		_card(m, Vector2(x, y), r, index, path)


func _card(m: Canvas, p: Vector2, r: int, index: int, path: bool) -> void:
	var focused := stage == r and matchup == index
	var info := career.match_info(event, r, index)
	m.block(p.x, p.y - 30, 272, 60, Color("123e47") if path else Color("102a40"))
	if path:
		m.block(p.x, p.y - 30, 4, 60, m.MINT)
	if focused:
		m.draw_rect(Rect2(p.x - 1, p.y - 31, 274, 62), m.GOLD, false, 2)
	for n in 2:
		var y := p.y - 7 + 26 * n
		if info.ids.is_empty():
			var prev := index * 2 + n
			var text := "Winner of %s match %d" % [LABELS[r + 5 - rounds], prev + 1]
			var on_path := path and prev == mine >> (r - 1)
			m.label(text, p.x + 16, y, 16, m.MINT if on_path else m.SOFT, m.bold)
			continue
		var id: int = info.ids[n]
		if id < 0:
			m.label("Bye", p.x + 55, y, 16, m.SOFT)
			continue
		var player := Roster.player(id)
		var name := Roster.Teams.label(id) if Roster.Teams.valid(id) else player.title
		PanelView.flag(m, player.association, p.x + 11, y - 18)
		var own := id == career.athlete
		var tag := "YOU" if own else ""
		if info.score != "Upcoming":
			tag = "W" if n == 0 else ""
			if info.score.contains("–"):
				var points := PackedStringArray()
				for game in info.score.split(", "):
					points.append(game.get_slice("–", n))
				tag = " ".join(points)
		var width := m.measure(tag, 15, m.bold)
		var color := (
			Canvas.MINT
			if own
			else (Canvas.SOFT if n == 1 and info.score != "Upcoming" else Canvas.PAPER)
		)
		m.label(name, p.x + 51, y, PanelView.fit(m, name, 197 - width, 17, m.bold), color, m.bold)
		m.label(tag, p.x + 259 - width, y, 15, m.GOLD if n == 0 and not own else color, m.bold)
		if focused and n == side:
			m.block(p.x + 265, y - 14, 4, 17, m.GOLD)
