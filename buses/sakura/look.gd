extends "res://scripts/bus_look.gd"
## Sakura — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Sakura", "lettering": "SAKURA", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "sleeper", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.800, 0.240, 0.420), "paint2": Color(0.520, 0.120, 0.280), "roof": Color(0.940, 0.920, 0.900),
		"stripe1": Color(1.000, 0.980, 0.940), "stripe2": Color(0.960, 0.780, 0.240), "letter_color": Color(1.000, 0.980, 0.960),
		"seat": Color(0.400, 0.200, 0.300), "dest": "COX'S BAZAR", "seat_rows": 11,
	}
