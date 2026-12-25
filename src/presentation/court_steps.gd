extends RefCounted

## Movement in the athlete's court frame. Positive Z goes towards the baseline.
## Rotate the skeleton only. The root and shot coordinates stay in court space.
const Pose := preload("res://src/presentation/player_pose.gd")
const Stroke := preload("res://src/presentation/stroke_motion.gd")

var compression := 0.0
var spinning := false
var spin_direction := 0.0
var hips := 0.0
var shoulders := 0.0
var retreat := 0.0
var advance := 0.0
var loading := 0.0
var rear_chase := false
var pivoting := false
var _rear_side := 0.0
var _chase_angle := 0.0


func read(
	pose: Pose,
	speed: Vector3,
	reach: Vector3,
	shuttle: Vector3,
	flight: Vector3,
	hand: float,
	stroke: Stroke,
	dt: float
) -> void:
	var incoming := flight.z > 0.0
	var direction := speed.normalized()
	var depth := smoothstep(0.12, 0.82, absf(direction.z)) * smoothstep(0.12, 2.1, speed.length())
	# Keep the racket foot in front when pushing away from a net shot.
	# On the next incoming lift the same travel becomes a rear-court chase.
	var returning := not incoming and pose.stroke != &"" and not pose.serving
	var back := depth if speed.z > 0 and not returning else 0.0
	var front := depth if speed.z < 0 and not returning else 0.0
	var net := smoothstep(0.0, 0.65, -reach.z)
	var recovery := depth if returning else 0.0
	var blend := 1.0 if dt == 0.0 else 1.0 - exp(-15.0 * dt)
	retreat = lerpf(retreat, back, blend)
	advance = lerpf(advance, maxf(front, net), blend)
	var diagonal := direction.x * hand
	var yaw := (0.89 - diagonal * 0.51) * front - (1.21 - diagonal * 0.58) * back
	# A diagonal chase into the backhand corner opens on the opposite
	# side. Keep the chosen stance while braking under the incoming lift.
	if dt == 0 or not incoming or speed.z < -0.2 or shuttle.y < 1.7:
		_rear_side = 0.0
	if incoming and shuttle.y > 1.7 and (back > 0.0 or _rear_side > 0):
		# Read the crossing line before the bird itself crosses the player's body.
		var lead := clampf(-shuttle.z / flight.z, 0.0, 0.55)
		var across := (shuttle.x + flight.x * lead) * hand
		if back > 0.0 and across < -0.25 and diagonal < 0.15:
			_rear_side = 1.0
		elif _rear_side == 0 or diagonal > 0.25 or across > 0.08:
			_rear_side = -1.0
	rear_chase = (
		_rear_side > 0
		and not is_finite(pose.takeoff_in)
		and pose.jump_progress == 0
		and not pose.serving
		and stroke.overhead == 0
		and pose.stroke_age >= 0.34
	)
	if rear_chase:
		yaw = 1.94
	elif _rear_side < 0:
		yaw = minf(yaw, -0.85)
	yaw += recovery * (0.62 if speed.z > 0 else 0.34)
	yaw = lerpf(yaw, 1.06 - reach.x * hand * 0.7, net)
	var load := maxf(stroke.overhead, 1.0 - smoothstep(0.04, 0.25, pose.takeoff_in))
	var phase := pose.jump_progress
	if stroke.reverse:
		load = 0.0
	elif phase > 0.0:
		var start := Stroke.GAIT.jump_turn.x if stroke.gold_jump else 0.22
		yaw = lerpf(-1.10, 0.63, smoothstep(start, 0.76, phase))
		load = 0.0
	elif (
		pose.stroke in [&"clear", &"smash", &"jump_smash", &"drop", &"slice"]
		and pose.stroke_age < 0.34
	):
		var finish := smoothstep(0.0, 0.13, pose.stroke_age)
		var release := smoothstep(0.17, 0.34, pose.stroke_age)
		yaw = lerpf(lerpf(-0.25, 0.63, finish), yaw, release)
	else:
		yaw = lerpf(yaw, -1.10, load)
	loading = lerpf(loading, load * (1.0 - stroke.backhand), blend)
	var desired := hand * yaw
	# Let a late rear backhand step all the way around the supporting leg.
	if absf(stroke.pivot) > 0.001:
		desired = hand * maxf(hand * desired, hand * stroke.pivot)
	if pose.serving:
		desired = 0.0
	if _jump_turn(pose, shuttle, flight, hand, stroke, dt):
		return
	var rate := 16.0 if rear_chase else 12.0
	hips = desired if dt == 0 else move_toward(hips, desired, rate * dt)
	pivoting = rear_chase and hips * hand < 1.80
	shoulders = hips + hand * (0.18 * advance - 0.21 * retreat)


