extends "res://scripts/bus_look.gd"
## Bikash — City bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Bikash", "lettering": "BIKASH", "cls": "City bus",
		"front": "flat", "rear": "vent", "lamps": "round", "mirror": "city",
		"roof_style": "flat", "deco": "double", "drive_style": "city",
		"paint": Color(0.080, 0.420, 0.680), "paint2": Color(0.040, 0.260, 0.460), "roof": Color(0.920, 0.920, 0.900),
		"stripe1": Color(0.980, 0.840, 0.200), "stripe2": Color(0.780, 0.120, 0.100), "letter_color": Color(1.000, 0.980, 0.940),
		"seat": Color(0.240, 0.300, 0.400), "dest": "MOTIJHEEL", "seat_rows": 11,
	}
