extends RefCounted

## Bounded view-only history. Recording never holds live game objects.
const Frame := preload("res://src/presentation/match_frame.gd")
const Game := preload("res://src/simulation/match.gd")
const RATE := Game.Config.RATE
const CAPACITY := RATE * 12

var active := false
var slow := false
var frozen := false
var count := 0
var position := 0.0

var _frames: Array[Frame] = []
var _start := 0
var _recording := false
var _idle := Frame.new()


func clear() -> void:
	count = 0
	_start = 0
	active = false
	_recording = false


func capture(game: Game, hint: String, local_seat := -1) -> Frame:
	if not game.waiting and not _recording:
		clear()
		_recording = true
	if not _recording:
		_idle.capture(game, hint, local_seat)
		return _idle
	var previous := _frames[(_start + count - 1) % CAPACITY].strokes if count > 0 else -1
	var index := (_start + count) % CAPACITY
	if index == _frames.size():
		_frames.append(Frame.new())
	if count < CAPACITY:
		count += 1
	else:
		_start = (_start + 1) % CAPACITY
	var frame := _frames[index]
	frame.capture(game, hint, local_seat)
	if frame.live and frame.hitter >= 0:
		frame.impact = (
			frame.strokes != previous
			if previous >= 0
			else frame.hitter_pose().stroke_age <= 1.0 / RATE
		)
	# Include the final resting pose after late floor contacts such as net faults.
	if game.waiting and game.pause <= 0.45 and (not game.landing or game.landing.settled):
		_recording = false
	return frame


func begin() -> bool:
	if count < 2:
		return false
	active = true
	position = 0.0
	slow = false
	frozen = false
	return true


func seek(seconds: float) -> Frame:
	position = clampf(position + seconds * RATE, 0.0, count - 1.0)
	return current()


func current() -> Frame:
	return _frames[(_start + floori(position)) % CAPACITY]


func contact_frame() -> bool:
	return current().impact


func advance(delta: float) -> Frame:
	if not frozen:
		position += delta * RATE * (0.5 if slow else 1.0)
	if position >= count:
		position = count - 1.0
		active = false
	return current()


## Smooth camera motion on either side of contact using the recorded
## trajectory. The same instant always has the same view after a seek.
func focus() -> Vector3:
	var point := Vector3.ZERO
	var weight := 0.0
	for offset in range(-30, 31, 3):
		var index := clampi(floori(position) + offset, 0, count - 1)
		var sample := _frames[(_start + index) % CAPACITY]
		var amount := 33.0 - absf(offset)
		point += sample.display_bird() * amount
		weight += amount
	return point / weight