func _jump_turn(
	pose: Pose, shuttle: Vector3, flight: Vector3, hand: float, stroke: Stroke, dt: float
) -> bool:
	# A rear chase has already turned toward the backhand corner. Commit
	# to that direction before the incoming shuttle changes direction.
	# Keep the full angle until landing so the second half never unwinds.
	var phase := pose.jump_progress
	var was_spinning := spinning and dt > 0.0
	var struck := pose.stroke == &"jump_smash" and pose.stroke_age < Stroke.RELEASE
	spinning = false
	if struck:
		spinning = stroke.reverse
	elif flight.z > 0.0 and (phase > 0.0 or is_finite(pose.takeoff_in)):
		var lead := clampf(-shuttle.z / flight.z, 0.0, 0.35)
		var across := -(shuttle.x + flight.x * lead) * hand
		spinning = across > (0.15 if was_spinning else 0.25)
	if spinning:
		if not was_spinning:
			_chase_angle = maxf(0.0, hips * hand) if dt > 0 and _rear_side > 0 else 0.0
			spin_direction = hand if _chase_angle > 0.0 else -hand
		var progress := minf(phase, 0.5)
		if struck:
			progress = 0.5 + 0.5 * minf(1.0, pose.stroke_age / 0.30)
		elif is_finite(pose.takeoff_in):
			progress = -0.12 * clampf(pose.takeoff_in / 0.20, 0.0, 1.0)
		var fraction := smoothstep(-0.12, 1.0, progress)
		if _chase_angle > 0.0:
			fraction *= fraction
		var desired := spin_direction * lerpf(_chase_angle, TAU, fraction)
		hips = desired if dt == 0 else move_toward(hips, desired, 18.0 * dt)
		shoulders = hips
		if _chase_angle > 0.0:
			shoulders = hand * lerpf(_chase_angle + 0.62, TAU, pow(fraction, 1.25))
		pivoting = false
		return true
	if was_spinning:
		hips = wrapf(hips, -PI, PI)
	return false


# Turn the pelvis into a fast lateral run so the trailing foot passes in
# front in court space while both knees track forward in the hip frame.
func cross_turn(
	speed: Vector3, pose: Pose, gold: bool, previous: float, dt: float, receiving: bool
) -> float:
	if not gold or dt == 0:
		return 0.0
	var goal := 0.0
	if (
		not rear_chase
		and not pose.serving
		and pose.jump_height == 0
		and pose.lunge.is_zero_approx()
		and pose.stroke_age > 0.25
		and not is_finite(pose.takeoff_in)
	):
		var gait := Stroke.GAIT
		var window := gait.receive_cross_speed if receiving else gait.cross_speed
		var effort := smoothstep(window.x, window.y, absf(speed.x))
		var lateral := smoothstep(0.72, 0.96, absf(speed.normalized().x))
		goal = (-signf(speed.x) * gait.cross_rad - hips) * effort * lateral * (1.0 - loading)
	return move_toward(previous, goal, dt * 9.0)


func split_step(pose: Pose, phase: float, run: float, gold: bool) -> float:
	compression = 0.0
	if not gold:
		return sin(phase * PI) * (1.0 - run)
	if pose.jump_height > 0 or pose.serving or pose.recovery > 0:
		return 0.0
	var free := (1.0 - run) * (1.0 - pose.lunge.length())
	var touch := Stroke.GAIT.split_touch
	compression = sin(PI * smoothstep(touch, 1.0, phase)) * free
	return sin(PI * minf(phase / touch, 1.0)) * free
