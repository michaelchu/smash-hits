extends Resource

## Shared read-only mapping from resolved strokes to SoundBank cues.
@export var cues: Dictionary[StringName, StringName] = {}
@export var gain_scale: Dictionary[StringName, float] = {}
@export_range(1, 200) var full_power_mps: float = 82.0
@export var gain_range: Vector2
@export var pitch_range: Vector2


func power(speed_mps: float) -> float:
	return clampf(speed_mps / full_power_mps, 0.0, 1.0)


func gain(kind: StringName, strength: float) -> float:
	return lerpf(gain_range.x, gain_range.y, sqrt(strength)) * gain_scale.get(kind, 1.0)


func pitch(strength: float) -> float:
	return lerpf(pitch_range.x, pitch_range.y, strength)
