extends RefCounted

const Game := preload("res://src/app/game.gd")
const Display := preload("res://src/ui/display.gd")
const Choice := preload("res://src/players/international.gd")
# Logical canvas sizes for 844 by 390 and 667 by 375 phones held sideways.
const SCREENS := [Vector2(1731, 800), Vector2(1423, 800)]
const PAGES := [
	"",
	"play",
	"play solo singles",
	"play solo doubles",
	"play multiplayer online_singles",
	"practice training",
	"settings",
	"tour",
	"tour new slot_0",
	"tour new slot_0 division_0",
	"tour new slot_0 division_0 all_countries",
]


func run(check: Callable, root: Window) -> bool:
	_budget(check)
	var app := Game.new()
	app.career_path = ""
	app.settings_path = ""
	root.add_child(app)
	app.menu.set_anchors_preset(Control.PRESET_TOP_LEFT)
	for screen: Vector2 in SCREENS:
		_pages(check, app, screen)
	_content(check, app)
	_cards(check, app)
	_draw_footer(check, app)
	app.use_phone_layout(false)
	app._home()
	check.call(app.menu._side_panel() == Rect2(), "Title has no side panel")
	app.queue_free()
	root.remove_child(app)
	return true


func _budget(check: Callable) -> void:
	check.call(Display.court_scale(Vector2(1280, 800)) == 1.0, "Full detail at the design size")
	check.call(Display.court_scale(Vector2(640, 400)) == 1.0, "Never supersample a small window")
	var screen := Vector2(2880, 1800)
	var drawn := screen * Display.court_scale(screen)
	check.call(
		absf(drawn.x * drawn.y - Display.COURT_PIXELS) < 10.0,
		"A sharp canvas keeps the court's pixel budget"
	)


# A phone has no keyboard for a second player, and shows fewer, taller rows.
func _content(check: Callable, app: Game) -> void:
	var menu := app.menu
	for phone in [false, true]:
		app.use_phone_layout(phone)
		_open(app, "play")
		var ids := menu.rows.map(func(row: Game.Menu.Entry) -> StringName: return row.id)
		check.call(ids.has(&"locals") != phone, "Phones hide local multiplayer")
		_open(app, "play multiplayer")
		app._choose(&"back", 0)
		check.call(menu.rows[menu.selected].id == &"multiplayer", "Back returns to the same row")
		_open(app, "tour new slot_0 division_0 all_countries")
		var entries := menu.rows.filter(
			func(row: Game.Menu.Entry) -> bool: return String(row.id).begins_with("entry_")
		)
		check.call(entries.size() == (4 if phone else 5), "Phones list fewer players per page")


func _open(app: Game, path: String) -> void:
	app._home()
	for action in path.split(" ", false):
		app._choose(StringName(action), 1)


func _tap(app: Game, at: Vector2) -> void:
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = at
	app.menu.handle(touch)


func _pages(check: Callable, app: Game, screen: Vector2) -> void:
	var menu := app.menu
	menu.size = screen
	var picked: Array[StringName] = []
	for path: String in PAGES:
		app.use_phone_layout(false)
		_open(app, path)
		app.use_phone_layout(true)
		menu.size = screen
		var layout := menu._phone_layout()
		var last := menu.rows.size() - 1
		var bottom := layout.column * Vector2(menu.LEFT, menu._top(last) + menu._spacing())
		check.call(bottom.y <= screen.y, "Rows fit the phone: %s" % path)
		var row := menu._spacing() * layout.column.get_scale().x
		check.call(row > menu._spacing() * 1.2, "Rows grow on a phone: %s" % path)
		var side := menu._side_panel()
		if side.has_area():
			var panel := layout.panel * side
			var edge := layout.column * Vector2(menu.LEFT + menu.WIDTH, 0)
			check.call(panel.position.x > edge.x, "Panel clears the rows: %s" % path)
			check.call(
				Rect2(Vector2.ZERO, screen).encloses(panel), "Panel fits the phone: %s" % path
			)
		# Tap the visible centre of the last row and confirm that row responds.
		menu.chosen.disconnect(app._choose)
		var record := func(id: StringName, _amount: int) -> void: picked.append(id)
		menu.chosen.connect(record)
		picked.clear()
		_tap(app, layout.column * Vector2(menu.LEFT + 100, menu._top(last) + menu._spacing() * 0.4))
		check.call(picked == [menu.rows[last].id], "Tap matches the drawn row: %s" % path)
		menu.chosen.disconnect(record)
		menu.chosen.connect(app._choose)


func _cards(check: Callable, app: Game) -> void:
	_open(app, "play solo doubles")
	app.use_phone_layout(true)
	app.menu.size = SCREENS[0]
	for seat in 4:
		var layout := app.menu._phone_layout()
		_tap(app, layout.panel * (app.menu.cards.bounds(seat).position + Vector2(50, 30)))
		check.call(app.menu.cards.seat == seat, "Tap selects the enlarged player card")


func _draw_footer(check: Callable, app: Game) -> void:
	_open(app, "tour new slot_0 division_0 all_countries")
	for action: String in [
		"entry_%d" % Choice.choice(3), "review", "create_slot", "centre", "bracket"
	]:
		app._choose(StringName(action), 1)
	app.menu.size = SCREENS[0]
	check.call(app.menu.draw_view != null, "Open the draw on a phone")
	# This point is above the shorter desktop footer.
	_tap(app, SCREENS[0] - Vector2(60, 85))
	check.call(app.menu.draw_view == null, "Taller phone footer returns from the draw")
