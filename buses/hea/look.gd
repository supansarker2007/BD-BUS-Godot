extends "res://scripts/bus_look.gd"
## Hea Coach — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Hea", "lettering": "HEA", "cls": "AC coach",
		"front": "scania", "rear": "grille", "lamps": "swept", "mirror": "coach",
		"roof_style": "ac", "deco": "band", "drive_style": "coach",
		"paint": Color(0.03, 0.38, 0.20), "paint2": Color(0.02, 0.24, 0.12), "roof": Color(0.90, 0.89, 0.84),
		"stripe1": Color(0.96, 0.78, 0.10), "stripe2": Color(0.68, 0.10, 0.08), "letter_color": Color(1.00, 0.96, 0.84),
		"seat": Color(0.22, 0.30, 0.48), "dest": "DHAKA", "seat_rows": 11,
	}
