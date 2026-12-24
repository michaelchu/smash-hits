extends RefCounted

const Dual := preload("res://src/controllers/two_keyboards.gd")
const Lobby := preload("res://src/app/lobby.gd")
const Court := preload("res://src/app/match_controller.gd")
const Options := preload("res://src/app/options.gd")
const Menu := preload("res://src/ui/menu.gd")


static func close(court: Court) -> void:
	if court.dual:
		court.dual.close()
		court.dual = null


static func show(court: Court, lobby: Lobby, on_title: bool) -> void:
	var menu := lobby.menu
	var message := "Press Space on the first keyboard to join."
	menu.paired_count = -1
	var details := PackedStringArray()
	var rows: Array[Menu.Entry] = [Menu.Entry.new(&"back", "Back" if on_title else "Leave match")]
	match court.dual.state:
		Dual.State.PLAYER_1:
			menu.paired_count = 0
		Dual.State.PLAYER_2:
			menu.paired_count = 1
			message = "Now press Space on the other keyboard."
		Dual.State.READY:
			menu.paired_count = 2
			message = "Both keyboards are ready. Press Enter or click below."
			rows.push_front(
				Menu.Entry.new(
					&"start_local" if on_title else &"resume",
					"Start match" if on_title else "Resume match"
				)
			)
			rows.insert(1, Menu.Entry.new(&"pair_keys", "Pair again"))
		Dual.State.PERMISSION:
			message = "Allow Input Monitoring, then try again."
			details.append("System Settings → Privacy & Security")
			details.append("Reopen the game if macOS asks.")
		Dual.State.LOST:
			message = "Reconnect both keyboards and try again."
		Dual.State.MISSING:
			message = "Keyboard helper missing. Rebuild the Mac app."
	if court.dual.state in [Dual.State.PERMISSION, Dual.State.LOST, Dual.State.MISSING]:
		rows.push_front(Menu.Entry.new(&"pair_keys", "Try again"))
	menu.pair_labels.clear()
	for device in 2:
		var player := device ^ int(lobby.swapped)
		var name := Options.Selection.Roster.player(lobby.local_profiles[player]).title
		var position := "Near" if player == 0 or menu.partners else "Far"
		menu.pair_labels.append("Player %d   /   %s   /   %s" % [player + 1, name, position])
	menu.show_page(&"pairing", "Two keyboards", message, rows, details)


static func open(court: Court) -> void:
	close(court)
	court.dual = Dual.new()
	court.dual.open()


static func changed(court: Court, menu: Menu) -> bool:
	var keys := court.dual
	var previous := keys.state
	keys.poll()
	if menu.visible or court.replay.active:
		keys.clear()
	return keys.state != previous
