extends RefCounted
## BRTC — design file for the v0.16.0 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: BRTC red body, green band with yellow pinstripe, cream roof (BRTC city buses).
## Basis: the v0.15.1 palette of this bus folder (set from public photos of
## the operator's buses). Online photo check on 2026-12-29 was not possible
## (web search was down); confirm the shades against a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "BRTC", "lettering": "BRTC", "logo": "BRTC", "cls": "City bus",
		"front": "flat", "rear": "smooth", "lamps": "quad", "mirror": "city",
		"roof_style": "flat", "deco": "band", "drive_style": "city",
		"paint": Color(0.640, 0.100, 0.100), "paint2": Color(0.400, 0.050, 0.050), "roof": Color(0.920, 0.900, 0.840),
		"stripe1": Color(0.140, 0.500, 0.220), "stripe2": Color(0.980, 0.860, 0.240), "letter_color": Color(1.000, 0.970, 0.880),
		"bumper": Color(0.260, 0.260, 0.280), "seat": Color(0.300, 0.240, 0.200), "seat2": Color(0.840, 0.820, 0.760),
		"dest": "MIRPUR", "seat_rows": 11,
	}
