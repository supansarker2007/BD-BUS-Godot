extends "res://scripts/bus_look.gd"
## Green Line — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Green Line", "lettering": "GREEN LINE", "cls": "AC coach",
		"front": "scania", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.100, 0.480, 0.200), "paint2": Color(0.050, 0.300, 0.100), "roof": Color(0.940, 0.940, 0.920),
		"stripe1": Color(0.860, 0.860, 0.160), "stripe2": Color(0.080, 0.160, 0.420), "letter_color": Color(1.000, 0.990, 0.940),
		"seat": Color(0.160, 0.320, 0.220), "dest": "CHATTOGRAM", "seat_rows": 11,
	}
