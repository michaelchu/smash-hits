extends RefCounted

## Clip a free-flight segment at the first surface. The caller can still
## intercept it with a racket before committing the surface response.
enum Surface { NONE, FLOOR, NET_PLANE }

const Flight := preload("res://src/simulation/flight.gd")

var end := Flight.State.new()
var surface := Surface.NONE
var _flight: Flight


func _init(flight: Flight) -> void:
	_flight = flight


func trace(origin: Vector3, velocity: Vector3, seconds: float) -> float:
	surface = Surface.NONE
	end.reset(origin, velocity)
	_flight.advance(end, seconds)
	if not _crossed(origin):
		return seconds

	# Z is monotone until contact. From above the ground there is at most
	# one downward floor crossing. Bisect the earlier event, even if a
	# fast shot crosses both planes during this interval.
	var lo := 0.0
	var hi := seconds
	for i in 17:
		var middle := (lo + hi) * 0.5
		end.reset(origin, velocity)
		_flight.advance(end, middle)
		if _crossed(origin):
			hi = middle
		else:
			lo = middle
	end.reset(origin, velocity)
	_flight.advance(end, hi)
	if end.position.y <= 0.0:
		surface = Surface.FLOOR
		end.position.y = 0.0
	else:
		surface = Surface.NET_PLANE
		end.position.z = 0.0
	return hi


func _crossed(origin: Vector3) -> bool:
	# Leaving the net plane after a clean crossing or a clip is not a new hit.
	return end.position.y <= 0.0 or (origin.z != 0.0 and origin.z * end.position.z <= 0.0)


func clearance() -> float:
	var gap := end.position.y - _flight.config.tape_height(end.position.x)
	# Godot stores Vector3 components at single precision.
	if absf(gap) < 0.000001:
		return 0.0
	if absf(gap - _flight.config.cork_radius) < 0.000001:
		return _flight.config.cork_radius
	return gap


func deflect() -> Vector3:
	# A grazing shot keeps moving forward. Suppress the downward component
	# in proportion to the overlap with the cord and dissipate energy.
	var config := _flight.config
	var grazing := clampf(clearance() / config.cork_radius, 0.0, 1.0)
	var v := end.velocity * lerpf(config.tape_retention, 1.0, grazing)
	if v.y < 0.0:
		v.y *= grazing
	return v


## Step a read-only forecast through a net crossing, including a tape clip.
## The free flight ends at a net fault or the floor, before any later sample.
func forecast(origin: Vector3, velocity: Vector3, seconds: float) -> bool:
	var elapsed := trace(origin, velocity, seconds)
	if surface == Surface.NET_PLANE:
		var config := _flight.config
		if absf(end.position.x) <= config.doubles_half_width + config.cork_radius:
			if clearance() < 0.0:
				return false
			if clearance() < config.cork_radius:
				end.velocity = deflect()
		trace(end.position, end.velocity, seconds - elapsed)
	return surface != Surface.FLOOR
