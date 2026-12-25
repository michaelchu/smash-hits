extends RefCounted

const Feet := preload("res://src/simulation/footwork.gd")
const Command := preload("res://src/simulation/player_command.gd")
const ACTIONS := [
	&"serve",
	&"restart",
	&"format",
	&"level",
	&"style",
	&"clear",
	&"drop",
	&"smash",
	&"drive",
	&"slice"
]


## Keep the press and release distinct even when a tap falls between samples.
## Each player owns a separate buffer, including on a shared keyboard.
class Buttons:
	var _pending: StringName = &""
	var _held: StringName = &""
	var _active := false

	func clear() -> void:
		_pending = &""
		_held = &""
		_active = false

	func capture(action: StringName, pressed: bool) -> void:
		if not pressed:
			if action == _held:
				_held = &""
			return
		if _pending == &"restart" or action == _held:
			return
		var shot := &"hit" if action == &"serve" else action
		var charge: Variant = Command.CHARGES.find_key(shot)
		_held = action if charge != null else &""
		_pending = charge if charge != null else action

	func take_action() -> StringName:
		if _pending != &"":
			var action := _pending
			_pending = &""
			_active = Command.CHARGES.has(action)
			return action
		if not _active:
			return &""
		if _held != &"":
			return &"hold"
		_active = false
		return &"release"


var _buttons := Buttons.new()
var _gesture: JavaScriptObject
# Outlives the press, so a swipe that ends on release still gets its name.
var _feedback: JavaScriptObject
var _stroke := Command.Gesture.NONE
var _shown := ""
var _steering := false


func gesture() -> Command.Gesture:
	return _stroke


func show_charge(amount: float, stroke := "", steering := false) -> void:
	if _gesture:
		_gesture.power = amount
		if steering != _steering:
			_steering = steering
			_gesture.steering = steering
	if _feedback and stroke != _shown:
		_shown = stroke
		_feedback.stroke = stroke


## Read a drag measured in button radii. Only its direction matters, and thumbs
## drift sideways, so lean toward the vertical strokes.
static func swipe(drag: Vector2) -> Command.Gesture:
	const DISTANCE := 0.5
	const SLOPE := 0.7
	if drag.length() < DISTANCE:
		return Command.Gesture.HIT
	if absf(drag.y) < absf(drag.x) * SLOPE:
		return Command.Gesture.DRIVE
	return Command.Gesture.CLEAR if drag.y > 0.0 else Command.Gesture.DROP


func clear() -> void:
	_buttons.clear()
	_gesture = null
	_feedback = null
	_stroke = Command.Gesture.NONE


func capture(event: InputEvent) -> void:
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action):
			_stroke = Command.Gesture.NONE
			_gesture = null
			_feedback = null
			if action == &"serve" and OS.has_feature("web"):
				var browser := JavaScriptBridge.get_interface("window")
				_gesture = browser.SMASH_HIT
				_feedback = _gesture
				browser.SMASH_HIT = null
				_shown = ""
				_steering = false
			_buttons.capture(action, true)
			return
		if event.is_action_released(action):
			_buttons.capture(action, false)
			return


func take_action() -> StringName:
	var action := _buttons.take_action()
	if _gesture:
		_stroke = swipe(Vector2(_gesture.x, _gesture.depth))
		if _gesture.cancelled:
			_buttons.clear()
			_gesture = null
			_feedback = null
			return &""
		if action == &"release":
			_gesture = null
	return action


## Map the active radius continuously, leaving the outer tenth for sprint.
static func stick_movement(raw: Vector2) -> Vector2:
	const DEAD_ZONE := 0.15
	var radius := raw.length()
	if radius <= DEAD_ZONE:
		return Vector2.ZERO
	if radius >= Feet.SPRINT_START:
		return raw.limit_length()
	var strength := remap(radius, DEAD_ZONE, Feet.SPRINT_START, 0.0, Feet.SPRINT_START)
	return raw.normalized() * strength


## The touch stick, or infinity while no thumb is on it.
static func _stick() -> Vector2:
	if OS.has_feature("web"):
		var stick: JavaScriptObject = JavaScriptBridge.get_interface("window").SMASH_MOVE
		if stick:
			return stick_movement(Vector2(stick.x, stick.y))
	return Vector2.INF


static func with_stick(keyboard: Vector2) -> Vector2:
	var stick := _stick()
	return stick if stick.is_finite() else keyboard


func movement() -> Vector2:
	return with_stick(Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back"))


func aim() -> float:
	var stick := _stick()
	if stick.is_finite():
		return Command.square(stick).x
	return Input.get_axis(&"move_left", &"move_right")


func fine_position() -> bool:
	return Input.is_action_pressed(&"fine_position")


func command() -> Command:
	var action := take_action()
	if action in [&"format", &"restart", &"style", &"level"]:
		action = &""
	var sample := Command.new(movement(), aim(), action, false, fine_position())
	sample.gesture = gesture()
	return sample


## Use speed along the requested direction so a tap or a reversal starts at normal pace.
static func auto_sprint(feet: Feet, move: Vector2) -> bool:
	if move.length() < Feet.SPRINT_START:
		return false
	var speed := Vector2(feet.velocity.x, feet.velocity.z).dot(move.normalized())
	return feet.top_speed > 0 and speed >= feet.run_speed * feet.stats.motion.auto_sprint_threshold
