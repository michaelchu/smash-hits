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
var _target := Vector2.INF
var _shown := ""
var _serving := false


func swipe_depth() -> float:
	return _target.y


func show_charge(amount: float, stroke := "") -> void:
	if _gesture:
		_gesture.power = amount
		if stroke != _shown:
			_shown = stroke
			_gesture.stroke = stroke


## Tell the page when Hit will serve, so its label matches.
func show_service(serving: bool) -> void:
	if serving != _serving and OS.has_feature("web"):
		_serving = serving
		JavaScriptBridge.get_interface("window").SMASH_SERVE = serving


## Read a drag measured in button radii. Sideways aims smoothly. Up or down
## picks a stroke, which takes a deliberate move that is not mostly sideways.
static func swipe(drag: Vector2) -> Vector2:
	const DEAD_ZONE := 0.1
	const STROKE := 0.5
	const SLOPE := 0.5
	var reach := clampf(inverse_lerp(DEAD_ZONE, 1.0, absf(drag.x)), 0.0, 1.0)
	var vertical := absf(drag.y) >= STROKE and absf(drag.y) >= absf(drag.x) * SLOPE
	return Vector2(signf(drag.x) * reach, signf(drag.y) if vertical else 0.0)


func clear() -> void:
	_buttons.clear()
	_gesture = null
	_target = Vector2.INF


func capture(event: InputEvent) -> void:
	for action: StringName in ACTIONS:
		if event.is_action_pressed(action):
			_target = Vector2.INF
			_gesture = null
			if action == &"serve" and OS.has_feature("web"):
				var browser := JavaScriptBridge.get_interface("window")
				_gesture = browser.SMASH_HIT
				browser.SMASH_HIT = null
				_shown = ""
			_buttons.capture(action, true)
			return
		if event.is_action_released(action):
			_buttons.capture(action, false)
			return


func take_action() -> StringName:
	var action := _buttons.take_action()
	if _gesture:
		_target = swipe(Vector2(_gesture.x, _gesture.depth))
		if _gesture.cancelled:
			_buttons.clear()
			_gesture = null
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


static func with_stick(keyboard: Vector2) -> Vector2:
	if OS.has_feature("web"):
		var stick: JavaScriptObject = JavaScriptBridge.get_interface("window").SMASH_MOVE
		if stick:
			return stick_movement(Vector2(stick.x, stick.y))
	return keyboard


func movement() -> Vector2:
	return with_stick(Input.get_vector(&"move_left", &"move_right", &"move_forward", &"move_back"))


func aim() -> float:
	if _target.is_finite():
		return _target.x
	return Input.get_axis(&"move_left", &"move_right")


func fine_position() -> bool:
	return Input.is_action_pressed(&"fine_position")


func command() -> Command:
	var action := take_action()
	if action in [&"format", &"restart", &"style", &"level"]:
		action = &""
	var sample := Command.new(movement(), aim(), action, false, fine_position())
	sample.swipe_depth = swipe_depth()
	return sample


## Use speed along the requested direction so a tap or a reversal starts at normal pace.
static func auto_sprint(feet: Feet, move: Vector2) -> bool:
	if move.length() < Feet.SPRINT_START:
		return false
	var speed := Vector2(feet.velocity.x, feet.velocity.z).dot(move.normalized())
	return feet.top_speed > 0 and speed >= feet.run_speed * feet.stats.motion.auto_sprint_threshold
