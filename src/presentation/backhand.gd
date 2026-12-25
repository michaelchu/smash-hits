extends Resource
## Offset from contact in metres, with X positive toward the racket side.
@export var finish_offset_m: Dictionary[StringName, Vector3]
@export var arc_depth_m: Dictionary[StringName, float]
@export var rotation_rad: Dictionary[StringName, float]
@export var grip_pressure: Dictionary[StringName, float]
@export var turn_duration_s: Dictionary[StringName, float]
@export var drive_elbow: Vector3
@export var drive_grip: Vector3
@export var drive_balance_m: Vector3
@export var drive_turn_rad: float
@export var drive_depth_m: float
@export var block_speed_mps: Vector2
@export var block_elbow: Vector3
@export var compact_reach: Vector2
@export var block_height_m: Vector2
