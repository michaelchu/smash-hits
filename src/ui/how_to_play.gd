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

const TABS := ["Controls", "Shots & timing", "Replay"]
const SCHEME := Rect2(865, 111, 355, 53)
const TOUCH_SIZE := 5
const TOUCH := [
	[
		[
			"HIT BUTTON",
			[
				["Tap", "Place it. A tap never smashes."],
				["Hold, then release", "Smash a high shuttle."],
				["Swipe up", "Clear or lift to the back."],
				["Swipe down", "Drop it just over the net."],
				["Swipe sideways", "Drive it fast and flat."]
			]
		],
		[
			"MOVE & AIM",
			[
				["Move", "Push gently for small steps."],
				["Sprint", "Push to the edge and keep going."],
				["Aim", "Hold HIT, then push MOVE."],
				["Set your feet", "Holding or swiping HIT stops you."],
				["Disguise", "Hold, then swipe down to drop."]
			]
		]
	],
	[
		[
			"SERVING",
			[
				["Flick serve", "Tap HIT."],
				["High serve", "Hold for half a second."],
				["Short serve", "Swipe down on HIT."],
				["Aim", "Hold HIT and push MOVE."]
			]
		],
		[
			"RETURN RING",
			[
				["Mint    /    Attack", "Hold to smash near the peak."],
				["Gold    /    Net shot", "Swipe down for a soft touch."],
				["Orange    /    Defense", "Tap, or swipe up for time."],
				["Diving save", "Push toward it and tap HIT."]
			]
		]
	],
	[
		[
			"INSTANT REPLAY    /    OFFLINE",
			[
				["Open", "Tap the menu, then Replay."],
				["Close", "Tap the menu, then Replay again."],
				["Pause or resume", "Tap the menu, then Pause."],
				["Change speed", "Tap HIT."]
			]
		],
		[
			"MATCH MENU",
			[
				["Pause / menu", "Settings, help and main menu."],
				["Restart", "Start a friendly or drill again."],
				["Replay", "Watch the last rally."],
				["Online matches", "Play continues while it is open."]
			]
		]
	]
]
var phone := false
var touch := false
var tab := 0
var shared := false
var swapped := false
var partners := false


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


func tab_rect(i: int) -> Rect2:
	return Rect2(54 + 242 * i, 111, 232, 53)


## Phones accept taps just outside these buttons.
func target(rect: Rect2) -> Rect2:
	return rect.grow(20.0) if phone else rect


func handle(e: InputEvent) -> bool:
	if (
		e.is_action_pressed(&"ui_left")
		or e.is_action_pressed(&"ui_right")
		or e.is_action_pressed(&"ui_focus_next")
		or e.is_action_pressed(&"ui_focus_prev")
	):
		var previous := e.is_action_pressed(&"ui_left") or e.is_action_pressed(&"ui_focus_prev")
		tab = posmod(tab + (-1 if previous else 1), TABS.size())
		return true
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_C and tab == 0:
		shared = not shared
		return true
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		for i in TABS.size():
			if target(tab_rect(i)).has_point(e.position):
				tab = i
				return true
		if tab == 0 and not touch and target(SCHEME).has_point(e.position):
			shared = not shared
			return true
	return false


func draw(c: Canvas, browser: bool) -> void:
	c.block(0, 0, c.size.x, c.size.y, Canvas.INK)
	c.wordmark(54, 67, 22)
	c.label("How to play", 324, 72, 38, Canvas.PAPER, c.italic)
	c.draw_rect(BACK, Canvas.NAVY)
	c.center("Back" if touch else "Back   /   Enter", 1140, 68, 17, Canvas.PAPER, c.bold)
	for i in TABS.size():
		var rect := tab_rect(i)
		c.draw_rect(rect, Canvas.MINT if tab == i else Canvas.NAVY)
		c.center(
			TABS[i], rect.get_center().x, 144, 20, Canvas.INK if tab == i else Canvas.PAPER, c.bold
		)
	if touch:
		_touch(c)
		return
	if tab == 0:
		c.draw_rect(SCHEME, Canvas.NAVY)
		c.center(
			"C    Shared keyboard" if shared else "C    Standard controls",
			1042,
			144,
			18,
			Canvas.MINT,
			c.bold
		)
		_controls(c, browser)
	elif tab == 1:
		_panel(
			c,
			54,
			"SERVING & AIM",
			[
				["Flick serve", "Tap the serve key."],
				["High serve", "Hold serve for half a second."],
				["Short serve", "Use the drop key when serving."],
				["Aim", "Hold a shot and move to aim. Release on green."]
			]
		)
		_panel(
			c,
			650,
			"RETURN RING",
			[
				["Mint    /    Attack", "Stop in the ring and smash near the jump peak."],
				["Gold    /    Net shot", "Use a drop to keep the shuttle near the net."],
				["Orange    /    Defense", "Lift or clear to gain time to recover."],
				["Diving save", "Move toward a low shuttle and tap auto hit."]
			]
		)
	else:
		_panel(
			c,
			54,
			"INSTANT REPLAY    /    OFFLINE",
			[
				["T", "Open or close the replay."],
				["Pause menu", "Choose Instant replay after play begins."],
				["P", "Pause or resume playback."],
				["Space", "Change playback speed."]
			]
		)
		_panel(
			c,
			650,
			"REVIEW A RALLY",
			[
				["Left / Right", "Seek through the rally."],
				["Left / Right while paused", "Step through the action frame by frame."],
				["C", "Switch camera."],
				["Esc", "Leave replay."]
			]
		)
	c.label("Left / Right    Change tab", 54, 770, 17, Canvas.SOFT, c.bold)
	if tab == 0:
		c.label("C    Switch controls", 422, 770, 17, Canvas.SOFT, c.bold)
	c.label("Esc    Back", 1103, 770, 17, Canvas.SOFT, c.bold)


