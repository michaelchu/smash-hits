extends Resource

const RATE := 120
const INTERVAL := 1.0 / RATE

@export_group("Court (metres)")
@export var half_width := 2.59
@export var doubles_half_width := 3.05
@export var half_length := 6.7
@export var net_height := 1.524
@export var net_rise := 0.026
@export var short_service := 1.98
@export var long_service := 5.94

@export_group("Flight")
## Characteristic distance in metres for quadratic drag in still air.
@export_range(3.5, 6.0, 0.01) var aerodynamic_length := 4.6
@export_range(1.0, 20.0, 0.01) var gravity := 9.81
@export_range(20.0, 120.0, 0.1) var max_launch_speed := 90.0
## Cork radius used for glancing contact with the top of the tape.
@export_range(0.005, 0.03, 0.0005) var cork_radius := 0.013
@export_range(0.0, 1.0) var tape_retention := 0.35
## Residual motion after an unplayable net strike.
@export_range(0.0, 1.0) var net_retention := 0.05
@export_range(0.0, 5.0) var max_rebound_speed := 1.2

@export_group("Dead shuttle")
@export_range(0.0, 0.6) var floor_restitution := 0.18
@export_range(0.0, 1.0) var floor_retention := 0.38
@export var max_bounce_speed := 1.5
@export var min_bounce_speed := 0.24
@export var max_skid_speed := 2.2
@export_range(0.1, 20.0) var skid_braking := 5.5
## Skirt tilt from upright in radians, angular speed per m/s and rad/s².
@export var skirt_rest_angle := 1.31
@export var skirt_spin_gain := 1.5
@export var skirt_acceleration := 95.0
@export var min_rock_speed := 0.65

@export_group("Players")
@export var human_speed := 5.6
@export var cpu_speed := 3.8
@export var reach := 1.35
@export var return_radius := 0.7425
@export var queue_grace := 0.15
@export var queue_fade := 0.65
@export var emergency_penalty := 0.40
@export var queue_penalty := 0.32
@export var min_contact := 0.25
@export var max_contact := 2.65
@export var hip_height := 0.95
@export var swing_span := 1.72
@export var smash_height := 1.95
@export var kill_height := 1.70
@export var kill_depth := 0.60
@export var kill_margin := 0.055
@export var kill_late_drop := 0.115
@export var kill_min_depth := 0.85
@export var kill_min_time := 0.13
@export var aim_width := 2.25
@export var doubles_aim_width := 2.78
@export var teammate_spacing := 0.65
@export var start_depth := 4.1
@export var serve_offset := Vector3(0.48, 1.03, -0.32)
@export var low_serve_offset := Vector3(-0.245, 1.03, -0.46)
@export var service_windup := Vector2(0.4, 0.15)
@export var service_stance := 0.68

@export_group("Footwork")
@export var acceleration := 32.0
@export var braking := 43.0
@export var fine_speed_ratio := 0.35
@export var auto_sprint_threshold := 0.7
@export var sprint_ratio := 1.27
@export var sprint_acceleration_ratio := 1.20
@export var cpu_sprint_ratio := 1.18
@export var backpedal_ratio := 0.93
@export var straight_retreat_ratio := 0.79
@export var recovery_ratio := 0.24
@export var stroke_recovery := 0.08
## Duration of a pressed stroke in seconds. A lunge carries it through the step.
@export var swing_window := 0.125
@export var hit_window := 0.175
@export var overhead_window := 0.15
@export var drop_window := 0.25
@export var pickup_window := 0.4
@export var forward_pickup_window := 0.6
@export var pickup_min_height := 0.10
@export var pickup_zone := 3.5
@export var pickup_tap := 0.14
@export var pickup_speed := 7.4
@export var pickup_acceleration := 62.0
@export var pickup_lunge_distance := 1.15
@export var pickup_lunge_time := 0.24
@export var rescue_window := 0.275
@export var defense_window := 0.235
@export var defense_rescue_window := 0.31
@export var defense_early_press := 0.2
@export var defense_lunge_distance := 0.22
@export var defense_lunge_time := 0.035
@export var block := Vector2(1.85, 1.32)
@export var block_height_gain := 0.19
@export var defense_aim_ratio := 0.84
## Short presses keep the ordinary Hit and its lunge. Longer holds
## prepare a planted return, with time measured in simulation seconds.
@export var charge_threshold := 0.09
@export var charge_duration := 0.45
@export var charge_window := 0.23
## Holding touch Hit this long asks for a smash. A shorter tap never does.
@export var touch_smash_hold := 0.2
## Stick travel that turns a carried running direction into an aim.
@export var touch_steer_change := 0.5
@export_range(0.0, 0.15) var charge_pace := 0.08
@export var swing_cooldown := 0.16
@export var side_runoff := 0.35
@export var back_runoff := 0.60
@export var net_standoff := 0.40
@export var dive_distance := 0.75
@export var dive_height := 1.10
@export var dive_duration := 0.27
@export var dive_speed := 8.5
@export var dive_cost := 0.20
@export var dive_recovery := 0.95
@export var lunge_height := 1.75
@export var lunge_distance := 0.65
@export var lunge_duration := 0.16
@export var lunge_speed := 6.4
@export var lunge_acceleration := 50.0
@export var lunge_recovery := 0.26

