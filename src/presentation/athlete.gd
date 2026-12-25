extends Node3D
## Local court frame. Both players look along -Z with the root on the floor.
## The visual skeleton consumes world-space snapshots and never changes the simulation.

const GAIT := preload("res://data/gait.tres")
const Shuttle := preload("res://src/presentation/shuttle.gd")
const CourtSteps := preload("res://src/presentation/court_steps.gd")
const StrokeMotion := preload("res://src/presentation/stroke_motion.gd")
const Pose := preload("res://src/presentation/player_pose.gd")
const Kit := preload("res://src/presentation/athlete_kit.gd")
const Art := preload("res://src/presentation/primitives.gd")
const ARM := 0.32
const FOREARM := 0.30
const LEG := 0.45
const ANKLE := 0.092
const RUN_SPEED := 5.6

var kit: Kit
var _service := preload("res://src/presentation/service_motion.gd").new()
var _steps := CourtSteps.new()
var _stroke := StrokeMotion.new()
var _shuffle := 0.0
var _leading := 0.0
var _hand := 1.0
var _idle := Pose.new()
var _time := 0.0
var _cycle := 0.0
var _cross_turn := 0.0
var _split := 1.0
var _receiving := false
var _lunge_grip := false
var _contact_elbow := Vector3.ZERO
var _contact_hand := Vector3.ZERO
var _contact_face := Basis.IDENTITY
var _lunge_lane := 1.0
var _planted_lunge := -1
var _step_locked: Array[bool] = [false, false]
var _gold_overhead := false
var _compact_backhand := 0.0
var _strike := Vector3.ZERO
var _last_age := INF
var _started := false
var _delta := 0.0
var _lift := 0.0
var _load := 0.0
var _wind := 0.0
var _drive := 0.0
var _air := 0.0
var _scissor := 0.0
var _dive := 0.0
var _landing := 0.0


func _init(colour: Color = Art.MINT, far_side := false, partner: bool = false) -> void:
	kit = Kit.new(self, colour, partner)
	if far_side:
		rotation.y = PI
	_hand = -1.0 if colour == Art.GOLD else 1.0


func equip(id: int, preview := -1, classic_model := -1) -> void:
	kit.equip(id, preview, classic_model)
	_hand = 1.0 if kit._off_hand == 0 else -1.0


func sync(anchor: Vector3, bird: Vector3, flight: Vector3, delta: float, pose: Pose = null) -> void:
	if pose == null:
		pose = _idle
	equip(pose.profile_id | pose.hand_flags, -1, pose.classic_model)
	var court := basis.inverse()
	var travel := court * (anchor - position)
	var reset := not _started or travel.length() > 0.5 or delta == 0.0
	position = anchor
	_delta = 0.0 if reset else delta
	var shuttle := court * (bird - anchor)
	var speed := court * pose.velocity
	_dive = pose.dive
	var reach := court * pose.lunge
	var incoming := (court * flight).z > 0.0
	if reset or reach.is_zero_approx() or pose.dive > 0.0:
		_planted_lunge = -1
	if reset:
		_lunge_grip = false
		_cycle = 0.0
		_split = 1.0
	elif incoming and not _receiving:
		_split = 0.0
	_receiving = incoming
	_started = true
	_time += delta
	_split = minf(_split + delta / 0.23, 1.0)
	if pose.stroke_age < _last_age or reset:
		_strike = court * (Shuttle.visible_cork(pose.contact) - anchor)

	var run := minf(1.0, speed.length() / RUN_SPEED)
	var weight := StrokeMotion.stroke_weight(pose, _strike, _hand)
	_stroke.read(
		pose,
		shuttle if weight <= 0 else _strike,
		court * flight,
		_hand,
		weight,
		_delta,
		kit.uses_gold_mesh()
	)
	_steps.read(pose, speed, reach, shuttle, court * flight, _hand, _stroke, _delta)
	_service.read(pose, _hand, shuttle, _strike)
	kit.hips.basis = Basis(Vector3.UP, lerpf(_steps.hips, _service.pelvis, _service.weight))
	_cross_turn = _steps.cross_turn(
		speed, pose, kit.uses_gold_mesh(), _cross_turn, _delta, incoming
	)
	kit.hips.basis = kit.hips.basis.rotated(Vector3.UP, _cross_turn)
	var stride := kit.hips.basis.inverse() * speed
	# A lateral change of direction begins with the new leading shoe.
	_shuffle = (
		smoothstep(0.34, 0.78, absf(stride.normalized().x)) * smoothstep(0.1, 1.0, speed.length())
	)
	if _steps.rear_chase:
		_shuffle = smoothstep(0.1, 1.0, speed.length())
	var lead := signf(stride.x) if _shuffle > 0.5 else 0.0
	if absf(speed.z) > absf(speed.x) and run > 0.05:
		lead = _hand if speed.z * _steps.hips * _hand <= 0 else -_hand
	if _steps.pivoting:
		lead = 0.0
	if _steps.pivoting or (lead != 0.0 and (lead != _leading or reset)):
		_cycle = 0.0
		_step_locked.fill(false)
	_leading = lead
	# One cycle covers a lead step and a gather. Braking slows the feet too.
	var distance := 2.0 * GAIT.step_m
	if kit.uses_gold_mesh():
		distance *= lerpf(1.0, GAIT.gather_ratio, _shuffle)
	if not _steps.pivoting and run > 0.02 and not reset:
		_cycle = fposmod(_cycle + travel.length() / distance, 1.0)
	var split := _steps.split_step(pose, _split, run, kit.uses_gold_mesh())
	_jump_motion(pose)
	if _stroke.gold_jump and incoming and flight.y < 0 and not _steps.spinning:
		# A late takeoff may put the cork in reach before the usual release.
		# Only shorten the arm hold when the incoming flight requires it.
		var remaining := (shuttle.y - pose.jump_height - GAIT.jump_reach_m) / -flight.y
		_wind = minf(_wind, smoothstep(0.0, GAIT.jump_swing_s, remaining))
		pose.grip_pressure = 1.0 - _wind
	var up := pose.jump_height + 0.047 * split
	var swing := (
		0.0
		if pose.stroke_age <= _delta
		else smoothstep(0.008, StrokeMotion.FINISH, pose.stroke_age)
	)
	# Carry speed through contact, then brake toward the end of the arc.
	if (
		kit.uses_gold_mesh()
		and _delta < StrokeMotion.FINISH
		and pose.stroke_age > _delta
		and (
			_stroke.grounded_forehand
			or (
				pose.stroke
				in [
					&"smash", &"jump_smash", &"clear", &"lift", &"drop", &"fast_drop", &"half_smash"
				]
			)
		)
		and (not _stroke.reverse or pose.stroke == &"lift")
	):
		var phase := clampf((pose.stroke_age - _delta) / (StrokeMotion.FINISH - _delta), 0.0, 1.0)
		swing = phase * (2.0 - phase)
	var approach := 0.0
	if incoming:
		approach = 1.0 - smoothstep(1.40, 2.65, Vector2(shuttle.x, shuttle.z).length())
		approach *= 1.0 - smoothstep(2.85, 3.8, shuttle.y - pose.jump_height)
	var target := shuttle if approach > weight else _strike
	_wind = maxf(_wind * (1.0 - _stroke.backhand), _stroke.overhead * 0.78)
	if _steps.spinning:
		_wind = 0.0
	# The incoming shuttle determines preparation before the shot is chosen.
	_gold_overhead = _stroke.gold_jump or (kit.uses_gold_mesh() and _stroke.overhead > 0.0)
	if _gold_overhead and incoming and not _steps.spinning:
		if not _stroke.gold_jump:
			_wind = smoothstep(0.0, GAIT.standing_load, _stroke.overhead)
		_stroke.twist = -_hand * GAIT.handshake_rad * _wind
	var previous_chest := kit.torso.transform
	_compact_backhand = 0.0
	if kit.uses_gold_mesh() and _stroke.grip == StrokeMotion.Grip.THUMB:
		if weight > 0.0 and pose.stroke in [&"drive", &"block"]:
			_compact_backhand = weight
		elif approach > 0.0 and weight == 0.0:
			# Recognise a fast descending drive or smash before the return is
			# selected. Keep the outside elbow as it falls below drive height.
			var speeds := StrokeMotion.BACKHAND.block_speed_mps
			var fast := smoothstep(speeds.x, speeds.y, flight.length())
			_compact_backhand = (
				approach
				* maxf(fast, StrokeMotion.drive_height(shuttle.y))
				* (1.0 - smoothstep(1.65, 1.9, shuttle.y))
			)
			# Prepare at playing depth instead of chasing the incoming bird
			# out to full extension and folding the arm back before impact.
			var depth := StrokeMotion.BACKHAND.drive_depth_m
			target.z = lerpf(target.z, maxf(target.z, -depth), _compact_backhand)
	_torso(pose, speed, target, up, maxf(approach, weight), weight * swing)
	_head(shuttle)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		_leg(i, side, travel, speed, distance, reach, up)
		_arm(
			i,
			side,
			pose,
			target if approach > weight else shuttle,
			run,
			weight,
			swing,
			approach,
			previous_chest
		)
	_last_age = pose.stroke_age
	kit.apply(FOREARM, pose)


