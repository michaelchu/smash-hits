extends RefCounted

## Movement in the athlete's court frame. Positive Z goes towards the baseline.
## Rotate the skeleton only. The root and shot coordinates stay in court space.
const Pose := preload("res://src/presentation/player_pose.gd")
const Stroke := preload("res://src/presentation/stroke_motion.gd")

var hips := 0.0
var shoulders := 0.0
var retreat := 0.0
var advance := 0.0
var loading := 0.0
var rear_chase := false
var pivoting := false
var _rear_side := 0.0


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
	if phase > 0.0:
		yaw = lerpf(-1.10, 0.63, smoothstep(0.22, 0.76, phase))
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
	var rate := 16.0 if rear_chase else 12.0
	hips = desired if dt == 0 else move_toward(hips, desired, rate * dt)
	pivoting = rear_chase and hips * hand < 1.80
	shoulders = hips + hand * (0.18 * advance - 0.21 * retreat)
