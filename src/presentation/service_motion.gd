extends RefCounted
## Player-local service keys. Contact uses the real launch point in both strokes.
const Pose := preload("res://src/presentation/player_pose.gd")
const Kit := preload("res://src/presentation/athlete_kit.gd")

var weight := 0.0
var high := 0.0
var turn := 0.0
var pelvis := 0.0
var shift := Vector3.ZERO
var step := 0.0
var free := Vector3.ZERO
var grip := Vector3.ZERO
var rod := Vector3.UP
var thumb := 0.0


func read(pose: Pose, hand: float, shuttle: Vector3, strike: Vector3) -> void:
	weight = 0.0
	if not pose.serving and (pose.stroke != &"serve" or pose.stroke_age >= 0.4):
		return
	var age := 0.0 if pose.serving else pose.stroke_age
	var t := pose.preparation if pose.serving else 1.0
	var point := shuttle if pose.serving else strike
	weight = 1.0 - smoothstep(0.16, 0.4, age)
	high = 0.0 if pose.short_serve else smoothstep(0.0, 0.44, t)
	thumb = 1.0 - high
	step = sin(PI * high)
	var swing := smoothstep(0.62, 1.0, t)
	var finish := smoothstep(0.0, 0.17, age)
	var transfer := 0.72 * swing + 0.28 * finish
	pelvis = hand * lerpf(0.18, -0.89 + 0.48 * transfer, high)
	turn = hand * lerpf(0.12, -1.12 + 0.79 * swing + 0.82 * finish, high)
	shift = Vector3(hand * high * (0.05 - 0.10 * transfer), 0.86, high * (0.065 - 0.14 * transfer))

	# The short serve starts with the strings behind the cork, then pushes through.
	var push := smoothstep(0.52, 1.0, t)
	var draw := 0.08 + 0.11 * smoothstep(0.0, 0.52, t)
	rod = Vector3(-hand * 0.9, -0.42 + 0.44 * finish, -0.06 - 0.28 * finish).normalized()
	grip = (
		point
		+ Vector3(0, 0.08 * finish, draw * (1.0 - push) - 0.21 * finish)
		- rod * Kit.GRIP_TO_CENTRE
	)
	free = point + Vector3(-hand * 0.03, 0.13, -0.07)
	free += Vector3(-hand * 0.28, 0.10, 0.18) * smoothstep(0.80, 1.0, t)
	if high > 0:
		_forehand(hand, point, t, swing, finish, age)


func _forehand(
	hand: float, point: Vector3, t: float, swing: float, finish: float, age: float
) -> void:
	var drop := smoothstep(0.4, 0.76, t)
	var lift := smoothstep(0.77, 1.0, t)
	var shaft := Vector3(hand * 0.42, 0.60, 0.68).normalized()
	shaft = shaft.slerp(Vector3(hand * 0.35, -0.93, 0.14).normalized(), drop)
	shaft = shaft.slerp(Vector3(hand * 0.46, -0.38, -0.80).normalized(), lift)
	shaft = shaft.slerp(Vector3(-hand * 0.52, 0.78, -0.34).normalized(), finish)
	var wrist := Vector3(hand * 0.55, 1.32 - 0.23 * drop, 0.54)
	var contact := point - Vector3(hand * 0.46, -0.38, -0.80).normalized() * Kit.GRIP_TO_CENTRE
	wrist = wrist.lerp(contact, swing).lerp(Vector3(hand * 0.03, 1.65, -0.49), finish)
	# Clear the near hip on the way out of the compact backhand hold.
	var outside := Vector3(hand * 0.85, -0.42, -0.31).normalized()
	rod = rod.slerp(outside, smoothstep(0.0, 0.5, high)).slerp(shaft, smoothstep(0.5, 1.0, high))
	grip = grip.lerp(wrist, high)
	grip.x += hand * 0.13 * step
	grip.z -= 0.12 * step
	# Release the feathers before the falling cork meets the upward swing.
	var hold := point + Vector3(-hand * 0.06, 0.13, 0.0)
	var away := Vector3(-hand * 0.42, 1.14, -0.25)
	free = free.lerp(hold.lerp(away, smoothstep(0.45, 0.96, t)), high)
	free.z += 0.17 * smoothstep(0.0, 0.18, age)
