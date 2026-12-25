extends RefCounted

const TourPanel := preload("res://src/ui/tour_panel.gd")
const Menu := preload("res://src/ui/menu.gd")
const Tour := preload("res://src/progression/tour.gd")
const Roster := preload("res://src/players/roster.gd")
const Teams := preload("res://src/players/partnerships.gd")
const World := preload("res://src/players/international.gd")
const Tactics := preload("res://src/controllers/tactics.gd")
const DIVISIONS := [
	"Men’s singles", "Women’s singles", "Men’s doubles", "Women’s doubles", "Mixed doubles"
]
const LIMIT := 5
const COUNTRIES := 6
const PHONE_LIMIT := 4

var division := 0
var country := ""
var query := ""
var page := 0
var profile := 0
var searching := false
var phone := false
var limit: int:
	get:
		return PHONE_LIMIT if phone else LIMIT


static func discipline(id: int) -> int:
	return Teams.division(id) + 2 if Teams.valid(id) else int(Roster.player(id).woman)


static func name_of(id: int) -> String:
	return Teams.label(id) if Teams.valid(id) else Roster.player(id).title


static func rating(id: int) -> int:
	return roundi(Tour.Model.rating(id))


static func role(id: int) -> String:
	var p := Roster.player(id)
	return Teams.ROLES[p.style] if Teams.valid(id) else Tactics.STYLES[p.style]


static func summary(id: int) -> String:
	return "%s|Rating %d|%s" % [name_of(id), rating(id), Roster.player(id).association]


func reset(event := 0) -> void:
	division = event
	country = ""
	query = ""
	page = 0
	searching = false


func _entries() -> Array[int]:
	var ids: Array[int] = []
	if division < 2:
		for i in World.SIZE:
			ids.append(World.choice(i + division * World.SIZE))
	else:
		for i in Teams.SIZE:
			ids.append(Teams.choice(division - 2, i))
	return ids


func countries(menu: Menu, focus: int) -> void:
	var counts: Dictionary = {}
	for id in _entries():
		var code := Roster.player(id).association
		counts[code] = counts.get(code, 0) + 1
	var codes := counts.keys()
	codes.sort_custom(
		func(a: String, b: String) -> bool: return World.COUNTRIES[a][0] < World.COUNTRIES[b][0]
	)
	var count := PHONE_LIMIT if phone else COUNTRIES
	var pages := ceili(float(codes.size()) / count)
	page = posmod(page, pages)
	var rows: Array[Menu.Entry] = [Menu.Entry.new(&"all_countries", "Show all countries")]
	for code: String in codes.slice(page * count, page * count + count):
		var row := Menu.Entry.new("country_" + code, World.COUNTRIES[code][0], str(counts[code]))
		row.flag = code
		rows.append(row)
	rows.append(_pager(pages))
	rows.append(Menu.Entry.new(&"back", "Back"))
	menu.show_page(
		&"countries", "Choose country", DIVISIONS[division] + "   /   Step 2 of 3", rows, [], focus
	)

	menu.tour_panel = TourPanel.new()
	menu.tour_panel.title = "COUNTRY FILTER"
	menu.tour_panel.headline = DIVISIONS[division]
	menu.tour_panel.caption = "Choose a country to narrow the list or browse every entry."
	menu.tour_panel.lines = [
		"Countries represented|%d" % codes.size(),
		"Players available|128" if division < 2 else "Pairs available|64"
	]


func _pager(pages: int) -> Menu.Entry:
	return Menu.Entry.new(&"list_page", "Page", "%d / %d" % [page + 1, pages], "", true)


