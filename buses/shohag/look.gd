extends "res://scripts/bus_look.gd"
## Shohag — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Shohag", "lettering": "SHOHAG", "cls": "AC coach",
		"front": "volvo", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "sleeper", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.780, 0.220, 0.080), "paint2": Color(0.500, 0.120, 0.040), "roof": Color(0.940, 0.930, 0.900),
		"stripe1": Color(0.980, 0.820, 0.180), "stripe2": Color(0.080, 0.300, 0.160), "letter_color": Color(1.000, 0.980, 0.920),
		"seat": Color(0.360, 0.200, 0.120), "dest": "COX'S BAZAR", "seat_rows": 11,
	}
