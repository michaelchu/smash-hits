extends RefCounted

## Choose a teammate once per incoming shot. The match still resolves the
## actual swing and reach and may give a legal human interception priority.
const Config := preload("res://src/simulation/config.gd")
const Flight := preload("res://src/simulation/flight.gd")
const Movement := preload("res://src/simulation/movement.gd")
const FORECAST_STEP := 1.0 / 30.0

var forecast := Vector3.ZERO
var _flight: Flight
var _path := Flight.State.new()
var _config: Config


func _init(config: Config) -> void:
	_config = config
	_flight = Flight.new(config)


## first and second are positions of players team and team + 2. On serves
## the caller must use the designated receiver instead of this forecast.
func chaser(
	team: int,
	first: Vector3,
	second: Vector3,
	bird: Vector3,
	velocity: Vector3,
	human_claim := false
) -> int:
	var side := 1 if team == 0 else -1
	var first_speed := _config.human_speed if team == 0 else _config.cpu_speed
	var best_gap := INF
	var owner := team
	_path.reset(bird, velocity)
	for sample in ceili(Flight.MAX_SHOT_SECONDS / FORECAST_STEP):
		var point := _path.position
		var falling := _path.velocity.y <= 0.0
		if falling and point.y < _config.min_contact:
			break
		if falling and point.z * side >= Movement.NET_GAP and point.y <= _config.max_contact:
			var time := sample * FORECAST_STEP
			var height := point.y - _config.hip_height
			var span := sqrt(maxf(0.0, _config.swing_span ** 2 - height ** 2))
			var reach := minf(_config.reach, span)
			var target := Vector3(point.x, 0.0, point.z)
			var a := first.distance_to(target)
			var b := second.distance_to(target)
			var gap_a := a - reach - _travel(first_speed, time)
			var gap_b := b - reach - _travel(_config.cpu_speed, time)
			if minf(gap_a, gap_b) < best_gap:
				best_gap = minf(gap_a, gap_b)
				forecast = point
				# When both can reach the same window, keep the nearer player
				# on the shuttle instead of sending one across the court.
				var both := gap_a <= 0.0 and gap_b <= 0.0
				var prefer_first := a <= b if both else gap_a <= gap_b
				owner = team if prefer_first else team + 2
			if best_gap <= 0.0:
				break
		_flight.advance(_path, FORECAST_STEP)
	# A shot into the net can have no playable window on the receiving side.
	if best_gap == INF:
		forecast = _path.position
		owner = team if first.distance_to(forecast) <= second.distance_to(forecast) else team + 2
	return 0 if human_claim and team == 0 else owner


func _travel(speed: float, time: float) -> float:
	var acceleration := maxf(0.0, _config.acceleration)
	if acceleration == 0.0:
		return 0.0
	var top_speed := speed * _config.sprint_ratio
	var ramp := minf(time, top_speed / acceleration)
	return 0.5 * acceleration * ramp * ramp + top_speed * (time - ramp)


## Recover side by side against an attack. When pressing, the forward
## player guards the net and the other covers the rear court.
func cover(id: int, own: Vector3, partner: Vector3, attacking: bool) -> Vector3:
	var side := 1 if id % 2 == 0 else -1
	var wing := signf(own.x - partner.x)
	if wing == 0.0:
		wing = side if id < 2 else -side
	var width := _config.doubles_half_width * 0.5
	var depth := (_config.short_service + _config.long_service) * 0.5
	if attacking:
		var front := absf(own.z) < absf(partner.z) or (own.z == partner.z and id < 2)
		width = _config.service_stance
		depth = (
			_config.short_service if front else (_config.start_depth + _config.long_service) * 0.5
		)
	return Vector3(wing * width, 0.0, side * depth)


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
	var depth := step.y if id % 2 == 0 else -step.y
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
