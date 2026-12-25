extends RefCounted

const Selection := preload("res://src/players/selection.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Menu := preload("res://src/ui/menu.gd")


static func show(menu: Menu, id: int, focus: int) -> void:
	var athlete := Selection.Roster.player(id)
	var rows: Array[Menu.Entry] = []
	rows.append(Menu.Entry.new(&"athlete", "Player", athlete.title, athlete.summary, true))
	rows.append(Menu.Entry.new(&"hand", "Racket hand", Selection.Roster.hand_name(id), "", true))
	rows.append(Menu.Entry.new(&"confirm_players", "Save player"))
	rows.append(Menu.Entry.new(&"back", "Cancel"))
	var note := "Default handling     /     Full rest between rallies"
	if Selection.Roster.identity(id):
		note = (
			"%s     /     %s     /     %s"
			% [athlete.country, Tactics.STYLES[athlete.style], Selection.Roster.hand_name(id)]
		)
	menu.athlete_id = id
	menu.show_page(&"players", athlete.title, note, rows, PackedStringArray(), focus)
