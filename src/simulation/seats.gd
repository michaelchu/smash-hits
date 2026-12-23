extends RefCounted


## Stable court order A1, B1, A2, B2. Profile IDs are independent of seats.
static func team_of(seat: int) -> int:
	return seat % 2


static func partner_of(seat: int) -> int:
	return seat ^ 2


static func opponent_of(team: int) -> int:
	return 1 - team