@export_group("Jump and conditioning")
@export var jump_height := 0.45
@export var jump_tolerance := 0.085
@export var jump_queue_ratio := 0.4
@export var smash_plant_penalty := 0.10
@export var landing_recovery := 0.19
@export var run_drain := 0.085
@export var smash_cost := 0.085
@export var drive_cost := 0.045
@export var fatigue_recovery := 0.65
@export var fatigue_penalty := 0.45
@export var sprint_drain := 0.145
@export var idle_recharge := 0.05
@export var jump_cost := 0.16
@export var lunge_cost := 0.08
@export_range(0.01, 1.0) var pace_fade_start := 0.65
@export_range(0.1, 1.0) var exhausted_pace := 0.77
@export var fatigue_threshold := 0.38

@export_group("Contact")
@export var attack_reach_ratio := 0.65
@export var net_touch_height := 0.82
@export var net_setup_height := 0.72
@export var net_technique_height := 0.60
@export var net_counter_height := 1.48
@export var net_touch_reach := 0.82
@export var net_setup_reach := 0.92
@export var net_guard_depth := 1.35
@export var net_support_depth := 3.25
@export var net_run_ratio := 1.35
@export var net_run_reach := 0.94
@export var net_run_energy := 0.16
@export var net_run_recovery := 0.35
@export var net_run_penalty := 0.12
@export var auto_read_time := 0.25
@export var auto_open_gap := 0.85
@export var auto_lane := 1.55
@export var auto_deep := 4.65
@export var auto_half_depth := 5.2
@export var auto_rush_speed := 1.6
@export var auto_kill_margin := 0.025
@export var putaway_depth := 3.5
@export var putaway_reach_ratio := 0.85
@export var putaway_height := Vector2(2.06, 2.30)
@export var attack_speed_ratio := 0.8
@export var drive_height := 1.15
@export var slice_height := 1.8
@export var lift_height := 1.55
@export var net_play_depth := 2.0
@export var max_placement_error := 1.2
## Lateral and longitudinal dispersion in metres at full loss of control.
@export var placement_spread := Vector2(1.85, 3.6)
@export var touch_spread := Vector2(1.4, 1.1)
@export var chemistry_error_range := 0.08
@export var doubles_error_ratio := 0.62
@export var safe_spread_ratio := 0.38
@export var rescue_spread_ratio := 0.32
@export var attack_spread_ratio := 1.12
@export var cpu_mishit_threshold := Vector3(0.64, 0.71, 0.79)
@export var cpu_mishit_loss := 0.65
@export var cpu_spread_ratio := Vector3(1.06, 1.0, 0.94)

## Each pair is depth (m) and time (s). Drops use a floor-level reference
## duration and smashes specify maximum depth and duration.
@export_group("Shot profiles")
@export var serve := Vector2(5.6, 1.85)
@export var short_serve := Vector2(2.25, 1.0)
@export var serve_x := 0.9
## Maximum depth adjustment for high and short serves, in metres.
@export var serve_depth_adjustment := Vector2(0.85, 0.65)
@export var serve_line_margin := 0.10
@export var flick_serve := Vector2(6.25, 1.22)
@export var aim_move_grace := 0.18
@export var clear := Vector2(6.25, 2.05)
@export var drop := Vector2(1.65, 1.25)
@export var smash := Vector2(5.9, 0.62)
@export var lift := Vector2(5.95, 2.12)
@export var drive := Vector2(5.65, 0.80)
@export var net_shot := Vector2(1.12, 1.24)
@export var slice := Vector2(1.47, 1.32)

@export_group("Directional placement")
@export var high_clear := Vector2(6.45, 2.25)
@export var stop_drop := Vector2(1.2, 1.38)
## Depth and time adjustments for a deeper shot. Reverse for a shorter shot.
@export var lift_adjustment := Vector2(0.35, 0.12)
@export var drive_adjustment := Vector2(0.55, -0.025)
@export var net_adjustment := Vector2(0.22, 0.025)
@export var smash_depth_adjustment := 0.55

@export_group("Drop timing")
@export_range(0.1, 6.7) var drop_reference_depth := 5.5
@export var drop_height_gain := Vector2(0.1, 0.375)
@export var min_drop_time := 0.48

