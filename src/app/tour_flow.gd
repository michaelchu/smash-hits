extends RefCounted

signal launch(game: Simulation)
signal show_tour
signal result_checked

const Simulation := preload("res://src/simulation/match.gd")
const Options := preload("res://src/app/options.gd")
const Menu := preload("res://src/ui/menu.gd")
const Tour := preload("res://src/progression/tour.gd")

var career: Tour
var fixture: Tour.Fixture
var saved := false
var menu: Menu
var _save_error := OK


func _init(overlay: Menu) -> void:
	menu = overlay


func choose(id: StringName, career_path: String, options: Options, winner: int) -> void:
	match id:
		&"tour":
			career = Tour.new(27, career_path)
			_save_error = career.restore() if not career_path.is_empty() else OK
			if _save_error not in [OK, ERR_FILE_NOT_FOUND]:
				_problem("The existing season could not be read.", &"tour")
				return
			if career.can_choose:
				career.select_player(options.lineup(&"tour")[0])
			show_tour.emit()
		&"fixture":
			fixture = career.next_match()
			if fixture:
				saved = false
				launch.emit(
					Simulation.new(
						fixture.seed_value,
						null,
						fixture.mode,
						fixture.difficulty,
						fixture.style,
						Simulation.Kind.SINGLES,
						Simulation.Lineup.Pair.OPEN,
						PackedInt32Array([career.athlete, fixture.athlete_id])
					)
				)
		&"season":
			_save_error = career.next_season()
			if _save_error != OK:
				_problem("Unable to save a new season.", &"season")
				return
			show_tour.emit()
		&"standings":
			menu.show_page(
				id,
				"Standings",
				"Season %d" % career.season,
				[Menu.Entry.new(&"back", "Back")],
				career.standings()
			)
		&"bracket":
			menu.show_page(
				id,
				"Draw",
				career.event_name,
				[Menu.Entry.new(&"back", "Back")],
				career.bracket_lines()
			)
		&"retry":
			finish(winner)
			result_checked.emit()


func finish(winner: int) -> void:
	if not saved and fixture:
		_save_error = career.record_result(fixture.seed_value, winner)
		saved = _save_error == OK


func save_problem() -> void:
	_problem("The result could not be saved.", &"retry")


func _problem(message: String, action: StringName) -> void:
	var exit_text := "Leave without saving" if action == &"retry" else "Main menu"
	menu.show_page(
		&"problem",
		"World tour",
		message,
		[Menu.Entry.new(action, "Retry"), Menu.Entry.new(&"home", exit_text)],
		PackedStringArray([error_string(_save_error)])
	)