# Use the real arc for takeoff and leg exchange. The upper body follows
# the actual hit so a late smash still finishes across the body.
func _jump_motion(pose: Pose) -> void:
	var phase := pose.jump_progress
	var hit := (
		pose.stroke == &"jump_smash" and pose.stroke_age < 0.6 and not is_finite(pose.takeoff_in)
	)
	var coiling := 1.0 - smoothstep(0.05, 0.24, pose.takeoff_in)
	_load = coiling * smoothstep(0.0, 0.065, pose.takeoff_in)
	_air = smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.76, 1.0, phase))
	_scissor = smoothstep(0.43, 0.82, phase)
	_wind = coiling
	if phase > 0.0:
		_wind = 1.0 - smoothstep(0.23, 0.48, phase)
		if _stroke.gold_jump and not _steps.spinning:
			_scissor = smoothstep(GAIT.jump_turn.x, 0.82, phase)
			_wind = 1.0 - smoothstep(GAIT.jump_release.x, GAIT.jump_release.y, phase)
	_drive = 0.0
	_landing = 0.0
	if hit:
		_wind = 0.0
		_drive = (
			smoothstep(0.0, 0.15, pose.stroke_age) * (1.0 - smoothstep(0.20, 0.44, pose.stroke_age))
		)
		if phase > 0.0:
			_landing = smoothstep(0.82, 1.0, phase)
		else:
			_landing = (
				smoothstep(0.0, 0.85, pose.recovery) * (1.0 - smoothstep(0.4, 0.6, pose.stroke_age))
			)


