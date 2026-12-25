extends RefCounted
## All vectors here are in the player's local court, facing -Z.
enum Grip { FOREHAND, THUMB, BEVEL, PANHANDLE }
const Pose := preload("res://src/presentation/player_pose.gd")

const BACKHAND := preload("res://data/backhand.tres")
const OVERHEAD := preload("res://data/overhead.tres")
const GAIT := preload("res://data/gait.tres")
const FINISH := 0.175
const RELEASE := 0.37

var forehand_jump := false
var backhand_finish := false
var grounded_forehand := false
var reverse := false
var grip := Grip.FOREHAND
var backhand := 0.0
var rear := 0.0
var pivot := 0.0
var roll := 0.0
var thumb := 0.0
var twist := 0.0
var winding := 0.0
var overhead := 0.0
var step_lift := 0.0
var _last_twist := 0.0
var _returning := false
var _face := Vector3.BACK


static func drive_height(height: float) -> float:
	var band := BACKHAND.block_height_m
	return smoothstep(band.x, band.y, height)


static func stroke_weight(pose: Pose, strike: Vector3, hand: float) -> float:
	if pose.stroke == &"":
		return 0.0
	# A backhand still needs the torso pivot through the wrist finish.
	if pose.stroke == &"kill" and -strike.x * hand <= 0.25:
		return 1.0 - smoothstep(0.10, 0.24, pose.stroke_age)
	var hold := FINISH if pose.stroke != &"serve" and -strike.x * hand > 0.25 else 0.14
	return 1.0 - smoothstep(hold, RELEASE, pose.stroke_age)


func read(
	pose: Pose, point: Vector3, flight: Vector3, hand: float, weight: float, dt: float
) -> void:
	var incoming := flight.z > 0 and weight == 0
	var target := point
	var intent := weight
	var prep := 0.0
	var forearm_prep := 0.0
	if incoming:
		# Start the pivot before the shuttle reaches the racket. Estimate
		# the final approach only, never wind up for the whole flight.
		var high := maxf(0, point.y - 2.65 - pose.jump_height)
		var lead := clampf(high / maxf(1, -flight.y), 0, 0.26)
		target += flight.slide(Vector3.UP) * lead
		var distance := target.slide(Vector3.UP).length()
		var speed := maxf(flight.length(), 1.0)
		intent = (1.0 - smoothstep(1.35, 2.65, distance)) * (1.0 - smoothstep(0.6, 2.15, high))
		# Extend by the edge of reach. Forearm rotation can stay loaded
		# longer without pulling the strings back toward the shoulder.
		prep = intent * smoothstep(0.0, 0.12, maxf(lead, (distance - 1.35) / speed))
		forearm_prep = intent * smoothstep(0.0, 0.12, maxf(lead, (distance - 0.75) / speed))
	if pose.serving or pose.stroke == &"serve" and not incoming:
		intent = 0.0
	var across := -target.x * hand
	var high_contact := target.y - pose.jump_height > 1.73
	var behind := high_contact and target.z > -0.2
	var jump := (
		pose.jump_height > 0
		or is_finite(pose.takeoff_in)
		or (weight > 0 and pose.stroke == &"jump_smash")
	)
	grip = Grip.FOREHAND
	if across > 0.25 and intent > 0.0:
		grip = Grip.BEVEL if behind or (high_contact and jump) else Grip.THUMB
	elif (
		target.z < -0.55
		and high_contact
		and intent > 0
		and not jump
		and (pose.stroke == &"kill" or (incoming and target.y < 2.05))
	):
		grip = Grip.PANHANDLE
	reverse = grip in [Grip.BEVEL, Grip.THUMB]
	var rear_goal := intent if grip == Grip.BEVEL and behind else 0.0
	var blend := 1.0 if dt == 0 else 1.0 - exp(-24.0 * dt)
	backhand = lerpf(backhand, intent if reverse else 0.0, blend)
	rear = lerpf(rear, rear_goal, blend)
	winding = prep
	var rotate := 0.0
	var extend := 0.0
	match grip:
		Grip.THUMB:
			rotate = 1.88
			extend = 1.0
		Grip.BEVEL:
			rotate = 1.20
			extend = 0.62
		Grip.PANHANDLE:
			rotate = -0.74
	# Grounded overhead forehands also show a side-on preparation.
	overhead = prep if high_contact and grip == Grip.FOREHAND and not jump else 0.0
	var impact := weight > 0.0 and pose.stroke_age <= dt
	var grip_blend := 1.0 if dt == 0 else 1.0 - exp(-40.0 * dt)
	roll = lerpf(roll, rotate * intent, grip_blend)
	thumb = lerpf(thumb, extend * intent, grip_blend)
	# The racket foot steps round the non-racket foot in the rear court.
	# In front, keep the chest much more square for a short defensive swing.
	var step := 0.42 + 0.65 * smoothstep(0.5, 1.0, across)
	var angle := 2.32 if grip == Grip.BEVEL else step
	var desired := hand * angle * intent if reverse else 0.0
	var previous := pivot
	pivot = desired if dt == 0 else move_toward(pivot, desired, dt * 13.0)
	var turning := absf(pivot - previous) / dt if dt > 0 else 0.0
	var lifting := smoothstep(1.0, 9.0, turning) * smoothstep(0.0, 0.6, absf(pivot))
	step_lift = 0.0 if impact else lerpf(step_lift, lifting, blend)
	# Pronation for forehands, supination for backhands. Both pass
	# through a square string bed at contact, then turn in opposite directions.
	var strength := 1.0 if high_contact or (weight > 0 and pose.stroke == &"lift") else 0.54
	if weight > 0 and point.y < 1.05 and pose.stroke in [&"net", &"block"]:
		strength = 0.46
	elif (
		weight > 0 and pose.stroke in [&"drop", &"fast_drop", &"net", &"block", &"slice", &"serve"]
	):
		strength *= 0.35
	# Keep preparation independent of the eventual shot choice.
	var high_forehand := high_contact and grip == Grip.FOREHAND and not jump
	grounded_forehand = high_forehand and weight > 0 and OVERHEAD.finish_m.has(pose.stroke)
	forehand_jump = pose.jump_progress > 0 and not reverse
	backhand_finish = reverse and weight > 0 and BACKHAND.finish_offset_m.has(pose.stroke)
	pose.grip_pressure = -1.0
	var turn_time := 0.065 if pose.stroke == &"kill" else 0.105
	if backhand_finish:
		strength = BACKHAND.rotation_rad[pose.stroke]
		turn_time = BACKHAND.turn_duration_s[pose.stroke]
		var release := smoothstep(0.0, GAIT.grip_release_s, pose.stroke_age)
		pose.grip_pressure = BACKHAND.grip_pressure[pose.stroke] * (1.0 - release)
	elif grounded_forehand:
		strength = OVERHEAD.rotation_rad[pose.stroke]
		var release := smoothstep(0.0, GAIT.grip_release_s, pose.stroke_age)
		pose.grip_pressure = OVERHEAD.grip_pressure[pose.stroke] * (1.0 - release)
	elif reverse and incoming and not jump:
		pose.grip_pressure = OVERHEAD.ready_pressure * intent * (1.0 - forearm_prep)
	elif high_forehand and incoming and flight.y < 0:
		var window := OVERHEAD.close_window_m
		pose.grip_pressure = (
			OVERHEAD.ready_pressure * intent * (1.0 - smoothstep(window.x, window.y, point.y))
		)
	if impact or dt == 0:
		_face = -flight.normalized() if flight.z < 0 else Vector3.BACK
	var finish := smoothstep(0.0, turn_time, pose.stroke_age) * weight
	_returning = weight > 0 and pose.stroke != &"serve"
	_last_twist = twist
	twist = hand * (1.0 if reverse else -1.0) * strength * (finish - forearm_prep)

	if weight > 0.0 and pose.stroke == &"serve":
		# The high serve is forehand. Keep short and flick preparation identical.
		var service := GAIT.service_roll_rad
		var thumb_turn := service.z if pose.flick_serve else service.y
		twist = hand * (thumb_turn if pose.short_serve else -service.x) * finish
	elif weight > 0.0 and pose.stroke == &"net":
		twist = hand * (1.0 if reverse else -1.0) * GAIT.touch_roll_rad * finish
	if grounded_forehand and pose.stroke == &"slice":
		# Brush across the cork with a turned face while keeping the string centre fixed.
		twist += hand * OVERHEAD.slice_angle_rad * weight