func listings(menu: Menu, screen: StringName, career: Tour, focus: int) -> void:
	var race := screen == &"race"
	var ranked := race or screen == &"standings"
	var setup := screen == &"selection"
	var table: Array[int] = []
	var points: Array[int] = []
	if career and discipline(career.athlete) == division:
		table = career.ranked_ids(race)
		points = career.ranked_points(race)
	var source := table if ranked else _entries()
	var ids: Array[int] = []
	for id in source:
		var p := Roster.player(id)
		if country != "" and country != p.association:
			continue
		if (
			query != ""
			and not (name_of(id) + " " + p.country + " " + p.association).to_lower().contains(
				query.to_lower()
			)
		):
			continue
		ids.append(id)
	var pages := maxi(1, ceili(float(ids.size()) / limit))
	page = posmod(page, pages)
	var rows: Array[Menu.Entry] = []
	if not ranked and not setup:
		rows.append(Menu.Entry.new(&"filter_division", "Division", DIVISIONS[division], "", true))
	if not setup:
		rows.append(
			Menu.Entry.new(
				&"filter_country",
				"Country",
				World.COUNTRIES[country][0] if country else "All",
				"",
				true
			)
		)
	rows.append(Menu.Entry.new(&"search", "Search", query if query else "Name or country"))
	var panel := TourPanel.new()
	panel.title = DIVISIONS[division].to_upper()
	panel.headline = (
		"Finals qualification" if race else ("World ranking" if ranked else "Find a player or pair")
	)
	panel.caption = "Select an entry to see the full profile."
	if ranked:
		panel.lines.append("Your position|#%d" % (career.race_rank if race else career.rank))
		panel.lines.append("Your points|%d" % (career.circuit.race[0] if race else career.points))
		if race:
			panel.lines.append("Qualifying places|8")
			panel.lines.append("Per association|Up to 2")
		elif career.circuit:
			panel.lines.append("Counting results|Best 10 in 52 weeks")
	else:
		panel.lines.append("Matching entries|%d" % ids.size())
		panel.lines.append("Search by name, country or country code")
	for id in ids.slice(page * limit, page * limit + limit):
		var rank_index := table.find(id)
		var mine: bool = career != null and id == career.athlete
		var prefix := "★ " if mine else ""
		if ranked:
			prefix += "%d   " % [rank_index + 1]
		var info := "" if ranked else "Rating %d" % rating(id)
		if rank_index >= 0 and not setup:
			info = "%d pts" % points[rank_index]
		var card := TourPanel.new()
		var player := Roster.player(id)
		card.title = ("YOUR ENTRY" if mine else DIVISIONS[division].to_upper())
		card.headline = name_of(id)
		card.caption = player.country
		if ranked:
			card.lines.append(("Finals race" if race else "World rank") + "|#%d" % (rank_index + 1))
		if rank_index >= 0 and not setup:
			card.lines.append(
				("Race points" if race else "Ranking points") + "|%d" % points[rank_index]
			)
		card.lines.append("Rating|%d" % rating(id))
		if Teams.valid(id):
			card.lines.append(player.title + "|" + role(id))
			card.lines.append(Roster.player(id ^ 1).title + "|" + role(id ^ 1))
			card.lines.append("Partnership chemistry|%d%%" % Teams.chemistry(id))
		else:
			card.lines.append("Playing style|" + role(id))
			card.lines.append("Playing hand|" + Roster.hand_name(id))
			card.lines.append("Age|%d" % player.age)
		panel.choices[rows.size()] = card
		var row := Menu.Entry.new("entry_" + str(id), prefix + name_of(id), info)
		row.flag = Roster.player(id).association
		rows.append(row)
	if ids.is_empty():
		rows.append(Menu.Entry.new(&"clear_filters", "No matches · Clear filters"))
	if screen != &"standings":
		rows.append(_pager(pages))
	rows.append(Menu.Entry.new(&"back", "Back"))
	var title := (
		("Finals race" if race else "Rankings")
		if ranked
		else ("Choose your entry" if setup else "Player database")
	)
	var note: String = DIVISIONS[division] + "   /   " + str(ids.size()) + " entries"
	if race:
		note += "   /   Top eight · Max two per association"
	if setup:
		note += "   /   Step 3 of 3"
	if searching:
		note = "Type to filter   /   Enter to finish   /   Esc to clear"
	menu.show_page(screen, title, note, rows, [], focus)
	menu.tour_panel = panel


func show_profile(menu: Menu, setup: bool, focus: int) -> void:
	var p := Roster.player(profile)
	var pair := Teams.valid(profile)
	var rows: Array[Menu.Entry] = []
	if pair:
		rows.append(
			Menu.Entry.new(&"swap_member", "Control" if setup else "View", p.title, "", true)
		)
		var partner := Roster.player(profile ^ 1)
		rows.append(
			Menu.Entry.new(
				&"swap_member",
				partner.title,
				"%s · Rating %d" % [role(profile ^ 1), partner.overall()]
			)
		)
	if setup:
		rows.append(Menu.Entry.new(&"review", "Review career"))
	rows.append(Menu.Entry.new(&"back", "Back"))
	var note := (
		"%s   /   Age %d   /   %s   /   %s"
		% [p.country, p.age, role(profile), Roster.hand_name(profile)]
	)
	menu.athlete_id = profile
	menu.show_page(
		&"partnerships" if pair else (&"international" if p.association else &"players"),
		p.title,
		note,
		rows,
		[],
		focus
	)
