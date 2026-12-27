extends "res://scripts/bus_look.gd"
## Shah Fateh Ali — AC coach. Own paint, stripe, lettering, front, rear and lamp layout.
## The physics and the gears stay in the shared controller scripts/bus.gd.

func _design() -> Dictionary:
	return {
		"operator": "Shah Fateh Ali", "lettering": "SHAH FATEH ALI", "cls": "AC coach",
		"front": "scania", "rear": "smooth", "lamps": "quad", "mirror": "coach",
		"roof_style": "ac", "deco": "twin", "drive_style": "coach",
		"paint": Color(0.420, 0.060, 0.080), "paint2": Color(0.260, 0.030, 0.050), "roof": Color(0.920, 0.900, 0.840),
		"stripe1": Color(0.950, 0.780, 0.220), "stripe2": Color(0.980, 0.960, 0.900), "letter_color": Color(1.000, 0.960, 0.860),
		"seat": Color(0.300, 0.160, 0.180), "dest": "DHAKA", "seat_rows": 11,
	}