func _torso(
	pose: Pose, speed: Vector3, target: Vector3, up: float, intent: float, follow: float
) -> void:
	var reach := basis.inverse() * pose.lunge
	var run := minf(1.0, speed.length() / RUN_SPEED)
	var direction := target.slide(Vector3.UP).limit_length()
	var high := smoothstep(1.65, 2.45, target.y - pose.jump_height) * intent
	# Load the lead leg on an incoming low ball before the contact frame.
	var low := 1.0 - smoothstep(1.05, 1.75, target.y)
	var wide := smoothstep(0.72, 1.3, target.slide(Vector3.UP).length())
	if low * wide * intent > reach.length():
		reach = direction.normalized() * low * wide * intent
	var shift := direction * intent * (1.0 - follow)
	var hips := reach * 0.071 + speed * 0.006 + shift * 0.08
	hips.y = 0.91 + up + high * 0.048 + sin(_time * 4.0) * 0.006 * (1.0 - high)
	hips.y -= GAIT.compression_m * _steps.compression
	hips.y -= pose.recovery * 0.04 + reach.length() * 0.14
	var bob := lerpf(
		0.036 + 0.031 * sin(2 * TAU * _cycle),
		0.095 + GAIT.compression_m * sin(2 * TAU * _cycle),
		_shuffle
	)
	hips.y -= bob * run
	# Load the support leg just after touchdown, then push across to the other side.
	var transfer := -_leading * cos(TAU * (_cycle - 0.08)) * run * _shuffle
	hips += kit.hips.basis.x * GAIT.transfer_m * transfer * (1.0 - _air)
	# Rise before the high contact so the shoulder can reach full extension.
	var extension := smoothstep(0.34, 0.94, high) * (1.0 - _wind)
	hips.y -= 0.053 * _steps.loading * (1.0 - _air) * (1.0 - extension)
	hips.y += 0.038 * extension * smoothstep(2.43, 2.63, target.y - up)
	hips.z += 0.066 * _steps.loading * (1.0 - _air) * (1.0 - extension)
	var lean := speed * 0.02 + reach * 0.28 + shift * 0.35
	lean.z -= 0.16 * (1.0 - high) + follow * 0.13
	var turn := run * sin(TAU * _cycle) * 0.16 - speed.x * 0.054
	# Keep the racket in front on a shuffle. Rear backhands pivot the
	# pelvis before the shoulders unwind; drives use a compact turn.
	turn *= 1.0 - 0.8 * _shuffle
	turn += _steps.shoulders
	var coil := clampf(-direction.z * 1.3, -1.44, 1.44)
	var forward_turn := _steps.advance * (1.0 - high)
	turn = lerpf(turn, coil * _hand, intent * (1.0 - 0.63 * forward_turn))
	turn = lerpf(turn, _hand * 0.77, follow)
	if _steps.rear_chase:
		turn = _hand * clampf(_steps.hips * _hand + 0.62, 0.0, 2.56)
	var rear_turn := lerpf(1.32, 2.72, _stroke.rear)
	# Release the backhand directly into footwork after the arm finishes.
	if _stroke.reverse and pose.stroke_age < StrokeMotion.RELEASE:
		turn = _steps.shoulders
	if _steps.rear_chase:
		rear_turn = maxf(rear_turn, turn * _hand)
	# Keep the compact turn through the last frames of recovery, while
	# the backhand blend is still decaying after the racket releases.
	if kit.uses_gold_mesh() and pose.stroke in [&"drive", &"block"] and not _receiving:
		rear_turn = StrokeMotion.BACKHAND.drive_turn_rad
	else:
		rear_turn = lerpf(rear_turn, StrokeMotion.BACKHAND.drive_turn_rad, _compact_backhand)
	turn = lerpf(turn, _hand * rear_turn, _stroke.backhand)
	lean.z *= 1.0 - 0.68 * _compact_backhand
	lean.x -= _hand * 0.12 * _stroke.rear
	hips.x -= _hand * 0.064 * _stroke.backhand

	# Sink into the legs, show the chest sideways, then fold over the shot.
	hips.y -= 0.145 * _load + 0.105 * _landing
	hips.z += 0.055 * _load - 0.085 * _drive
	lean.z += 0.45 * _wind - 0.58 * _load - 0.43 * _drive - 0.19 * _landing
	lean.x += _hand * (0.14 * _wind - 0.17 * _drive - 0.22 * _air * (1.0 - _wind))
	# Hold the loaded chest and pelvis together until the top of the jump.
	var coil_weight := _wind
	if _stroke.gold_jump and not _steps.spinning:
		coil_weight = 1.0 - smoothstep(GAIT.jump_turn.x, GAIT.jump_turn.y, pose.jump_progress)
	turn = lerpf(turn, -_hand * 1.0, coil_weight)
	turn = lerpf(turn, _hand * 1.05, _drive * (1.0 - _stroke.backhand))
	if _steps.spinning:
		turn = _steps.shoulders
	if _service.weight > 0:
		turn = lerpf(turn, _service.turn, _service.weight)
		hips = hips.lerp(_service.shift, _service.weight)
		lean = lean.lerp(Vector3(0, 0, -0.10), _service.weight)
		intent *= 1.0 - _service.weight
	# Leave space below the racket shoulder for the outside elbow.
	if (
		kit.uses_gold_mesh()
		and target.x * _hand > 0
		and _dive == 0.0
		and (pose.lunging or _lunge_grip)
	):
		var space := smoothstep(0.0, 0.65, pose.lunge.length())
		lean *= 1.0 - space * GAIT.forehand_lean_reduction
	var body := Basis(Vector3.FORWARD, lean.x) * Basis(Vector3.RIGHT, lean.z)
	body *= Basis(Vector3.UP, turn)
	# Pivot the leading shoulder towards the contact only as far as needed to
	# keep a fixed-length arm and racket within reach.
	var origin := Vector3(_hand * 0.226, 0.474, 0)
	var shoulder := body * origin
	var goal := target - hips
	var span := ARM + FOREARM + Kit.GRIP_TO_CENTRE - 0.004
	if intent > 0.0 and shoulder.distance_to(goal) > span:
		var projection := shoulder.length_squared() + goal.length_squared() - span * span
		projection /= 2.0 * shoulder.length() * goal.length()
		var angle := shoulder.angle_to(goal) - acos(clampf(projection, -1.0, 1.0))
		var axis := shoulder.cross(goal).normalized()
		if not axis.is_zero_approx():
			body = Basis(axis, minf(0.61, angle) * intent * (1.0 - follow)) * body
	# A deep knee bend and the reach correction can pull the chest back
	# against the chase. Preserve the heading while retaining both tilts.
	if _steps.spinning and _steps.spin_direction == _hand:
		body = Basis(Vector3.UP, turn - atan2(body.z.x, body.z.z)) * body
	if pose.dive > 0:
		var facing := Basis.looking_at(reach.normalized(), Vector3.UP)
		body = body.slerp(facing * Basis(Vector3.RIGHT, -1.42), pose.dive)
		hips = hips.lerp(Vector3.UP * 0.19, pose.dive)
	if _delta > 0.0:
		var blend := 1.0 - exp(-30.0 * _delta)
		body = kit.torso.basis.slerp(body, blend)
		var previous := kit.torso.position + Vector3.UP * (up - _lift)
		hips = previous.lerp(hips, blend)
	# Smoothing can leave the shoulder behind at full extension. Transfer
	# the last few centimetres of weight before solving the legs and arms.
	var extension_weight := intent * (1.0 - follow) * (1.0 - _wind)
	if extension_weight > 0.0:
		var offset := target - hips - body * origin
		var missing := offset - offset.limit_length(span)
		var correction := missing.limit_length(0.11) * extension_weight
		correction.y = minf(correction.y, maxf(0.0, up + ANKLE + 2.0 * LEG - 0.004 - hips.y))
		hips += correction
	_lift = up
	kit.torso.transform = Transform3D(body, hips)


func _head(shuttle: Vector3) -> void:
	var neck := kit.torso.transform * Vector3(0, 0.615, -0.007)
	var aim := shuttle - neck
	var yaw := clampf(atan2(-aim.x, maxf(1.2, -aim.z)), -0.8, 0.8)
	if _stroke.rear > 0.1:
		yaw = atan2(-aim.x, -aim.z)
	var chest := atan2(kit.torso.basis.z.x, kit.torso.basis.z.z)
	if _steps.spinning:
		var lead := _steps.spin_direction * minf(0.55, absf(angle_difference(chest, 0.0)))
		if _steps.spin_direction == _hand:
			var spot := smoothstep(2.6, 4.2, absf(_steps.hips))
			lead = lerpf(-_hand * 1.27, lead, spot)
		yaw = chest + lead
	yaw = chest + clampf(angle_difference(chest, yaw), -1.27, 1.27)
	var tilt := clampf(atan2(aim.y, maxf(1.0, aim.length())), -0.46, 0.47)
	var facing := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
	if _delta > 0.0:
		facing = kit.head.basis.slerp(facing, 1.0 - exp(-14.0 * _delta))
	kit.head.transform = Transform3D(facing, neck)


