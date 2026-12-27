extends "res://scripts/bus_look.gd"
## Soudia — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Soudia", "lettering": "SOUDIA", "cls": "AC coach",
		"front": "merc", "rear": "smooth", "lamps": "quad", "mirror": "coach",
		"roof_style": "sleeper", "deco": "band", "drive_style": "coach",
		"paint": Color(0.050, 0.300, 0.180), "paint2": Color(0.030, 0.180, 0.100), "roof": Color(0.920, 0.900, 0.820),
		"stripe1": Color(0.900, 0.740, 0.200), "stripe2": Color(0.960, 0.940, 0.880), "letter_color": Color(1.000, 0.960, 0.840),
		"seat": Color(0.240, 0.280, 0.220), "dest": "DHAKA", "seat_rows": 11,
	}
