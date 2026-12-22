extends RefCounted

## Convert a shot choice to target depth (metres) and airtime (seconds).
## These profile adjustments end at launch. Flight never steers to the target.
const Flight := preload("res://src/simulation/flight.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Config := preload("res://src/simulation/config.gd")


class Result:
	var kind: StringName
	var path: Vector2
	var target_x: float
	var quality: float
	var backhand: bool


static func drop(profile: Vector2, contact: Vector3, config: Config) -> Vector2:
	# Subtract more hang time per metre of contact height in the forecourt.
	var near := 1.0 - clampf(absf(contact.z) / config.drop_reference_depth, 0.0, 1.0)
	var gain := config.drop_height_gain
	var seconds_per_metre := lerpf(gain.x, gain.y, near * near)
	profile.y = maxf(config.min_drop_time, profile.y - contact.y * seconds_per_metre)
	return profile


static func smash(x: float, contact: Vector3, config: Config) -> Vector2:
	# A high forecourt contact can attack a steeper angle. Project the
	# line through the tape margin, bounded by the playable target depths.
	var profile := config.smash
	var height := config.net_height + config.smash_margin
	if contact.y > height:
		var depth := absf(contact.z) * height / (contact.y - height)
		profile.x = clampf(depth, config.min_smash_depth, profile.x)
	# Estimate flight time from the drag-only distance at full speed.
	# Very long shots can fall short once the launch speed is capped.
	var target := Vector3(x, 0.0, -signf(contact.z) * profile.x)
	var length := config.aerodynamic_length
	var seconds := (
		length * (exp(contact.distance_to(target) / length) - 1.0) / config.max_launch_speed
	)
	profile.y = clampf(seconds, config.min_smash_time, profile.y)
	return profile


## Only a high, clean contact close to the apex earns the full bonus.
## Preserve the shot's horizontal heading and apply all changes before flight.
static func jump_launch(
	point: Vector3, initial: Vector3, feet: Footwork, flight: Flight
) -> Vector3:
	var config := flight.config
	var peak := config.jump_height
	var timing := smoothstep(peak * config.jump_smash_start, peak, feet.jump_height)
	var bonus := timing * smoothstep(0.75, 1.0, feet.quality)
	if bonus <= 0.0 or point.z * initial.z >= 0.0:
		return initial
	var fast := initial * (1.0 + config.jump_smash_speed_gain * bonus)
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


static func _clears_tape(point: Vector3, initial: Vector3, flight: Flight) -> bool:
	var path := Flight.State.new()
	path.reset(point, initial)
	var config := flight.config
	var step := 1.0 / 60.0
	for tick in ceili(config.smash.y / step):
		var before := path.position
		flight.advance(path, step)
		if point.z * path.position.z <= 0.0:
			var cross := before.lerp(path.position, before.z / (before.z - path.position.z))
			return cross.y > config.tape_height(cross.x) + config.smash_margin * 0.5
		if path.position.y <= config.net_height:
			break
	return false


static func minimum(action: StringName, config: Config) -> float:
	match action:
		&"smash":
			return config.smash_height
		&"drive":
			return config.drive_height
		&"slice":
			return config.slice_height
	return config.min_contact


## Return a request, just like a manual button. Resolve variants (lift,
## kill, net, jump smash) only after checking the actual contact.
static func automatic(
	point: Vector3,
	body: Vector3,
	velocity: Vector3,
	jump: float,
	energy: float,
	recovery: float,
	config: Config
) -> StringName:
	var offset := Vector2(point.x - body.x, point.z - body.z)
	if (
		offset.length() > config.reach * config.attack_reach_ratio
		or velocity.length() > config.human_speed * config.attack_speed_ratio
		or recovery > 0.0
		or energy < config.fatigue_threshold
	):
		return &"clear"

	# Deeper smashes need a higher interception to get over the tape.
	var depth := absf(point.z)
	var overhead := lerpf(config.smash_height, config.max_contact, depth / config.half_length)
	if point.y >= maxf(overhead, config.smash_height + jump):
		return &"smash"
	if point.y >= maxf(config.drive_height + jump, config.lift_height):
		return &"drive"
	if (
		depth <= config.net_play_depth
		and depth >= config.net_standoff
		and point.y >= config.hip_height + jump
	):
		return &"drop"
	return &"clear"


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
		&"lift":
			return config.lift
		&"drop", &"slice":
			return drop(config.drop if kind == &"drop" else config.slice, point, config)
		&"net":
			var touch := config.net_shot
			touch.y -= 0.195 * point.y
			return touch
		&"drive":
			var flat := config.drive
			flat.y += 0.2 * (1.8 - point.y)
			return flat
		&"smash", &"jump_smash", &"kill":
			return smash(x, point, config)
	return config.clear


## Resolve once, at the actual contact. Errors follow momentum or reach
## direction, so the same input and contact always give the same placement.
static func resolve(
	action: StringName, x: float, point: Vector3, feet: Footwork, config: Config
) -> Result:
	var auto_hit := action == &"hit"
	if auto_hit:
		action = automatic(
			point,
			feet.position,
			feet.velocity,
			feet.jump_height,
			feet.energy,
			feet.recovery,
			config
		)
	var result := Result.new()
	result.kind = classify(action, point, feet.jump_height, config)
	result.target_x = x
	result.path = profile(result.kind, x, point, config)

	var offset := Vector2(point.x - feet.position.x, point.z - feet.position.z)
	var stretched := smoothstep(0.6, 1.0, offset.length() / config.reach)
	var rushed := smoothstep(2.0, 6.5, feet.velocity.length())
	var minimum_height := minimum(action, config) + feet.jump_height
	var late := 1.0 - smoothstep(minimum_height, minimum_height + 0.45, point.y)
	var tired := 1.0 - smoothstep(0.0, config.fatigue_threshold, feet.energy)
	var penalty := (
		0.22 * stretched + 0.19 * rushed + 0.25 * late + 0.14 * feet.recovery + 0.2 * tired
	)
	result.quality = clampf(1.0 - penalty, 0.15, 1.0)
	result.backhand = offset.x < -0.25
	var drift := clampf(feet.velocity.x / 6.0 + offset.x / config.reach, -1, 1)
	result.target_x += config.max_placement_error * (1.0 - result.quality) * drift
	match result.kind:
		&"drop", &"net", &"slice":
			# A hurried soft shot sits up and travels deeper.
			result.path.x += 0.65 * penalty
			result.path.y += 0.08 * penalty
		&"smash", &"jump_smash", &"kill", &"drive":
			result.path.y *= 1.0 + 0.25 * penalty
		_:
			result.path.x -= 1.25 * penalty
	if auto_hit and result.kind == &"lift":
		# From close below the tape, trade depth for a steeper launch.
		# Limit the target in proportion to the available run per metre of rise.
		var rise := config.net_height + config.smash_margin - point.y
		if rise > 0.0:
			var safe_depth := absf(point.z) * config.lift.x / rise
			result.path.x = minf(result.path.x, maxf(config.net_shot.x, safe_depth))
	return result