func _leg(
	i: int, side: float, travel: Vector3, speed: Vector3, distance: float, reach: Vector3, up: float
) -> void:
	var pelvis := kit.hips.basis
	var hip := kit.torso.position + pelvis * Vector3(side * 0.109, 0, 0)
	var run := minf(speed.length() / RUN_SPEED, 1.0)
	var leading := side == _leading
	var shift := (0.5 if leading else 0.0) if _leading != 0 else i * 0.5
	var phase := fposmod(_cycle + shift, 1.0)
	# A wide, quick chassé for lateral travel keeps the ankles on their own sides.
	var lateral := absf(speed.dot(pelvis.x))
	var width := 0.249 - run * 0.078 + minf(lateral / 4.0, 1.0) * 0.154
	width += GAIT.split_width_m * _steps.compression
	var lateral_limit := (
		2.0 * (width - 0.127) / maxf(distance * absf(speed.normalized().dot(pelvis.x)), 0.001)
	)
	var stance := minf(0.49 - 0.14 * run, lateral_limit)
	var swing := clampf((phase - stance) / (1.0 - stance), 0.0, 1.0)
	var lift := sin(swing * PI) * run
	var stride := speed.normalized() * distance * stance
	var foot := pelvis * Vector3(side * width, ANKLE + up, -side * _hand * 0.069)
	if phase < stance:
		foot += stride * (0.5 - phase / stance)
	else:
		foot += stride * (smoothstep(0.0, 1.0, swing) - 0.5)
	# The trailing shoe gathers under the hips as the lead pushes out.
	# Short, low swings keep the stance wide without crossing ankles.
	var gather := 0.055 if not leading else -0.035
	foot -= pelvis.x * side * gather * lift * _shuffle
	foot.y += lift * lerpf(0.19, GAIT.shuffle_lift_m, _shuffle)
	var lead := (
		side == _hand if reach.z < -0.1 or _stroke.backhand > 0.35 else side * reach.x > 0.10
	)
	var depth := reach.length()
	var lunging := kit.uses_gold_mesh() and depth > 0.0 and _dive == 0.0
	if lunging and _planted_lunge >= 0:
		lead = i == _planted_lunge
	var plant := smoothstep(0.0, 0.95, absf(_stroke.pivot))
	if _steps.pivoting:
		plant = 1.0
	var stagger := -0.34 if side == _hand else 0.16
	stagger -= 0.13 * _stroke.rear
	var stance_foot := pelvis * Vector3(side * 0.22, ANKLE + up, stagger)
	foot = foot.lerp(stance_foot, plant)
	if side == _hand:
		if _steps.pivoting:
			foot.y += 0.11 * sin(PI * clampf(_steps.hips * _hand / 1.80, 0.0, 1.0))
		else:
			foot.y += 0.11 * _stroke.step_lift
	var lunge := (
		(pelvis * Vector3(side * 0.218, ANKLE + up, 0.0))
		+ reach.normalized() * (0.42 if lead else -0.3)
	)
	foot = foot.lerp(lunge, reach.length())
	var tuck := smoothstep(0.04, 0.34, up)
	foot += Vector3(0, 0.09, 0.11 + side * 0.083) * tuck
	# Racket-side heel folds behind the player, then drives forward as
	# the opposite leg sweeps back to absorb the landing.
	var rear := 1.0 - _scissor if side == _hand else _scissor
	var kick := Vector3(side * 0.17, ANKLE + up + lerpf(0.16, 0.34, rear), lerpf(-0.27, 0.49, rear))
	if _steps.spinning:
		kick = pelvis * kick
	var airborne := _air
	if kit.uses_gold_mesh() and side == _hand and _scissor > 0.5:
		# The non-racket foot takes the first load; the racket foot steps through.
		airborne += GAIT.landing_delay * airborne * (1.0 - airborne)
	foot = foot.lerp(kick, airborne)
	foot.z += side * _hand * (0.19 * _load - 0.17 * _landing)
	if _service.weight > 0.0:
		var plant_phase := clampf(2.0 * _service.high - (0.0 if side == _hand else 1.0), 0, 1)
		var stagger_z := lerpf(-0.13, 0.23, plant_phase)
		var planted := Vector3(
			side * 0.19, ANKLE + 0.055 * sin(plant_phase * PI), side * _hand * stagger_z
		)
		foot = foot.lerp(planted, _service.weight)
		lift *= 1.0 - _service.weight
	var previous := kit.shoes[i].position - travel
	# Stance holds the shoe in world space. Release it during swing, takeoff or lunge.
	var locked := (
		phase < stance and run > 0.02 and up < 0.003 and reach.length() < 0.05 and plant < 0.05
	)
	if _delta > 0.0 and locked and _step_locked[i]:
		foot.x = previous.x
		foot.z = previous.z
	elif _delta > 0.0 and run <= 0.02 and reach.length() < 0.05 and up < 0.003:
		foot = previous.move_toward(foot, _delta * lerpf(3.0, 8.0, plant))
	elif _delta > 0.0:
		foot = previous.move_toward(foot, _delta * 11.0)
	var landing := (
		lunging
		and depth >= 0.999
		and lead
		and _planted_lunge < 0
		and foot.distance_to(lunge) < 0.04
	)
	if landing:
		_planted_lunge = i
	var roll := 0.0
	var support := 0.0
	if lunging:
		var release := GAIT.lunge_release
		support = smoothstep(release.x, release.y, depth)
		var engaged := smoothstep(0.0, release.y, depth)
		lift *= 1.0 - engaged
		if not lead:
			roll = -GAIT.toe_push_rad * support
		elif _planted_lunge == i:
			# Keep the heel fixed as the hips travel over the lead foot.
			# Release towards the moving stance only after loading the knee.
			if _delta > 0.0 and not landing:
				foot = previous.move_toward(foot, (1.0 - support) * GAIT.lunge_return_mps * _delta)
			roll = -GAIT.toe_push_rad * sin(PI * support)

		else:
			roll = GAIT.heel_strike_rad * engaged * (1.0 - smoothstep(0.89, 1.0, depth))
		# Roll around the heel or toe without sinking the sole into the court.
		var radius := 0.08 if roll > 0.0 else 0.17
		foot.y = lerpf(foot.y, ANKLE * cos(roll) + radius * absf(sin(roll)), engaged)
		if lead and _planted_lunge == i:
			foot.y += GAIT.push_clearance_m * sin(PI * depth) * (1.0 - support)
	_step_locked[i] = locked
	# Preserve ground height and limit horizontal stride when abruptly changing direction.
	var extent := sqrt(maxf(0.0, pow(2 * LEG - 0.002, 2) - pow(hip.y - foot.y, 2)))
	var offset := (foot - hip).slide(Vector3.UP).limit_length(extent)
	var local := pelvis.inverse() * (hip + offset - kit.torso.position)
	if not (lunging and lead and _planted_lunge == i and support > 0.0):
		local.x = side * maxf(0.113, side * local.x)
	var placed := kit.torso.position + pelvis * local
	foot.x = placed.x
	foot.z = placed.z
	var forward := pelvis * Vector3(side * 0.31, 0, -1)
	if side == _hand:
		forward = forward.lerp(Vector3.FORWARD, 0.65 * _steps.advance)
	if lead:
		forward = forward.lerp(reach.normalized(), reach.length() * 0.7)
		if lunging:
			# Use the same heading for the knee and the toe.
			forward = forward.lerp(reach.normalized(), support)
	if _dive > 0:
		var trail := (
			hip - reach.normalized() * 0.85 + Vector3.UP.cross(reach.normalized()) * side * 0.12
		)
		trail.y = ANKLE
		foot = foot.lerp(trail, _dive)
		forward = forward.lerp(Vector3.DOWN, _dive)
	var knee := _joint(hip, foot, forward, LEG, LEG)
	_limb(kit.thighs[i], hip, knee)
	_limb(kit.calves[i], knee, foot)
	var angle := Basis(Vector3.UP, atan2(-forward.x, -forward.z))
	angle *= Basis(Vector3.RIGHT, roll - lift * 0.32 - tuck * 0.18 - _air * rear * 0.78)
	kit.shoes[i].transform = Transform3D(angle, foot)


