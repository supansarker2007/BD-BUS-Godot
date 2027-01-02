extends RefCounted
## Green Line Paribahan — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: white body and roof, dark green 'GREEN LINE' lettering and swirl, green stripe with small red flag accent, silver bumper (Green Line Scania Irizar / MAN double-decker).
## Basis: Wikimedia Commons photos 'GL 4102 Greenline Scania Irizar coach, Bangladesh (33349996984).jpg' (white coach, green GREEN LINE lettering, green swirl logo, green front lip) and 'Bangladeshi Green line paribahan MAN branded double decker bus...' show white coaches with green branding. Rebuilt from those photos on 2027-01-02 (old green body removed).

static func data() -> Dictionary:
	return {
		"operator": "Green Line", "lettering": "GREEN LINE", "logo": "GREEN LINE", "cls": "AC coach",
		"front": "scania", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "ac", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.930, 0.940, 0.930), "paint2": Color(0.070, 0.360, 0.150), "roof": Color(0.960, 0.960, 0.950),
		"stripe1": Color(0.040, 0.420, 0.160), "stripe2": Color(0.720, 0.100, 0.100), "letter_color": Color(0.040, 0.420, 0.160),
		"bumper": Color(0.760, 0.780, 0.780), "seat": Color(0.160, 0.320, 0.220), "seat2": Color(0.840, 0.880, 0.820),
		"dest": "CHATTOGRAM", "seat_rows": 11,
	}
