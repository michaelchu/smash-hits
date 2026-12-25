extends RefCounted

enum ServeInput { LOCKED, PRESSED, AIMING }
const Config := preload("res://src/simulation/config.gd")
const Command := preload("res://src/simulation/player_command.gd")
const TIME_EPSILON := 0.0000001
var config: Config
var wait_time := 0.0
var serve_remaining := 0.0
var serve_short := false
var serve_hold := 0.0
var serve_flick := false
var serve_aim := 0.0
var serve_depth := 0.0
var serve_input := ServeInput.LOCKED


func _init(settings: Config) -> void:
	config = settings


func reset() -> void:
	wait_time = 0.0
	serve_remaining = 0.0
	serve_short = false
	serve_hold = 0.0
	serve_flick = false
	serve_aim = 0.0
	serve_depth = 0.0
	serve_input = ServeInput.LOCKED


func begin(short: bool, aim: float, flick: bool, manual: bool) -> void:
	serve_input = ServeInput.PRESSED if manual else ServeInput.LOCKED
	serve_short = short
	serve_flick = flick
	serve_aim = aim
	serve_remaining = _serve_duration()


func cpu_ready(dt: float) -> bool:
	wait_time += dt
	return wait_time + TIME_EPSILON >= config.doubles_serve_delay


func sample(button: Command, server: int, dt: float) -> bool:
	if button and button.action in [&"hold", &"release"]:
		_time_serve(button, dt)
		# A quick touch can move the stick on the release sample itself.
		if button.gesture != Command.Gesture.NONE:
			_aim_serve(button, server)
	if button and button.action == &"hold":
		serve_input = ServeInput.AIMING
		serve_remaining = _serve_duration()
		_aim_serve(button, server)
		return true
	serve_input = ServeInput.LOCKED
	return false


func _aim_serve(button: Command, server: int) -> void:
	serve_aim = button.aim
	serve_depth = button.depth_aim(server)


func advance(dt: float) -> bool:
	serve_remaining -= dt
	if serve_remaining > TIME_EPSILON:
		return false
	serve_remaining = 0.0
	serve_input = ServeInput.LOCKED
	return true


func _serve_duration() -> float:
	var times := config.service_windup
	return maxf(Config.INTERVAL, times.y if serve_short else times.x)


func serve_progress() -> float:
	return 1.0 - serve_remaining / _serve_duration() if serve_remaining > 0.0 else 0.0


func _time_serve(button: Command, dt: float) -> void:
	var touch := button.gesture != Command.Gesture.NONE
	if serve_short and not serve_flick and not touch:
		return
	if serve_input == ServeInput.PRESSED:
		serve_hold = _serve_duration() - serve_remaining
	if button.action == &"hold":
		serve_hold = minf(serve_hold + dt, config.high_serve_hold)
	# Swiping down turns any touch serve into a short one, and back again.
	var low := button.gesture == Command.Gesture.DROP
	var flick := not low and serve_hold + TIME_EPSILON < config.high_serve_hold
	if flick != serve_flick or (low or flick) != serve_short:
		serve_short = low or flick
		serve_flick = flick
		serve_remaining = _serve_duration()


func sync_state() -> Array:
	return [
		wait_time,
		serve_remaining,
		serve_aim,
		serve_depth,
		serve_hold,
		serve_flick,
		serve_input,
		serve_short
	]
