extends RefCounted

## Convert a shot choice to target depth (metres) and airtime (seconds).
## These profile adjustments end at launch. Flight never steers to the target.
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


static func minimum(action: StringName, config: Config) -> float:
	match action:
		&"smash":
			return config.smash_height
		&"drive":
			return config.drive_height
		&"slice":
			return config.slice_height
	return config.min_contact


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
	return result
