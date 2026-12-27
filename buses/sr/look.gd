extends "res://scripts/bus_look.gd"
## SR Travels — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "SR", "lettering": "SR TRAVELS", "cls": "AC coach",
		"front": "merc", "rear": "smooth", "lamps": "stack", "mirror": "coach",
		"roof_style": "sleeper", "deco": "arrow", "drive_style": "coach",
		"paint": Color(0.80, 0.30, 0.06), "paint2": Color(0.44, 0.08, 0.06), "roof": Color(0.95, 0.94, 0.90),
		"stripe1": Color(1.00, 0.90, 0.30), "stripe2": Color(0.44, 0.08, 0.06), "letter_color": Color(1.00, 1.00, 0.96),
		"seat": Color(0.34, 0.26, 0.22), "dest": "COX'S BAZAR", "seat_rows": 11,
	}