func _arm(
	i: int,
	side: float,
	pose: Pose,
	shuttle: Vector3,
	run: float,
	weight: float,
	swing: float,
	approach: float,
	previous_chest: Transform3D
) -> void:
	var previous_palm := kit.palms[i].basis
	var hinge_weight := 0.0
	var shoulder := kit.torso.transform * Vector3(side * 0.226, 0.474, 0)
	var pump := run * cos(TAU * _cycle) * side * (1.0 - _shuffle)
	var wrist := shoulder + Vector3(side * 0.216, -0.19 - run * 0.13, -0.355 + pump * 0.21)
	wrist.y += _shuffle * run * 0.19
	# Keep the racket up in the chase, with the free arm counterbalancing.
	if side == _hand:
		wrist += Vector3(0, 0.15, -0.16) * _steps.advance
		wrist += Vector3(0, 0.24, 0.25) * _steps.retreat
	else:
		wrist += Vector3(0, 0.21, -0.09) * _steps.retreat
		wrist += Vector3(side * 0.13, 0.0, 0.36) * _steps.advance
	var stance_wrist := wrist
	var mirror := Vector3(side, 1, 1)
	var flat := _compact_backhand
	var pole := Vector3(side * 0.62, -0.86, 0.49)
	if side == _hand:
		var axis := Vector3(side * 0.34, 0.83, -0.42).normalized()
		# Carry the racket with the turning chest until the shuttle takes over.
		var chest := kit.torso.basis
		var carry := _stroke.rear
		# A jump can begin before the shuttle is close enough to read the grip.
		# Keep the chase preparation through takeoff and the forward pivot.
		if _steps.rear_chase or (_steps.spinning and weight == 0.0):
			carry = 1.0
		elif _receiving and weight == 0.0 and not pose.serving and shuttle.x * side < -0.25:
			carry = maxf(carry, smoothstep(0.0, 0.8, -side * chest.x.z))
		# Gold recovers with the frame edge toward the net and the head raised.
		# Leave the approach, service and overhead poses in charge once committed.
		var neutral := 0.0
		if kit.uses_gold_mesh():
			var active := maxf(maxf(approach, weight), maxf(_service.weight, _wind))
			active = maxf(active, maxf(carry, maxf(_steps.advance, _steps.retreat)))
			neutral = 1.0 - smoothstep(0.0, 1.0, active)
			var ready := Vector3.FORWARD.rotated(Vector3.RIGHT, GAIT.ready_elevation_rad)
			axis = axis.slerp(ready, neutral)
		wrist = wrist.lerp(shoulder + chest * Vector3(-side * 0.15, -0.10, -0.43), carry)
		axis = axis.lerp(chest * Vector3(side * 0.32, 0.87, -0.37).normalized(), carry)
		pole = pole.lerp(chest * Vector3(side * 0.63, -0.75, -0.25), carry)
		var prepared := (
			shuttle
			+ Vector3(side * 0.095, 0.073, 0.169) * (1.0 - carry) * (0.3 + 0.7 * _stroke.winding)
		)
		var target := (wrist + axis * Kit.GRIP_TO_CENTRE).lerp(prepared, approach)
		if weight > 0.0:
			var follow := _finish(pose.stroke, pose.jump_height)
			var depth := StrokeMotion.arc_depth(pose.stroke)
			if _stroke.gold_backhand:
				var offset: Vector3 = StrokeMotion.BACKHAND.finish_offset_m[pose.stroke]
				follow = _strike + offset * Vector3(side, 1, 1)
				depth = StrokeMotion.BACKHAND.arc_depth_m[pose.stroke]
				if pose.stroke == &"jump_smash":
					follow = follow.rotated(Vector3.UP, _steps.hips + side * PI)
			elif _stroke.reverse:
				follow = _strike + Vector3(-side * 0.14, -0.16, -0.42)
				if kit.uses_gold_mesh() and pose.stroke == &"lift":
					follow = _strike + GAIT.lift_finish_m * Vector3(side, 1, 1)
				elif pose.stroke == &"jump_smash":
					follow.y = 1.30 + pose.jump_height
					follow = follow.rotated(Vector3.UP, _steps.hips + side * PI)
			elif _strike.y < 1.05 and pose.stroke in [&"net", &"block"]:
				follow = _strike + Vector3(-side * 0.15, 0.24, -0.20)
			if _stroke.grounded_forehand:
				follow = StrokeMotion.OVERHEAD.finish_m[pose.stroke] * Vector3(side, 1, 1)
				depth = StrokeMotion.OVERHEAD.arc_depth_m[pose.stroke]
			var arc := _strike.lerp(follow, swing)
			arc += Vector3.FORWARD * sin(swing * PI) * depth
			target = target.lerp(arc, weight)
		# Cock the elbow beside the head and draw the racket behind the
		# shoulder before accelerating up to the real shuttle.
		var cocked := shoulder + Vector3(side * 0.18, 0.30, 0.22)
		target = target.lerp(cocked + Vector3(-side * 0.16, 0.18, 0.45), _wind)
		pole = pole.lerp(Vector3(side * 0.90, 0.16, 0.58), _wind)
		var reverse := _stroke.backhand
		var load := _stroke.winding * reverse
		var tucked := shoulder + chest * Vector3(-side * 0.16, -0.16, -0.37)
		var shaft := Vector3(side * 0.34, 0.34, 0.14)
		shaft = shaft.lerp(chest * Vector3(side * 0.32, 0.39, -0.10), carry)
		target = target.lerp(tucked + shaft, load)
		# Recover straight from the outside block pole to ready. Passing
		# through the inward backhand pole flips the bend across the wrist.
		var block := kit.uses_gold_mesh() and pose.stroke == &"block" and not _receiving
		if not block:
			pole = pole.lerp(Vector3(-side * 0.62, -0.9, -0.4), reverse)
		# Lead with the elbow on the racket side. Keep the hand in front
		# while the shaft reaches across to the backhand side.
		var outside := StrokeMotion.BACKHAND.drive_elbow
		if flat > 0.0:
			var low := 1.0 - StrokeMotion.drive_height(_strike.y if weight > 0.0 else shuttle.y)
			outside = outside.lerp(StrokeMotion.BACKHAND.block_elbow, low)
		pole = pole.lerp(outside * mirror, flat)
		var grip := _grip(shoulder, target, flat)
		wrist = wrist.lerp(grip, maxf(weight, approach)).lerp(cocked, _wind).lerp(tucked, load)
		if _gold_overhead and _wind > 0.0:
			# Fold the forearm up and forward from an outward, rearward elbow.
			# Build the wrist from the two bone lengths and the inside angle.
			var upper := (GAIT.jump_upper_arm * mirror).normalized()
			var lift := (GAIT.jump_forearm * mirror).slide(upper).normalized()
			var bend := GAIT.jump_elbow_rad
			var lower := lift * sin(bend) - upper * cos(bend)
			var loaded := shoulder + ARM * upper + FOREARM * lower
			wrist += (loaded - cocked) * _wind
		elif kit.uses_gold_mesh() and not _stroke.reverse and _wind > 0.0:
			# Lift over the shoulder before drawing back. Crossing the
			# elbow pole on a straight wrist path inverts the bend.
			var lift := smoothstep(0.0, GAIT.overhead_raise.y, _wind)
			var lateral := GAIT.overhead_wrist_m.x if pose.jump_progress == 0 else 0.0
			wrist.x = lerpf(wrist.x, shoulder.x + side * lateral, lift)
			wrist.y = lerpf(wrist.y, shoulder.y + GAIT.overhead_wrist_m.y, lift)
		if _service.weight > 0:
			wrist = wrist.lerp(_service.grip, _service.weight)
			target = target.lerp(_service.grip + _service.rod * Kit.GRIP_TO_CENTRE, _service.weight)
		var impact := pose.stroke_age <= _delta or _service.weight == 1.0
		if _delta > 0.0 and not impact:
			var previous_hand := kit.racket.position
			var speed_limit := 12.0
			if _gold_overhead and weight == 0.0 and not _steps.spinning:
				previous_hand += shoulder - kit.arms[i].position
				speed_limit = GAIT.jump_wrist_speed_mps
			wrist = previous_hand.move_toward(wrist, speed_limit * _delta)
		wrist = shoulder + (wrist - shoulder).limit_length(ARM + FOREARM - 0.003)
		if _delta > 0.0 and kit.uses_gold_mesh():
			# When the pole passes through the arm axis, its projection flips.
			# Turn around that axis within the reach circle, keeping both bones
			# and the racket contact fixed.
			var reach_axis := shoulder.direction_to(wrist)
			var prior := (kit.forearms[i].position - shoulder).slide(reach_axis)
			var bend := pole.slide(reach_axis)
			if (
				not prior.is_zero_approx()
				and not bend.is_zero_approx()
				and not (_gold_overhead and _wind > 0.0 and _wind < 0.99)
			):
				var turn := prior.signed_angle_to(bend, reach_axis)
				var limit := GAIT.elbow_turn_rad_s * _delta
				pole = prior.rotated(reach_axis, clampf(turn, -limit, limit))
			# Near full extension a small change in reach can fold the arm
			# abruptly. Let the hand follow the upper arm between contacts.
			if weight > 0.0 and pose.stroke_age > _delta and not pose.serving:
				var previous := shoulder.direction_to(kit.forearms[i].position) * ARM
				var upper := _joint(shoulder, wrist, pole, ARM, FOREARM) - shoulder
				var angle := previous.angle_to(upper)
				var cap := GAIT.upper_arm_rad_s * _delta
				if angle > cap and not previous.is_zero_approx():
					var guided := previous.slerp(upper, cap / angle)
					var hinge := shoulder + guided
					wrist = hinge + hinge.direction_to(wrist) * FOREARM
					pole = guided
		var rod := wrist.direction_to(target)
		# Keep the shaft tall through preparation. The elbow can lead without
		# adding the shaft's backward tilt to an already cocked wrist.
		if (
			kit.uses_gold_mesh()
			and not _stroke.reverse
			and weight == 0
			and (_wind > 0 or pose.jump_progress > 0)
		):
			var raised := smoothstep(0.0, GAIT.overhead_raise.x, maxf(_wind, wrist.y - shoulder.y))
			pole = pole.lerp(GAIT.overhead_pole * mirror, raised)
			var window := GAIT.elbow_window
			var phase := pose.jump_progress
			var lead := smoothstep(window.x, window.y, phase)
			if phase == 0 and _stroke.overhead > 0:
				# Bring the elbow through as the loaded arm starts to extend.
				lead = _wind
			var release := 1.0 - _wind if phase > 0 else 0.0
			var lag := lead * (1.0 - release * release)
			var lead_pole := Vector3(side, 0.45, -1.0)
			if _gold_overhead:
				lead_pole = GAIT.jump_upper_arm * mirror
				lag = _wind
			pole = pole.lerp(lead_pole, lag)
			var upright := Vector3.UP.rotated(Vector3.RIGHT, lead * GAIT.racket_lag_rad)
			var preparation := lerpf(_wind, 1.0, lead) * (1.0 - release * release)
			rod = rod.slerp(upright, preparation)
		if rod.is_zero_approx():
			rod = kit.racket.basis.y
		if _delta > 0.0 and not impact:
			var angle := kit.racket.basis.y.angle_to(rod)
			if angle > 25.0 * _delta:
				rod = kit.racket.basis.y.slerp(rod, 25.0 * _delta / angle)
		var face := _stroke.racket_basis(
			rod, kit.racket.basis, weight, _delta, impact, neutral * side
		)
		if kit.uses_gold_mesh():
			var preparing := pose.lunging and _receiving and _dive == 0.0
			var finishing := pose.stroke in [&"net", &"lift", &"block"] and weight > 0.0
			if preparing and not _lunge_grip:
				_lunge_lane = _hand if shuttle.x * _hand >= 0.0 else -_hand
			_lunge_grip = preparing or (_lunge_grip and finishing and not _receiving)
			if _lunge_grip:
				if preparing or pose.stroke_age < _last_age:
					var aim := _strike
					if preparing:
						var preparation := (
							GAIT.forehand_setup_m if _lunge_lane == _hand else GAIT.lift_setup_m
						)
						var setup := shoulder + preparation * Vector3(_lunge_lane, 1, 1)
						var height := clampf(shuttle.y - setup.y, -0.35, 0.35)
						setup.y += height * 0.10
						# Let distant and high feeds keep their extended preparation.
						var extended := smoothstep(0.75, 1.35, shoulder.distance_to(shuttle))
						var settle := smoothstep(0.92, 1.0, pose.lunge.length())
						aim = setup.lerp(shuttle, maxf(settle, extended))
					_set_lunge_grip(shoulder, aim)
				var amount := smoothstep(0.0, 0.48, pose.lunge.length()) if preparing else weight
				hinge_weight = smoothstep(0.35, 0.85, pose.lunge.length()) if preparing else amount
				var sweep := 0.0 if preparing else swing * GAIT.lunge_sweep_rad
				# Raise the arm as a unit. Only the hinge changes the grip relative to it.
				var raise_arm := Basis(Vector3.RIGHT, sweep)
				var guided := raise_arm * _contact_face * Basis(Vector3.BACK, sweep * _lunge_lane)
				var hand := raise_arm * _contact_hand
				var elbow_goal := raise_arm * _contact_elbow
				if not preparing and pose.stroke == &"lift":
					# Open the elbow and drive the hand out in one plane.
					# Blend once to the moving ready pose. The normal grip and
					# twist already include a recovery fade.
					wrist = stance_wrist
					var finish := GAIT.lift_reach_m * Vector3(_lunge_lane, 1, 1)
					hand = _contact_hand.lerp(finish, swing)
					elbow_goal = _joint(Vector3.ZERO, hand, _contact_elbow, ARM, FOREARM)
					var lower := elbow_goal.direction_to(hand)
					var carry_arm := Basis(
						Quaternion(_contact_elbow.direction_to(_contact_hand), lower)
					)
					guided = (
						Basis(lower, _stroke.twist / weight * GAIT.lift_roll)
						* carry_arm
						* _contact_face
						* Basis(Vector3.BACK, sweep * _lunge_lane)
					)
				elif not preparing:
					var lower := elbow_goal.direction_to(hand)
					guided = Basis(lower, _stroke.twist / weight) * guided
				if not preparing:
					var ready := Vector3.FORWARD.rotated(Vector3.RIGHT, GAIT.ready_elevation_rad)
					var normal := Vector3.RIGHT * side
					face = Basis(ready.cross(normal), ready, normal)
				if preparing and _delta > 0.0:
					var old := kit.racket.basis.orthonormalized()
					var distance := old.get_rotation_quaternion().angle_to(
						guided.get_rotation_quaternion()
					)
					guided = old.slerp(
						guided, minf(1.0, GAIT.lunge_grip_rad_s * _delta / maxf(distance, 0.0001))
					)
				face = (
					guided
					if amount >= 1.0
					else face.orthonormalized().slerp(guided, amount).orthonormalized()
				)
				if not preparing and pose.stroke == &"lift" and amount < 1.0:
					# Return the shaft along its shortest arc, independent of face roll.
					var rest := Vector3.FORWARD.rotated(Vector3.RIGHT, GAIT.ready_elevation_rad)
					var shaft_return := rest.slerp(guided.y, amount)
					face = Basis(Quaternion(face.y, shaft_return)) * face
				wrist = wrist.lerp(shoulder + hand, amount)
				pole = pole.lerp(elbow_goal.normalized(), amount)
		kit.racket.transform = Transform3D(face, wrist)
		var thumb := _service.thumb * _service.weight
		kit.wrap_handle(
			i,
			lerpf(lerpf(_stroke.roll, 1.88, thumb), 0.0, hinge_weight),
			maxf(_stroke.thumb, thumb),
			_delta if _service.weight == 0.0 and not _gold_overhead else 0.0
		)
	elif _steps.spinning:
		# Carry the free arm with the ribs. A court-space speed limit would
		# drag the wrist through the chest during the fastest part of the turn.
		var chest := kit.torso.basis
		var opening := smoothstep(0.03, 0.46, pose.jump_progress)
		var settling := 0.0
		if weight > 0.0:
			opening = maxf(opening, smoothstep(0.0, 0.04, pose.stroke_age))
			opening *= 1.0 - smoothstep(0.04, 0.29, pose.stroke_age)
			settling = smoothstep(0.27, StrokeMotion.RELEASE, pose.stroke_age)
		var bent := Vector3(side * 0.16, -0.38, -0.26)
		var spread := Vector3(side * 0.54, -0.16, 0.04)
		var offset := (chest * bent.lerp(spread, opening)).lerp(wrist - shoulder, settling)
		wrist = shoulder + offset.limit_length(ARM + FOREARM - 0.003)
		pole = (chest * Vector3(side * 0.32, -0.82, 0.60)).lerp(pole, settling)
	else:
		# Keep the counterbalance and its speed limit in the same moving frame.
		var chest := kit.torso.basis
		wrist = shoulder + chest * (wrist - shoulder)
		var balance := shoulder + chest * Vector3(side * 0.42, -0.08, 0.31)
		var other_shot := 1.0 - smoothstep(0.0, 0.25, _stroke.rear)
		wrist = wrist.lerp(balance, _stroke.backhand * other_shot)
		wrist = wrist.lerp(balance, maxf(weight * other_shot, pose.lunge.length()))
		# Carry a relaxed arm beside the ribs as the chest turns. Open it
		# progressively opposite the hitting arm, then fold back into ready.
		var rear := 1.0 if _steps.rear_chase else _stroke.rear
		var spread := _stroke.rear * (1.0 - swing if weight > 0.0 else 1.0)
		var sway := run * sin(TAU * _cycle) * 0.045
		var loose := Vector3(side * 0.16, -0.38 + sway, -0.26 - sway)
		var open := Vector3(side * 0.39, -0.40, 0.10)
		wrist = wrist.lerp(shoulder + chest * loose.lerp(open, spread), rear)
		pole = (chest * pole.lerp(Vector3(side * 0.32, -0.82, 0.60), rear)).lerp(
			pole, _service.weight
		)
		var guide := shoulder + chest * Vector3(side * 0.13, 0.48, -0.35)
		if _gold_overhead:
			guide = shoulder + GAIT.jump_guide_m * mirror
		wrist = wrist.lerp(guide, _wind)
		wrist = wrist.lerp(shoulder + chest * Vector3(side * 0.10, -0.34, -0.29), _drive)
		wrist = wrist.lerp(
			shoulder + chest * (StrokeMotion.BACKHAND.drive_balance_m * mirror), flat
		)
		pole = pole.lerp(chest * Vector3(side, -1, 1), flat)
		wrist = wrist.lerp(_service.free, _service.weight)
		if _delta > 0.0 and not pose.serving:
			var previous := kit.forearms[i].transform * (Vector3.DOWN * FOREARM)
			previous = kit.torso.transform * (previous_chest.inverse() * previous)
			wrist = previous.move_toward(wrist, lerpf(7.5, 12.0, rear) * _delta)
		wrist = shoulder + (wrist - shoulder).limit_length(ARM + FOREARM - 0.003)
	var elbow := _joint(shoulder, wrist, pole, ARM, FOREARM)
	_limb(kit.arms[i], shoulder, elbow)
	_limb(kit.forearms[i], elbow, wrist)
	if side == _hand:
		var pickup := _strike.y < 1.05 and pose.stroke in [&"net", &"block", &"lift"]
		var jump_backhand := pose.stroke == &"jump_smash" and _stroke.reverse
		if (
			(pickup or jump_backhand or (kit.uses_gold_mesh() and weight > 0.0))
			and not _lunge_grip
			and _delta > 0
			and pose.stroke_age > _last_age
			and pose.stroke_age < StrokeMotion.FINISH
		):
			var turn := _stroke.finish_roll(
				previous_palm, kit.palms[i].basis, elbow.direction_to(wrist), pose.stroke_age
			)
			kit.turn_grip(i, turn)
		# Roll around the forearm axis, preserving the solved wrist.
		kit.forearms[i].basis *= Basis(Vector3.DOWN, _stroke.twist)
		if hinge_weight > 0.0:
			# Carry the hinge with the forearm instead of twisting the wrist.
			var arm := kit.forearms[i].basis
			var normal := kit.racket.basis.z.slide(arm.y)
			if not normal.is_zero_approx():
				var align := arm.z.signed_angle_to(normal, arm.y)
				kit.forearms[i].basis = Basis(arm.y, align * hinge_weight) * arm


