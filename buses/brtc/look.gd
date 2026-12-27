extends "res://scripts/bus_look.gd"
## BRTC — City bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "BRTC", "lettering": "BRTC", "cls": "City bus",
		"front": "flat", "rear": "smooth", "lamps": "quad", "mirror": "city",
		"roof_style": "flat", "deco": "band", "drive_style": "city",
		"paint": Color(0.640, 0.100, 0.100), "paint2": Color(0.400, 0.050, 0.050), "roof": Color(0.920, 0.900, 0.840),
		"stripe1": Color(0.140, 0.500, 0.220), "stripe2": Color(0.980, 0.860, 0.240), "letter_color": Color(1.000, 0.970, 0.880),
		"seat": Color(0.300, 0.240, 0.200), "dest": "MIRPUR", "seat_rows": 11,
	}