## Keep defensive touches compact and let overhead attacks swing through.
static func arc_depth(stroke: StringName) -> float:
	match stroke:
		&"net", &"block":
			return 0.06
		&"drop", &"fast_drop", &"slice":
			return 0.15
		&"kill":
			return 0.08
		&"drive", &"half_smash":
			return 0.22
	return 0.35


func racket_basis(
	rod: Vector3, old: Basis, weight: float, dt: float, impact: bool, ready_side: float
) -> Basis:
	# Local Y follows the handle. Local Z is perpendicular to the strings.
	var rest := Vector3.BACK.rotated(Vector3.UP, ready_side * PI / 2.0)
	var face := rest.lerp(_face, weight).slide(rod)
	if face.length_squared() < 0.001:
		face = old.z.slide(rod)
	if face.length_squared() < 0.001:
		face = Vector3.RIGHT.slide(rod)
	face = face.normalized().rotated(rod, twist)
	if not impact and dt > 0.0:
		var previous := Quaternion(old.y, rod) * old.z
		# Carry the contact face along the moving shaft through the finish.
		var angle := previous.signed_angle_to(face, rod)
		if _returning:
			angle = lerp_angle(angle, twist - _last_twist, weight)
			angle = wrapf(angle, -PI, PI)
		face = previous.rotated(rod, clampf(angle, -26.0 * dt, 26.0 * dt))
	return Basis(rod.cross(face), rod, face)


# On a bent wrist the shaft can be nearly perpendicular to the forearm.
# Keep the swing toward the target but replace its axial roll with the stroke's.
func finish_roll(old: Basis, goal: Basis, axis: Vector3, age: float) -> Basis:
	var q := (goal * old.inverse()).get_rotation_quaternion()
	if q.w < 0:
		q = -q
	var roll := 2.0 * atan2(Vector3(q.x, q.y, q.z).dot(axis), q.w)
	var correction := (twist - _last_twist - roll) * (1.0 - smoothstep(0.105, FINISH, age))
	return Basis(axis, correction)
