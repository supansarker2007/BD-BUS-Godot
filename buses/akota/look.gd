extends "res://scripts/bus_look.gd"
## Akota Paribahan — Local bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Akota", "lettering": "AKOTA", "cls": "Local bus",
		"front": "flat", "rear": "grille", "lamps": "round", "mirror": "city",
		"roof_style": "flat", "deco": "double", "drive_style": "city",
		"paint": Color(0.06, 0.46, 0.34), "paint2": Color(0.04, 0.28, 0.20), "roof": Color(0.90, 0.89, 0.84),
		"stripe1": Color(0.96, 0.80, 0.16), "stripe2": Color(0.76, 0.12, 0.10), "letter_color": Color(1.00, 0.97, 0.86),
		"seat": Color(0.30, 0.26, 0.20), "dest": "MIRPUR", "seat_rows": 11,
	}