# Solve the forearm and handle as one bent link. Their plane supplies the
# hinge normal, so the strings do not roll independently of the grip.
func _set_lunge_grip(shoulder: Vector3, point: Vector3) -> void:
	var shaft := Kit.GRIP_TO_CENTRE
	var span := sqrt(
		FOREARM * FOREARM + shaft * shaft + 2.0 * FOREARM * shaft * cos(GAIT.lunge_wrist_rad)
	)
	var offset := (point - shoulder).limit_length(ARM + FOREARM + shaft - 0.003)
	var distance := offset.length()
	span = clampf(span, distance - ARM + 0.002, ARM + maxf(0.0, distance - 0.002))
	# The elbow belongs on the racket side, even when the contact lane changes.
	var rear := Vector3(_hand * 0.35, -1.0, 0.3)
	if _lunge_lane == _hand:
		rear = GAIT.forehand_elbow * Vector3(_hand, 1, 1)
	_contact_elbow = _joint(Vector3.ZERO, offset, rear, ARM, span)
	var lane := _lunge_lane
	var inward := Vector3(-lane * 0.35, -0.2, -1.0)
	if lane == _hand:
		inward = GAIT.forehand_grip * Vector3(_hand, 1, 1)
	_contact_hand = _joint(_contact_elbow, offset, inward, FOREARM, shaft)
	var rod := _contact_hand.direction_to(offset)
	var lower := _contact_elbow.direction_to(_contact_hand)
	var normal := lower.cross(rod).normalized() * -lane
	if normal.is_zero_approx():
		normal = rod.cross(Vector3.RIGHT if absf(rod.x) < 0.9 else Vector3.UP).normalized()
	_contact_face = Basis(rod.cross(normal), rod, normal).orthonormalized()


