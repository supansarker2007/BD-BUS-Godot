extends "res://scripts/bus_look.gd"
## Eagle Express — Company bus. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Eagle", "lettering": "EAGLE", "cls": "Company bus",
		"front": "hyundai", "rear": "high", "lamps": "quad", "mirror": "standard",
		"roof_style": "flat", "deco": "band", "drive_style": "coach",
		"paint": Color(0.08, 0.22, 0.42), "paint2": Color(0.05, 0.13, 0.26), "roof": Color(0.92, 0.92, 0.90),
		"stripe1": Color(0.95, 0.76, 0.16), "stripe2": Color(0.70, 0.12, 0.10), "letter_color": Color(1.00, 0.94, 0.72),
		"seat": Color(0.24, 0.30, 0.44), "dest": "KHULNA", "seat_rows": 11,
	}
