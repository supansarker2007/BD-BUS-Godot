extends "res://scripts/bus_look.gd"
## Desh Travels — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Desh Travels", "lettering": "DESH TRAVELS", "cls": "AC coach",
		"front": "hyundai", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "ac", "deco": "arrow", "drive_style": "coach",
		"paint": Color(0.060, 0.160, 0.420), "paint2": Color(0.030, 0.090, 0.260), "roof": Color(0.860, 0.880, 0.900),
		"stripe1": Color(0.800, 0.100, 0.100), "stripe2": Color(0.960, 0.960, 0.940), "letter_color": Color(1.000, 0.980, 0.940),
		"seat": Color(0.180, 0.220, 0.360), "dest": "SYLHET", "seat_rows": 11,
	}