func _touch(c: Canvas) -> void:
	var left: Array = TOUCH[tab][0]
	var right: Array = TOUCH[tab][1]
	_panel(c, 54, left[0], left[1], TOUCH_SIZE)
	_panel(c, 650, right[0], right[1], TOUCH_SIZE)


func _panel(c: Canvas, x: int, title: String, items: Array, grow := 0) -> void:
	c.block(x, 191, 575, 532, Canvas.NAVY)
	c.label(title, x + 28, 234, 17 + grow, Canvas.MINT, c.bold)
	var row := 111 if items.size() < 5 else 92
	for i in items.size():
		var y := 260 + i * row
		c.block(x + 28, y, 519, 1, Canvas.LINE)
		c.label(items[i][0], x + 28, y + row * 0.37, 21 + grow, Canvas.PAPER, c.bold)
		c.label(items[i][1], x + 28, y + row * 0.7, 18 + grow, Canvas.SOFT)


func _controls(c: Canvas, browser: bool) -> void:
	c.block(54, 191, 575, 532, Canvas.NAVY)
	c.label("ON COURT", 80, 234, 17, Canvas.MINT, c.bold)
	var colors: Array[Color] = [Canvas.MINT, Canvas.MINT if partners else Canvas.GOLD]
	if swapped:
		colors.reverse()
	if shared:
		c.center("PLAYER 2" if swapped else "PLAYER 1", 404, 234, 15, colors[0], c.bold)
		c.center("PLAYER 1" if swapped else "PLAYER 2", 548, 234, 15, colors[1], c.bold)
	else:
		c.center("STANDARD", 514, 234, 16, Canvas.PAPER, c.bold)
	c.block(80, 253, 520, 1, Canvas.LINE)
	var keys: Array = [
		["WASD", "WASD", "Arrows"],
		[
			"W / S",
			"S / W" if swapped and not partners else "W / S",
			"Up / Down" if partners or swapped else "Down / Up"
		],
		["Shift", "Left Shift", "Right Shift"]
	]
	for action: StringName in ACTIONS:
		keys.append(shot_keys(action))
	var names := ["Move and aim", "Aim deep / short", "Fine positioning"] + LABELS
	for i in keys.size():
		var y := 282 + i * 45
		c.label(names[i], 80, y + 6, 18, Canvas.PAPER)
		if shared:
			for side in 2:
				_key(c, keys[i][side + 1], 404 + side * 144, y, colors[side])
		else:
			_key(c, keys[i][0], 514, y, Canvas.PAPER)
	_panel(
		c,
		650,
		"MATCH CONTROLS",
		[
			["P / Esc" if browser else "Esc", "Pause or go back. M toggles sound."],
			["Space    /    R", "Receive or continue. R restarts a friendly or drill."],
			[
				"Shared keyboard" if shared else "Singles friendly    /    Before first serve",
				(
					"Use the keys in your column on the left."
					if shared
					else "F changes format, V difficulty and C CPU style."
				)
			],
			[
				"Two keyboards" if shared else "Online doubles    /    Q and E",
				(
					"Use standard keys. Aim deep with W near or S far."
					if shared
					else "Call Mine or Yours. Use standard controls online."
				)
			]
		]
	)
