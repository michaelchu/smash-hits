extends RefCounted

const Selection := preload("res://src/players/selection.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const Menu := preload("res://src/ui/menu.gd")


static func show(menu: Menu, selection: Selection, focus: int) -> void:
	var id := selection.draft[selection.slot]
	var athlete := Selection.Roster.player(id)
	var rows: Array[Menu.Entry] = []
	if selection.draft.size() > 1:
		rows.append(
			Menu.Entry.new(
				&"slot", "Position", selection.role(), "Choose whose profile to edit.", true
			)
		)
	rows.append(Menu.Entry.new(&"athlete", "Player", athlete.title, athlete.summary, true))
	rows.append(Menu.Entry.new(&"confirm_players", "Save lineup"))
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
	menu.team = selection.draft
	menu.slot = selection.slot
	menu.blue_first = selection.key == &"mixed_woman"
	menu.show_page(&"players", athlete.title, note, rows, PackedStringArray(), focus)
