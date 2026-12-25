extends RefCounted

# Fictional annual schedule. Week, host, name, tier, winner points, rounds, open entry.
const EVENTS := [
	[1, "NZL", "Auckland International", "Series", 2500, 6, true],
	[2, "MAS", "Malaysia Open", "Super 1000", 13500, 5, false],
	[3, "IND", "India Open", "Super 750", 11000, 5, false],
	[6, "THA", "Thailand Masters", "Super 300", 7000, 5, true],
	[9, "GER", "German Open", "Super 500", 9200, 5, false],
	[11, "ENG", "All England Open", "Super 1000", 13500, 5, false],
	[14, "FRA", "French Open", "Super 750", 11000, 5, false],
	[16, "ESP", "Madrid Challenge", "Challenge", 4000, 5, true],
	[20, "SGP", "Singapore Open", "Super 750", 11000, 5, false],
	[23, "INA", "Indonesia Open", "Super 1000", 13500, 5, false],
	[26, "CAN", "Canada Open", "Super 100", 5500, 5, true],
	[29, "JPN", "Japan Open", "Super 750", 11000, 5, false],
	[33, "DEN", "World Championships", "Major", 15000, 6, false],
	[36, "TPE", "Taipei Open", "Super 300", 7000, 5, true],
	[38, "CHN", "China Open", "Super 1000", 13500, 5, false],
	[42, "DEN", "Denmark Open", "Super 750", 11000, 5, false],
	[46, "KOR", "Korea Masters", "Super 300", 7000, 5, true],
	[50, "CHN", "World Tour Finals", "Finals", 15000, 3, false]
]
const SHARES := [100, 60, 35, 20, 12, 7, 3]
