extends RefCounted
## Desh Travels — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: dark blue body, red band with white arrow, light grey roof (Desh Travels AC coaches).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Desh Travels", "lettering": "DESH TRAVELS", "logo": "DESH", "cls": "AC coach",
		"front": "hyundai", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "ac", "deco": "arrow", "drive_style": "coach",
		"paint": Color(0.060, 0.160, 0.420), "paint2": Color(0.030, 0.090, 0.260), "roof": Color(0.860, 0.880, 0.900),
		"stripe1": Color(0.800, 0.100, 0.100), "stripe2": Color(0.960, 0.960, 0.940), "letter_color": Color(1.000, 0.980, 0.940),
		"bumper": Color(0.620, 0.640, 0.660), "seat": Color(0.180, 0.220, 0.360), "seat2": Color(0.840, 0.860, 0.900),
		"dest": "SYLHET", "seat_rows": 11,
	}
