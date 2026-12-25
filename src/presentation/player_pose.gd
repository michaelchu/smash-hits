extends RefCounted

const Footwork := preload("res://src/simulation/footwork.gd")

## World-space snapshot for one athlete. The view has no authority over hits.
var profile_id := 0
var hand_flags := 0
var classic_model := -1
var velocity := Vector3.ZERO
var lunging := false
var dive := 0.0
var lunge := Vector3.ZERO
var contact := Vector3.ZERO
var stroke: StringName = &""
var stroke_age := INF
var recovery := 0.0
var jump_height := 0.0
var jump_progress := 0.0
var takeoff_in := INF
var serving := false
var short_serve := false
var flick_serve := false
var preparation := 0.0
var energy := 1.0
var quality := 1.0
# Captured once after animation. Replay can then seek without restarting a
# stride, recalculating arm IK or blending from an unrelated frame.
var grip_pressure := -1.0
var bones: Array[Transform3D] = []


func sync(feet: Footwork, preparing_serve: bool) -> void:
	classic_model = -1
	profile_id = feet.stats.id
	hand_flags = feet.stats.choice ^ profile_id
	velocity = feet.velocity
	lunging = feet.lunging()
	lunge = feet.lunge
	dive = smoothstep(0.0, 0.72, lunge.length()) if feet.diving else 0.0
	contact = feet.contact
	stroke = feet.stroke
	stroke_age = feet.stroke_age
	recovery = feet.recovery
	jump_height = feet.jump_height
	jump_progress = feet.jump_progress
	takeoff_in = INF
	serving = preparing_serve
	short_serve = false
	flick_serve = false
	preparation = 0.0
	energy = feet.energy
	quality = feet.quality
