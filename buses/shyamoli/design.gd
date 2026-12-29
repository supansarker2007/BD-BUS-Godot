extends RefCounted
## Shyamoli Paribahan — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: green body, yellow band with light green wave stripe, white roof (Shyamoli Paribahan coaches).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Shyamoli", "lettering": "SHYAMOLI", "logo": "SHYAMOLI", "cls": "AC coach",
		"front": "hyundai", "rear": "smooth", "lamps": "round", "mirror": "standard",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.050, 0.420, 0.180), "paint2": Color(0.030, 0.260, 0.110), "roof": Color(0.930, 0.930, 0.900),
		"stripe1": Color(1.000, 0.860, 0.200), "stripe2": Color(0.100, 0.550, 0.260), "letter_color": Color(1.000, 0.950, 0.450),
		"bumper": Color(0.060, 0.300, 0.130), "seat": Color(0.200, 0.360, 0.320), "seat2": Color(0.840, 0.880, 0.820),
		"dest": "SYLHET", "seat_rows": 11,
	}