func _grip(shoulder: Vector3, target: Vector3, flat: float) -> Vector3:
	# Solve shoulder-to-hand and hand-to-string-bed first, then the elbow.
	var high := smoothstep(-0.56, -0.12, target.y - shoulder.y)
	var bend := Vector3(_hand * 0.56, 1.0 - 2.0 * high, -0.48)
	var distance := shoulder.distance_to(target)
	var direction := shoulder.direction_to(target)
	if _delta > 0.0 and distance > 0.01:
		var previous := (kit.racket.position - shoulder).slide(direction)
		var desired := bend.slide(direction)
		if previous.length_squared() > 0.001 and desired.length_squared() > 0.001:
			var angle := previous.signed_angle_to(desired, direction)
			bend = previous.rotated(direction, clampf(angle, -15.0 * _delta, 15.0 * _delta))
	# Keep the elbow bend on the chest side of the swing as the backhand extends.
	bend = bend.lerp(-kit.torso.basis.z, _stroke.rear * 0.65)
	bend = bend.lerp(StrokeMotion.BACKHAND.drive_grip * Vector3(_hand, 1, 1), flat)
	var limits := StrokeMotion.BACKHAND.compact_reach
	var reach := lerpf(limits.x, limits.y, StrokeMotion.drive_height(target.y))
	var extension := clampf(distance * lerpf(0.76, reach, flat), 0.40, ARM + FOREARM - 0.005)
	extension = maxf(extension, Kit.GRIP_TO_CENTRE - distance * 0.8)
	return _joint(shoulder, target, bend, extension, Kit.GRIP_TO_CENTRE)


