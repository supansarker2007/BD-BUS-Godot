extends "res://scripts/bus_look.gd"
## Hanif Enterprise — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Hanif", "lettering": "HANIF", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "quad", "mirror": "coach",
		"roof_style": "sleeper", "deco": "double", "drive_style": "coach",
		"paint": Color(0.06, 0.20, 0.52), "paint2": Color(0.03, 0.12, 0.34), "roof": Color(0.94, 0.94, 0.92),
		"stripe1": Color(0.92, 0.92, 0.95), "stripe2": Color(0.80, 0.12, 0.10), "letter_color": Color(1.00, 1.00, 1.00),
		"seat": Color(0.30, 0.22, 0.42), "dest": "CHITTAGONG", "seat_rows": 11,
	}
