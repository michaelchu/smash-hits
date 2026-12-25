extends RefCounted

enum Style { BALANCED, ATTACK, TOUCH, SAFE, COUNTER }

## Convert a shot choice to target depth (metres) and airtime (seconds).
## These profile adjustments end at launch. Flight never steers to the target.
const Flight := preload("res://src/simulation/flight.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Config := preload("res://src/simulation/config.gd")


## Snapshot shared by the live selector and previews. Both opponents must
## leave a lane exposed before a doubles player steers into it.
class Plan:
	var style := Style.BALANCED
	var previous: StringName = &""
	var rear_support := false
	var front_support := false
	var guarded := false
	var deep := true
	var forward := true
	var rushing := true
	var recovering := true
	var left_gap := INF
	var right_gap := INF

	func observe(rival: Footwork, config: Config) -> void:
		var next := rival.position + rival.velocity * config.auto_read_time
		var depth := absf(rival.position.z)
		var speed := signf(rival.position.z) * rival.velocity.z
		guarded = guarded or depth <= config.net_guard_depth
		deep = deep and (absf(next.z) >= config.auto_deep or speed > config.auto_rush_speed)
		forward = forward and absf(next.z) <= config.net_play_depth
		rushing = rushing and speed < -config.auto_rush_speed
		recovering = recovering and (rival.recovery > 0 or rival.lunging() or rival.diving)
		left_gap = minf(left_gap, absf(next.x + config.auto_lane))
		right_gap = minf(right_gap, absf(next.x - config.auto_lane))

	func lane(config: Config) -> float:
		if not is_finite(left_gap) or absf(left_gap - right_gap) < config.auto_open_gap:
			return 0.0
		return config.auto_lane if right_gap > left_gap else -config.auto_lane


class Result:
	var kind: StringName
	var path: Vector2
	var target_x: float
	var quality: float
	var backhand: bool
	var pace := 1.0


static func drop(profile: Vector2, contact: Vector3, config: Config) -> Vector2:
	# Subtract more hang time per metre of contact height in the forecourt.
	var near := 1.0 - clampf(absf(contact.z) / config.drop_reference_depth, 0.0, 1.0)
	var gain := config.drop_height_gain
	var seconds_per_metre := lerpf(gain.x, gain.y, near * near)
	profile.y = maxf(config.min_drop_time, profile.y - contact.y * seconds_per_metre)
	return profile


static func smash(
	x: float, contact: Vector3, config: Config, kind: StringName, depth_aim := 0.0
) -> Vector2:
	# A high forecourt contact can attack a steeper angle. Project the
	# line through the tape margin, bounded by the playable target depths.
	var kill := kind == &"kill"
	var half := kind == &"half_smash"
	var profile := config.smash
	var height := config.net_height + config.smash_margin
	if kill:
		# A low, late snap closes the face too far. Let the usual tape
		# collision decide the outcome, including glancing deflections.
		var late := 1.0 - smoothstep(config.kill_height, config.smash_height, contact.y)
		height = config.net_height + config.kill_margin - config.kill_late_drop * late
	if contact.y > height:
		var depth := absf(contact.z) * height / (contact.y - height)
		profile.x = clampf(
			depth, config.kill_min_depth if kill else config.min_smash_depth, profile.x
		)
	# A steep finish still has to pass the tape. Retain half the normal
	# margin where a lower contact or a longer approach limits the angle.
	if depth_aim != 0.0:
		var margin := config.net_height + config.smash_margin * 0.5
		var floor_depth := absf(contact.z) * margin / maxf(contact.y - margin, 0.01)
		var limit := minf(profile.x, maxf(floor_depth, config.net_shot.x))
		profile.x = clampf(
			profile.x + depth_aim * config.smash_depth_adjustment, limit, config.half_length
		)
	var length := config.aerodynamic_length
	if half:
		# Keep flight time within the drive window so the slower
		# smash still leaves the racket on a downward trajectory.
		profile.y = minf(profile.y, config.half_smash_pace * config.drive.y)
		# On long diagonals a shorter target keeps the half smash
		# under the speed cap without resorting to a high arc.
		var max_length := length * log(1.0 + config.max_launch_speed * profile.y / length)
		var length_z := sqrt(maxf(0.0, max_length ** 2 - (x - contact.x) ** 2 - contact.y ** 2))
		profile.x = clampf(length_z - absf(contact.z), config.min_smash_depth, profile.x)
	# Estimate flight time from the drag-only distance at full speed.
	var target := Vector3(x, 0.0, -signf(contact.z) * profile.x)
	var seconds := (
		length * (exp(contact.distance_to(target) / length) - 1.0) / config.max_launch_speed
	)
	profile.y = clampf(seconds, config.kill_min_time if kill else config.min_smash_time, profile.y)
	if half:
		profile.y /= config.half_smash_pace
	return profile


static func launch(
	flight: Flight,
	point: Vector3,
	target: Vector3,
	duration: float,
	pace: float,
	kind: StringName,
	feet: Footwork
) -> Vector3:
	var initial := flight.launch(point, target, duration).limit_length(
		flight.config.max_launch_speed * pace
	)
	return jump_launch(point, initial, feet, flight) if kind == &"jump_smash" else initial


## Only a high, clean contact close to the apex earns the full bonus.
## Preserve the shot's horizontal heading and apply all changes before flight.
static func jump_launch(
	point: Vector3, initial: Vector3, feet: Footwork, flight: Flight
) -> Vector3:
	var config := flight.config
	var peak := feet.stats.motion.jump_height
	var timing := smoothstep(peak * config.jump_smash_start, peak, feet.jump_height)
	var bonus := timing * smoothstep(0.75, 1.0, feet.quality)
	if bonus <= 0.0 or point.z * initial.z >= 0.0:
		return initial
	var fast := initial * (1.0 + config.jump_smash_speed_gain * bonus)
	if feet.stats.id:
		fast = fast.limit_length(config.max_launch_speed * config.attack_cap)
	var axis := fast.cross(Vector3.DOWN).normalized()
	var low := 0.0
	var high := config.jump_smash_angle * bonus
	var angle := high
	# Try full steepness first. Narrow the angle if it would bury a
	# previously playable smash in the tape, especially from deep court.
	for attempt in 7:
		var trial := fast.rotated(axis, angle)
		if _clears_tape(point, trial, flight):
			if attempt == 0:
				return trial
			low = angle
		else:
			high = angle
		angle = (low + high) * 0.5
	return fast.rotated(axis, low)


static func _clears_tape(point: Vector3, initial: Vector3, flight: Flight, margin := -1.0) -> bool:
	var path := Flight.State.new()
	path.reset(point, initial)
	var config := flight.config
	var step := 1.0 / 60.0
	for tick in ceili(config.smash.y / step):
		var before := path.position
		flight.advance(path, step)
		if point.z * path.position.z <= 0.0:
			var cross := before.lerp(path.position, before.z / (before.z - path.position.z))
			var clearance := config.smash_margin * 0.5 if margin < 0 else margin
			return cross.y > config.tape_height(cross.x) + clearance
		if path.position.y <= config.net_height:
			break
	return false


static func minimum(action: StringName, config: Config, z := INF) -> float:
	match action:
		&"half_smash":
			return config.half_smash_height
		&"smash":
			return config.attack_height(z)
		&"drive":
			return config.drive_height
		&"slice", &"attack_clear", &"fast_drop":
			return config.slice_height
	return config.min_contact


## Humans can salvage a low manual stroke within ordinary racket reach.
static func contact_minimum(action: StringName, feet: Footwork, config: Config, z: float) -> float:
	if feet.human_controlled and action in [&"smash", &"drive", &"slice"]:
		return config.min_contact
	return minimum(action, config, z)


## Test the proposed attack through the same drag solver as live play.
static func _safe_kill(point: Vector3, x: float, config: Config) -> bool:
	var path := smash(x, point, config, &"kill")
	var target := Vector3(x, 0, -signf(point.z) * path.x)
	var flight := Flight.new(config)
	var initial := flight.launch(point, target, path.y).limit_length(config.max_launch_speed)
	return _clears_tape(point, initial, flight, config.auto_kill_margin)


static func _forecourt(
	plan: Plan,
	point: Vector3,
	stretch: float,
	balanced: bool,
	forward: bool,
	config: Config,
	aim: float
) -> StringName:
	var style := plan.style if plan else Style.BALANCED
	var guarded := plan != null and plan.guarded
	var setup := style == Style.ATTACK or (plan != null and plan.rear_support)
	var height := config.net_touch_height
	var reach := config.net_touch_reach
	if style == Style.TOUCH or setup:
		height = config.net_technique_height if style == Style.TOUCH else config.net_setup_height
		reach = config.net_setup_reach
	elif style == Style.SAFE:
		height = config.hip_height
		reach = config.attack_reach_ratio
	if not balanced and style != Style.SAFE:
		reach = maxf(reach, config.net_run_reach)
	var high := point.y >= config.lift_height
	# Swept contact on a forward lunge occurs at the reach boundary.
	# Only play a touch there if the shuttle is still high and in front.
	if forward and style != Style.SAFE and point.y >= config.drive_height:
		reach = 1.0
	if stretch > reach + 0.000001:
		return &"clear"
	if balanced and point.y >= config.attack_height(point.z) and _safe_kill(point, aim, config):
		return &"smash"
	if (
		high
		or (
			style == Style.COUNTER
			and point.y >= config.net_counter_height
			and stretch <= config.attack_reach_ratio
		)
	):
		return &"drive"
	if guarded or absf(point.z) < config.net_standoff or point.y < height:
		return &"clear"
	return &"drop"


## Select legal overhead variations from the same profiles used by the CPU.
static func _build_attack(
	plan: Plan, point: Vector3, overhead: float, config: Config
) -> StringName:
	var finish := point.y >= overhead
	var half := point.y >= config.half_smash_height and absf(point.z) <= config.auto_half_depth
	var soft := plan.previous in [&"drop", &"slice", &"fast_drop", &"net"]
	var choice := &"smash" if finish else &"drive"
	if plan.front_support and (finish or half):
		# A downward attack gives the front partner a chance at the block.
		choice = (
			&"half_smash" if half and (not finish or config.is_smash(plan.previous)) else &"smash"
		)
	elif plan.recovering and finish:
		choice = &"smash"
	elif not finish and (plan.forward or (plan.rushing and (soft or plan.style == Style.ATTACK))):
		choice = &"attack_clear"
	elif plan.rushing and not finish:
		# A rival still moving through midcourt can intercept a flat clear.
		choice = &"half_smash" if half else &"drive"
	elif plan.deep and not soft:
		match plan.style:
			Style.TOUCH:
				choice = &"slice"
			Style.COUNTER, Style.ATTACK:
				choice = &"fast_drop"
			_:
				choice = &"drop"
	elif not finish or not soft:
		match plan.style:
			Style.TOUCH:
				choice = &"drive" if soft else (&"slice" if finish else &"fast_drop")
			Style.SAFE:
				choice = &"clear" if not finish else &"drop"
			Style.ATTACK:
				if not finish:
					choice = &"half_smash" if half else &"drive"
			Style.COUNTER:
				if half:
					choice = &"half_smash"
	return choice


## Return a request, just like a manual button. Resolve variants (lift,
## kill, net, jump smash) only after checking the actual contact.
static func automatic(
	point: Vector3,
	body: Vector3,
	velocity: Vector3,
	jump: float,
	energy: float,
	recovery: float,
	config: Config,
	incoming: StringName = &"",
	plan: Plan = null,
	aim := 0.0
) -> StringName:
	# A quick defensive tap absorbs a downward attack. A flat drive
	# still leaves the receiver free to counter-drive from a good stance.
	if config.is_smash(incoming) and point.y < config.smash_height:
		return &"block"
	var offset := Vector2(point.x - body.x, point.z - body.z)
	var depth := absf(point.z)
	var reach := config.reach * config.attack_reach_ratio
	var balanced := (
		velocity.length() <= config.human_speed * config.attack_speed_ratio
		and recovery <= 0.0
		and energy >= config.fatigue_threshold
	)
	var controlled := (
		velocity.length() <= config.human_speed * config.net_run_ratio
		and energy >= config.net_run_energy
		and recovery <= config.net_run_recovery
		and absf(velocity.x) <= config.human_speed * config.attack_speed_ratio
		and velocity.z * signf(point.z) <= 0.0
	)
	if jump == 0.0 and depth <= config.net_play_depth and (balanced or controlled):
		var forward := (
			controlled
			and offset.y * signf(point.z) < 0.0
			and velocity.z * signf(point.z) < 0.0
			and absf(offset.x) <= reach
		)
		return _forecourt(
			plan, point, offset.length() / config.reach, balanced, forward, config, aim
		)
	var putaway := false
	# A short reply in front allows a compact downward swing. Keep the
	# normal lateral limit and require more height farther from the net.
	if (
		jump == 0.0
		and depth > config.net_play_depth
		and depth <= config.putaway_depth
		and depth <= absf(body.z)
	):
		var distance := inverse_lerp(config.net_play_depth, config.putaway_depth, depth)
		var height := lerpf(config.putaway_height.x, config.putaway_height.y, distance)
		putaway = (
			point.y >= height
			and absf(offset.x) <= reach
			and offset.length() <= config.reach * config.putaway_reach_ratio
		)
	if not balanced or (offset.length() > reach and not putaway):
		return &"clear"

	# Deeper smashes need a higher interception to get over the tape.
	var overhead := config.attack_height(point.z) + jump
	if not config.in_kill_zone(point.z):
		overhead = maxf(
			overhead, lerpf(config.smash_height, config.max_contact, depth / config.half_length)
		)
	if (
		not putaway
		and plan != null
		and jump == 0
		and depth > config.net_play_depth
		and point.y >= config.slice_height
	):
		return _build_attack(plan, point, overhead, config)
	if putaway or point.y >= overhead:
		return &"smash"
	return &"drive" if point.y >= maxf(config.drive_height + jump, config.lift_height) else &"clear"


static func classify(
	action: StringName, point: Vector3, height: float, config: Config
) -> StringName:
	var front := absf(point.z) <= config.net_play_depth
	match action:
		&"clear":
			if point.y < config.lift_height:
				return &"lift"
		&"drop":
			if front and point.y < config.smash_height:
				return &"net"
		&"smash":
			if height > config.jump_height * 0.5:
				return &"jump_smash"
			if front:
				return &"kill"
	return action


static func profile(kind: StringName, x: float, point: Vector3, config: Config) -> Vector2:
	match kind:
		&"lift", &"attack_clear":
			return config.lift if kind == &"lift" else config.attack_clear
		&"drop", &"slice", &"fast_drop":
			var soft := config.drop if kind == &"drop" else config.slice
			return drop(config.fast_drop if kind == &"fast_drop" else soft, point, config)
		&"block", &"net":
			var touch := config.block if kind == &"block" else config.net_shot
			touch.y -= (config.block_height_gain if kind == &"block" else 0.195) * point.y
			return touch
		&"drive":
			var flat := config.drive
			flat.y += 0.2 * (1.8 - point.y)
			return flat
		&"smash", &"jump_smash", &"kill", &"half_smash":
			return smash(x, point, config, kind)
	return config.clear


## Positive depth aims toward the opposing baseline on either side.
static func _place(
	kind: StringName, x: float, point: Vector3, config: Config, depth: float
) -> Vector2:
	if depth != 0.0 and kind in [&"smash", &"jump_smash", &"kill"]:
		return smash(x, point, config, kind, depth)
	var path := profile(kind, x, point, config)
	if depth == 0.0:
		return path
	match kind:
		&"clear":
			var clear := config.high_clear if depth > 0 else config.attack_clear
			path = path.lerp(clear, absf(depth))
		&"drop", &"slice":
			if depth > 0.0:
				depth *= smoothstep(config.lift_height, config.smash_height, point.y)
			var soft := config.fast_drop if depth > 0 else config.stop_drop
			path = path.lerp(drop(soft, point, config), absf(depth))
		&"net", &"block":
			if depth > 0.0:
				depth *= smoothstep(config.hip_height, config.lift_height, point.y)
			path += config.net_adjustment * depth
		&"lift":
			path += config.lift_adjustment * depth
		&"drive":
			path += config.drive_adjustment * depth
	return path


## A held touch smashes whenever the shuttle is high enough and a kill clears
## the tape. A sideways swipe drives from its usual height. Otherwise the
## automatic selection keeps the rally going.
static func _attempt(feet: Footwork, point: Vector3, x: float, config: Config) -> StringName:
	if feet.intent == Footwork.Intent.DRIVE:
		var high := point.y - feet.jump_height >= config.drive_height - 0.000001
		return &"drive" if high else &""
	if feet.intent != Footwork.Intent.SMASH:
		return &""
	if point.y - feet.jump_height < config.attack_height(point.z) - 0.000001:
		return &""
	if absf(point.z) <= config.net_play_depth and not _safe_kill(point, x, config):
		return &""
	return &"smash"


## A contact combines directional drift with one seeded placement sample.
## The preview and the actual swing use the same sample.
static func resolve(
	action: StringName,
	x: float,
	point: Vector3,
	feet: Footwork,
	config: Config,
	depth_aim: float = 0.0,
	charge := 0.0,
	incoming: StringName = &"",
	variation := Vector2.ZERO,
	plan: Plan = null
) -> Result:
	var required := minimum(action, config, point.z)
	var emergency := (
		contact_minimum(action, feet, config, point.z) < required
		and point.y - feet.jump_height < required - 0.000001
	)
	if action == &"hit" and not feet.diving:
		match feet.intent:
			Footwork.Intent.CLEAR:
				action = &"clear"
			Footwork.Intent.DROP:
				action = &"drop"
	var auto_hit := action == &"hit" or emergency
	if auto_hit:
		if (
			plan != null
			and is_zero_approx(x)
			and not feet.diving
			and feet.jump_height == 0.0
			and not emergency
		):
			x = plan.lane(config)
		action = _attempt(feet, point, x, config)
		if action == &"":
			action = automatic(
				point,
				feet.position,
				feet.velocity,
				feet.jump_height,
				feet.energy,
				feet.recovery,
				config,
				incoming,
				plan,
				x
			)
			var calm := feet.intent in [Footwork.Intent.PLACE, Footwork.Intent.DRIVE]
			if calm and action in [&"smash", &"half_smash"]:
				# Keep a tap in play with a flat reply in front, or a clear behind.
				var front := absf(point.z) <= config.putaway_depth
				action = &"drive" if front else &"clear"
	var result := Result.new()
	result.kind = classify(action, point, feet.jump_height, config)
	if feet.diving:
		result.kind = &"block" if config.is_attack(incoming) else &"lift"
		depth_aim = 0.0
	result.target_x = x
	# Steering into a rescue also aims toward that sideline. Leave room
	# for the outward placement error of a stretched defensive return.
	if auto_hit and config.is_attack(incoming) and result.kind in [&"block", &"clear", &"lift"]:
		result.target_x *= config.defense_aim_ratio
	result.path = _place(result.kind, x, point, config, clampf(depth_aim, -1.0, 1.0))

	var offset := Vector2(point.x - feet.position.x, point.z - feet.position.z)
	var stretched := smoothstep(0.6, 1.0, offset.length() / config.reach)
	var rushed := smoothstep(2.0, 6.5, feet.velocity.length())
	var minimum_height := minimum(action, config, point.z) + feet.jump_height
	var late := 1.0 - smoothstep(minimum_height, minimum_height + 0.45, point.y)
	var tired := 1.0 - smoothstep(0.0, config.fatigue_threshold, feet.energy)
	var penalty := (
		0.22 * stretched
		+ 0.19 * rushed
		+ 0.25 * late
		+ 0.14 * feet.recovery
		+ config.fatigue_penalty * tired
	)
	if auto_hit and result.kind == &"net":
		penalty += (
			config.net_run_penalty
			* smoothstep(
				config.human_speed * config.attack_speed_ratio,
				config.human_speed * config.net_run_ratio,
				feet.velocity.length()
			)
		)
	penalty += config.smash_plant_penalty * smoothstep(2.0, 6.5, feet.plant_speed)
	# Preparation improves precision on a balanced return. A late or
	# stretched rescue still carries its physical penalty.
	var boost := clampf(charge, 0, 1) * (1.0 - maxf(stretched, maxf(tired, rushed)))
	penalty *= 1.0 - 0.35 * boost
	# Defensive control applies only to late or stretched contacts.
	penalty *= lerpf(1.0, feet.stats.defense, maxf(late, stretched))
	# Judge jump preparation against the shuttle peak. The time spent
	# waiting for the scheduled takeoff is outside the player’s control.
	penalty += (
		config.queue_penalty
		* (config.jump_queue_ratio if result.kind == &"jump_smash" else 1.0)
		* smoothstep(
			config.queue_grace,
			config.queue_fade,
			feet.jump_error if result.kind == &"jump_smash" else feet.queue_age
		)
	)
	if feet.diving:
		penalty += config.fatigue_penalty
	result.quality = clampf(1.0 - penalty, 0.15, 1.0)
	if emergency:
		result.quality *= 1.0 - config.emergency_penalty
		penalty = 1.0 - result.quality
	result.backhand = offset.x * signf(point.z) * (-1 if feet.stats.left else 1) < -0.25
	var drift := clampf(feet.velocity.x / 6.0 + offset.x / config.reach, -1, 1)
	result.target_x += (
		config.max_placement_error * feet.stats.precision * (1.0 - result.quality) * drift
	)
	match result.kind:
		&"drop", &"fast_drop", &"net", &"block", &"slice":
			# A hurried soft shot sits up and travels deeper.
			penalty *= feet.stats.touch
			result.path.x += 0.65 * penalty
			if result.kind == &"net":
				result.path.x *= lerpf(1.0, feet.stats.touch, 0.5)
			result.path.y += 0.08 * penalty
		&"smash", &"half_smash", &"jump_smash", &"kill", &"drive":
			# Avoid stacking two speed bonuses on a jump smash.
			if result.kind != &"jump_smash":
				result.pace += config.charge_pace * boost
			result.pace += feet.stats.power * smoothstep(0.5, 1.0, result.quality)
			result.path.y *= (1.0 + 0.25 * penalty) / result.pace
		_:
			result.path.x -= 1.25 * penalty
	_vary_placement(result, variation, feet, config, depth_aim)
	if (auto_hit or feet.pickup) and result.kind == &"lift":
		# From close below the tape, trade depth for a steeper launch.
		# Limit the target in proportion to the available run per metre of rise.
		var rise := config.net_height + config.smash_margin - point.y
		if rise > 0.0:
			var safe_depth := absf(point.z) * config.lift.x / rise
			result.path.x = minf(result.path.x, maxf(config.net_shot.x, safe_depth))
	return result


static func _vary_placement(
	result: Result, variation: Vector2, feet: Footwork, config: Config, depth_aim: float
) -> void:
	var spread := config.touch_spread if config.is_soft(result.kind) else config.placement_spread
	# Aim near a line or extend the shot to trade margin for placement.
	var lane := smoothstep(0.0, config.aim_width, absf(result.target_x))
	var risk := maxf(lane, absf(depth_aim))
	spread *= lerpf(config.safe_spread_ratio, 1.0, risk)
	if feet.pickup or result.kind == &"block":
		spread *= config.rescue_spread_ratio
	elif config.is_attack(result.kind):
		spread *= config.attack_spread_ratio * result.pace
	var error := variation * spread * feet.stats.precision * (1.0 - result.quality)
	result.target_x += error.x
	# Keep depth on the opponent's side but never snap a miss back inside.
	result.path.x = maxf(config.cork_radius, result.path.x + error.y)
