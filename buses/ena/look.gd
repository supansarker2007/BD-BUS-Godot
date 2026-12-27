extends "res://scripts/bus_look.gd"
## Ena Transport — Company bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Ena", "lettering": "ENA", "cls": "Company bus",
		"front": "scania", "rear": "grille", "lamps": "swept", "mirror": "standard",
		"roof_style": "flat", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.62, 0.10, 0.10), "paint2": Color(0.36, 0.05, 0.05), "roof": Color(0.90, 0.88, 0.82),
		"stripe1": Color(0.96, 0.80, 0.16), "stripe2": Color(0.96, 0.96, 0.94), "letter_color": Color(1.00, 0.96, 0.86),
		"seat": Color(0.42, 0.20, 0.20), "dest": "RAJSHAHI", "seat_rows": 11,
	}