@export_group("Smash placement")
## Peak bonus scales with contact quality and height through the top of the jump.
@export_range(0.0, 0.5) var jump_smash_speed_gain := 0.16
@export_range(0.0, 0.2, 0.001, "radians_as_degrees") var jump_smash_angle := 0.05236
@export_range(0.5, 0.99) var jump_smash_start := 0.8
@export var smash_margin := 0.105
@export var min_smash_depth := 1.65
@export var min_smash_time := 0.20

@export_group("Singles tactics")
@export var attack_clear := Vector2(6.20, 1.40)
@export var fast_drop := Vector2(2.4, 1.10)
@export_range(0.5, 1.0) var half_smash_pace := 0.72
@export var half_smash_height := 2.2
@export var singles_awareness := Vector3(0.54, 0.65, 0.76)
@export var singles_learning := Vector3(0.0, 0.55, 0.85)
@export var singles_variation := Vector3(0.30, 0.23, 0.18)
@export var cpu_jump_chance := Vector3(0.08, 0.12, 0.17)
@export var singles_recovery_shift := 0.85
@export var cpu_jump_reserve := 0.35

@export_group("Doubles tactics")
@export var doubles_serve_delay := 1.25
@export var doubles_call_duration := 1.2
## Components correspond to Easy, Normal and Hard.
@export var doubles_shift := Vector3(0.66, 0.7, 0.80)
@export var doubles_defense_time := Vector3(0.465, 0.455, 0.445)
@export var doubles_transition := Vector3(0.215, 0.20, 0.17)
@export var high_serve_hold := 0.5
@export var flick_share := Vector2(0.14, 0.8)
@export var flick_weights := Vector3(0.3, 0.35, 0.18)
@export var serve_memory_weight := 0.45
@export var doubles_short_serve := Vector3(0.75, 0.8, 0.85)
@export var doubles_awareness := Vector3(0.65, 0.70, 0.82)
## Shot multipliers for clear, drop, smash and drive, respectively.
@export var doubles_shot_bias := Vector4(0.4, 0.9, 1.8, 1.65)
@export var doubles_rotation_gap := 0.65
@export var doubles_channel_shift := 1.0

@export_group("Opponent")
## Each triplet is Easy, Normal, Hard. Reaction and replanning use seconds.
@export var cpu_smash_reaction_ratio := Vector3(0.75, 0.75, 0.6)
@export var cpu_smash_preparation_ratio := 0.62
@export var cpu_reaction := Vector3(0.245, 0.22, 0.195)
@export var cpu_replan := Vector3(0.125, 0.105, 0.092)
## Interception error in metres and aim error as a fraction of shot width.
@export var cpu_line_error := Vector3(0.23, 0.18, 0.14)
@export var cpu_read_error := Vector3(0.44, 0.36, 0.30)
@export var cpu_aim_error := Vector3(0.19, 0.15, 0.12)

@export_group("Player ratings")
## Top speed, agility and jump height at the rating extremes.
@export var movement_range := Vector3(0.10, 0.15, 0.15)
## Attack pace, aim error, defensive penalty and soft-shot error.
@export var skill_range := Vector4(0.12, 0.30, 0.15, 0.25)
@export var conditioning_range := 0.25
@export var endurance_cost := 0.05
@export var point_rest := 0.035
@export var game_rest := 0.22
@export var endurance_floor := 0.55
@export var attack_cap := 1.22

@export_group("Training")
@export var practice_dive_origin := Vector3(2.4, 2.65, -4)
@export var practice_dive_depth := 4.9
@export var practice_dive_feed := Vector2(5.9, 0.6)
@export var practice_dive_window := Vector2(0.18, 0.33)
@export var practice_radius := 0.70
@export var practice_feed_offset := 0.6
@export var practice_clean_quality := 0.88
@export var practice_meter_approach := 2.0
@export var practice_meter_late := 0.35
@export var practice_lead := 0.25
@export var practice_smash_height := 2.25


func in_kill_zone(z: float) -> bool:
	# Allow for single-precision Vector3 coordinates at the boundary.
	return absf(z) <= kill_depth + 0.000001


func attack_height(z: float) -> float:
	return kill_height if in_kill_zone(z) else smash_height


func is_soft(incoming: StringName, low_forecourt := false) -> bool:
	if low_forecourt and not is_attack(incoming):
		return true
	return incoming in [&"fast_drop", &"drop", &"net", &"slice", &"block"]


func is_attack(incoming: StringName) -> bool:
	return incoming == &"drive" or is_smash(incoming)


func is_smash(incoming: StringName) -> bool:
	return incoming in [&"smash", &"half_smash", &"jump_smash", &"kill"]


func tape_height(x: float) -> float:
	var fraction := clampf(x / doubles_half_width, -1.0, 1.0)
	return net_height + net_rise * fraction * fraction
