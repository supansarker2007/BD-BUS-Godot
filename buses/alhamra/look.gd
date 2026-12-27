extends "res://scripts/bus_look.gd"
## Alhamra Paribahan — Local bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Alhamra", "lettering": "ALHAMRA", "cls": "Local bus",
		"front": "flat", "rear": "high", "lamps": "quad", "mirror": "city",
		"roof_style": "flat", "deco": "wave", "drive_style": "city",
		"paint": Color(0.10, 0.32, 0.58), "paint2": Color(0.06, 0.18, 0.36), "roof": Color(0.91, 0.90, 0.86),
		"stripe1": Color(0.95, 0.84, 0.30), "stripe2": Color(0.80, 0.20, 0.10), "letter_color": Color(1.00, 0.98, 0.90),
		"seat": Color(0.26, 0.30, 0.42), "dest": "UTTARA", "seat_rows": 11,
	}
