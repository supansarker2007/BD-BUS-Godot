extends RefCounted
## Sakura Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: pink body, white wave stripe with gold pinstripe, light roof (Sakura Paribahan).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Sakura", "lettering": "SAKURA", "logo": "SAKURA", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "swept", "mirror": "coach",
		"roof_style": "sleeper", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.800, 0.240, 0.420), "paint2": Color(0.520, 0.120, 0.280), "roof": Color(0.940, 0.920, 0.900),
		"stripe1": Color(1.000, 0.980, 0.940), "stripe2": Color(0.960, 0.780, 0.240), "letter_color": Color(1.000, 0.980, 0.960),
		"bumper": Color(0.860, 0.840, 0.820), "seat": Color(0.400, 0.200, 0.300), "seat2": Color(0.900, 0.860, 0.840),
		"dest": "COX'S BAZAR", "seat_rows": 11,
	}
