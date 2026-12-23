extends RefCounted

const Config := preload("res://src/simulation/config.gd")
const Roster := preload("res://src/players/roster.gd")
const STAT := Roster.Profile.Stat

var id := 0
var choice := 0
var motion: Config
var power := 0.0
var precision := 1.0
var touch := 1.0
var defense := 1.0
var bias := Vector4.ONE
var recovery := 1.0
var left := false


func _init(base: Config, selected: int, seat := 0) -> void:
	choice = selected
	var index := Roster.identity(choice)
	left = Roster.left(choice, seat)
	motion = base
	if index == Roster.CLASSIC:
		return
	id = index
	var athlete := Roster.player(id)
	motion = base.duplicate()
	var speed := 1.0 + base.movement_range.x * athlete.scale_for(STAT.SPEED)
	var agility := 1.0 + base.movement_range.y * athlete.scale_for(STAT.AGILITY)
	var stamina := base.conditioning_range * athlete.scale_for(STAT.STAMINA)
	motion.human_speed *= speed
	motion.cpu_speed *= speed
	motion.acceleration *= agility
	motion.braking *= agility
	motion.stroke_recovery /= agility
	motion.landing_recovery /= agility
	motion.jump_height *= 1.0 + base.movement_range.z * athlete.scale_for(STAT.JUMP)
	motion.sprint_drain *= 1.0 - stamina
	motion.run_drain *= 1.0 - stamina
	motion.smash_cost *= 1.0 - stamina
	motion.drive_cost *= 1.0 - stamina
	motion.jump_cost *= 1.0 - stamina
	motion.lunge_cost *= 1.0 - stamina
	recovery += stamina
	motion.idle_recharge *= recovery
	power = base.skill_range.x * athlete.scale_for(STAT.POWER)
	precision -= base.skill_range.y * athlete.scale_for(STAT.ACCURACY)
	defense -= base.skill_range.z * athlete.scale_for(STAT.DEFENSE)
	touch -= base.skill_range.w * athlete.scale_for(STAT.NET)
	motion.lunge_recovery *= defense / agility
	bias = Vector4(2.0 - defense, 2.0 - touch, 1.0 + power, speed)
