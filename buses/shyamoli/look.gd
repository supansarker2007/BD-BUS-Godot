extends "res://scripts/bus_look.gd"
## Shyamoli Paribahan — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Shyamoli", "lettering": "SHYAMOLI", "cls": "AC coach",
		"front": "hyundai", "rear": "smooth", "lamps": "round", "mirror": "standard",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.05, 0.42, 0.18), "paint2": Color(0.03, 0.26, 0.11), "roof": Color(0.93, 0.93, 0.90),
		"stripe1": Color(1.00, 0.86, 0.20), "stripe2": Color(0.10, 0.55, 0.26), "letter_color": Color(1.00, 0.95, 0.45),
		"seat": Color(0.20, 0.36, 0.32), "dest": "SYLHET", "seat_rows": 11,
	}
