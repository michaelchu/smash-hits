extends Resource

## Read-only roster entry. Numeric IDs in Roster are stable across saves and peers.
enum Stat { SPEED, AGILITY, POWER, STAMINA, ACCURACY, DEFENSE, NET, JUMP }
const LABELS := ["Speed", "Agility", "Power", "Stamina", "Accuracy", "Defense", "Net play", "Jump"]

@export var title := "Default"
@export var association := ""
@export var age := 0
@export var potential := 0
@export var country := ""
@export var woman := false
@export var left := false
@export var style := 0
@export var summary := "Original handling and full energy each rally."
@export var ratings := PackedInt32Array([70, 70, 70, 70, 70, 70, 70, 70])
@export var hair := Color("282036")
@export var skin := Color("b96143")


func overall() -> int:
	var total := 0
	for value in ratings:
		total += value
	return roundi(float(total) / ratings.size())


func scale_for(stat: Stat) -> float:
	var delta := clampi(ratings[stat], 1, 100) - 70
	return delta / (30.0 if delta >= 0 else 69.0)


func front_score() -> int:
	return ratings[Stat.NET] + ratings[Stat.AGILITY] - ratings[Stat.POWER] - ratings[Stat.JUMP]
