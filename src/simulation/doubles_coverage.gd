extends RefCounted

## Choose a teammate from the visible flight. The match still resolves the
## actual swing and reach and may give a legal human interception priority.
const Shots := preload("res://src/simulation/shots.gd")
const Seats := preload("res://src/simulation/seats.gd")
const Config := preload("res://src/simulation/config.gd")
const Footwork := preload("res://src/simulation/footwork.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const FORECAST_STEP := 1.0 / 30.0

var forecast := Vector3.ZERO
var _reaction := Vector2.ZERO
var _flight: Flight
var _path := Flight.State.new()
var _config: Config


func _init(config: Config, level := 1, near_level := 1) -> void:
	_reaction = Vector2(config.cpu_reaction[near_level], config.cpu_reaction[clampi(level, 0, 2)])
	_config = config
	_flight = Flight.new(config)


## A flat reply can be cut off before its apex. Let steep lifts through.
static func early_window(point: Vector3, velocity: Vector3, config: Config) -> bool:
	return point.y >= config.net_height and velocity.y <= absf(velocity.z) * 0.45


## Prefer the first playable interception. Compare both athletes at the same
## instant. A formation role only breaks close calls, never a clear miss.
func chaser(
	team: int,
	players: Array[Footwork],
	bird: Vector3,
	velocity: Vector3,
	preferred := -1,
	designated := -1
) -> int:
	var side := 1 if team == 0 else -1
	var best_gap := INF
	var owner := team
	_path.reset(bird, velocity)
	for sample in ceili(Flight.MAX_SHOT_SECONDS / FORECAST_STEP):
		var point := _path.position
		var falling := _path.velocity.y <= 0.0
		if falling and point.y < _config.min_contact:
			break
		if (
			point.z * side >= Movement.NET_GAP
			and (falling or early_window(point, _path.velocity, _config))
		):
			var time := sample * FORECAST_STEP
			for id in range(team, team + 3, 2):
				if designated >= 0 and id != designated:
					continue
				var feet := players[id]
				var height := point.y - feet.height_after(time)
				if height < _config.min_contact or height > _config.max_contact:
					continue
				var span := sqrt(
					maxf(0.0, _config.swing_span ** 2 - (height - _config.hip_height) ** 2)
				)
				var distance := Vector3(point.x, 0, point.z) - feet.position
				var travel := _travel(id, feet, distance, time)
				var gap := distance.length() - minf(_config.reach, span) - travel
				# Once both can reach it, avoid crossing a partner for a
				# marginal advantage in straight-line distance.
				if gap <= 0.0 and best_gap <= 0.0:
					var tie := _config.doubles_rotation_gap * 0.5
					var delta := (
						distance.length()
						- players[owner].position.distance_to(point.slide(Vector3.UP))
					)
					if absf(delta) <= tie and preferred >= 0:
						delta = -1.0 if id == preferred else 1.0
					if delta >= 0.0:
						continue
				elif gap >= best_gap:
					continue
				owner = id
				best_gap = gap
				forecast = point
			if best_gap <= 0.0:
				break
		_flight.advance(_path, FORECAST_STEP)
	if best_gap == INF:
		forecast = _path.position
		owner = (
			team
			if (
				players[team].position.distance_to(forecast)
				<= players[team + 2].position.distance_to(forecast)
			)
			else team + 2
		)
	return designated if designated >= 0 else owner


func _travel(id: int, feet: Footwork, offset: Vector3, time: float) -> float:
	var motion := feet.velocity.dot(offset.normalized())
	if feet.airborne() and feet.height_after(time) > 0.0:
		return motion * time
	var delay := minf(time, _reaction[Seats.team_of(id)])
	var motion_config := feet.stats.motion
	var speed := feet.run_speed * feet.sprint_limit
	var acceleration := feet.sprint_acceleration
	speed *= lerpf(1.0, _config.recovery_ratio, feet.recovery)
	var run := time - delay
	var ramp := clampf((speed - motion) / maxf(0.01, acceleration), 0.0, run)
	var coast := minf(delay, absf(motion) / maxf(0.01, motion_config.braking))
	return motion * coast + motion * ramp + 0.5 * acceleration * ramp * ramp + speed * (run - ramp)


## A visible swing only claims a non-serve if its queued window can
## actually meet the shuttle. The match still resolves the exact contact.
func can_intercept(feet: Footwork, bird: Vector3, velocity: Vector3) -> bool:
	_path.reset(bird, velocity)
	var step := Config.INTERVAL
	var time := 0.0
	while time < Flight.MAX_SHOT_SECONDS and _path.position.y > 0 and feet.swing_active_at(time):
		var relative := _path.position - Vector3.UP * feet.height_after(time)
		if (
			relative.y >= Shots.contact_minimum(feet.swing, feet, _config, relative.z)
			and Movement.reachable(feet.position + feet.velocity * time, relative, _config)
		):
			forecast = _path.position
			return true
		_flight.advance(_path, step)
		time += step
	return false


## Pass to one side on a head-on approach. Start the sidestep before
## braking, since the other player may be a human sprinting straight ahead.
func steer(id: int, own: Vector3, partner: Vector3, desired_direction: Vector2) -> Vector2:
	var desired := desired_direction.limit_length()
	var offset := Vector2(own.x - partner.x, own.z - partner.z)
	var gap := offset.length()
	if gap >= 2.0 * _config.reach:
		return desired
	var away := offset.normalized()
	if gap == 0.0:
		away = Vector2.RIGHT if id < 2 else Vector2.LEFT
	var tangent := away.orthogonal()
	if desired.dot(tangent) < 0.0:
		tangent = -tangent
	# Check room at the other player's shoulder. Using our own changing
	# position here could reverse the sidestep halfway through the pass.
	var step := Vector2(partner.x, partner.z) + tangent * _config.lunge_distance
	var depth := step.y if Seats.team_of(id) == 0 else -step.y
	if (
		absf(step.x) > _config.doubles_half_width + _config.side_runoff
		or depth < _config.net_standoff
		or depth > _config.half_length + _config.back_runoff
	):
		tangent = -tangent
	var bypass := 1.0 - smoothstep(_config.reach, 2.0 * _config.reach, gap)
	var close := 1.0 - smoothstep(_config.reach * 0.5, _config.reach, gap)
	var separate := 1.0 - smoothstep(0.0, _config.reach * 0.75, gap)
	var inward := maxf(0.0, -desired.dot(away))
	desired += tangent * (bypass * inward)
	return (desired + away * (separate + inward * close)).limit_length()
