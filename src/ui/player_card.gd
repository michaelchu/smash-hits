extends RefCounted

const Selection := preload("res://src/players/selection.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Menu := preload("res://src/ui/menu.gd")


static func show(menu: Menu, id: int, focus: int) -> void:
	var athlete := Selection.Roster.player(id)
	var rows: Array[Menu.Entry] = []
	rows.append(Menu.Entry.new(&"athlete", "Player", athlete.title, athlete.summary, true))
	rows.append(Menu.Entry.new(&"confirm_players", "Save player"))
	var note := "Default handling     /     Full rest between rallies"
	if id:
		note = (
			"%s     /     %s     /     %s"
			% [
				athlete.country,
				Tactics.STYLES[athlete.style],
				"Left-handed" if athlete.left else "Right-handed"
			]
		)
	menu.athlete_id = id
	menu.show_page(&"players", athlete.title, note, rows, PackedStringArray(), focus)
