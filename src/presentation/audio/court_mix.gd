extends Resource

## Each list contains WAV basenames in assets/audio, in playback order.
@export var samples: Dictionary[StringName, PackedStringArray] = {}
@export var peak: float
@export var pan_gain: float
@export var far_gain: float
@export var pan_threshold: float
@export var far_distance: float
@export var crowd_width: float
@export var gain_variation: Vector2
@export var pitch_variation: Vector2
@export var floor_gain: float
@export var net_gain: float
@export var net_pitch: float
@export var ui_gain: float
@export var applause_gain: Vector2
@export var applause_strokes: Vector2
@export var game_gain: float
@export var match_gain: float
@export var crowd_pitch: Vector2
@export var stride_m: float
@export var sprint_mps: float
@export var squeak_mps: Vector2
@export var cheer_strokes: int
@export var step_gain: float
@export var sprint_gain: float
@export var step_pitch: Vector2
@export var floor_pitch: float
@export var ui_pitch: float
@export var net_lunge_gain: Vector2