func _finish(stroke: StringName, height: float) -> Vector3:
	var end := Vector3(_hand * 0.06, 1.57, -0.82)
	match stroke:
		&"serve", &"lift":
			end = Vector3(_hand * 0.32, 1.84, -0.69)
		&"smash", &"kill", &"jump_smash", &"half_smash":
			end = Vector3(-_hand * 0.312, 0.828, -0.52)
		&"drop", &"net", &"block", &"slice", &"fast_drop":
			end = Vector3(_hand * 0.36, 1.33, -0.94)
		&"drive":
			end = Vector3(-_hand * 0.4, 1.35, -0.68)
	return end + Vector3.UP * height


## Solve a two-link limb in the plane defined by the goal and bending direction.
static func _joint(
	start: Vector3, goal: Vector3, pole: Vector3, first: float, second: float
) -> Vector3:
	var direction := start.direction_to(goal)
	if direction.is_zero_approx():
		direction = Vector3.FORWARD
	var bend := pole.slide(direction).normalized()
	if bend.is_zero_approx():
		bend = (
			direction.cross(Vector3.UP if absf(direction.y) < 0.9 else Vector3.RIGHT).normalized()
		)
	var length := maxf(0.0001, start.distance_to(goal))
	var along := clampf(
		(length * length + first * first - second * second) / (2 * length), -first, first
	)
	return start + direction * along + bend * sqrt(maxf(0.0, first * first - along * along))


static func _limb(part: Node3D, a: Vector3, b: Vector3) -> void:
	part.transform = Transform3D(Basis(Quaternion(Vector3.DOWN, a.direction_to(b))), a)
