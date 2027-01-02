extends RefCounted
## BRTC City Bus — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: red body with green double bands, cream roof, white BRTC lettering (BRTC double-decker, Dhaka).
## Basis: Wikimedia Commons photo 'Brtc bus dhaka.jpg' (File:Brtc_bus_dhaka.jpg) shows a red BRTC double-decker with green horizontal bands and white BRTC letters. Rebuilt from that photo on 2027-01-02.

static func data() -> Dictionary:
	return {
		"operator": "BRTC", "lettering": "BRTC", "logo": "BRTC", "cls": "City bus",
		"front": "flat", "rear": "smooth", "lamps": "quad", "mirror": "city",
		"roof_style": "flat", "deco": "double", "drive_style": "city",
		"paint": Color(0.640, 0.100, 0.090), "paint2": Color(0.400, 0.050, 0.050), "roof": Color(0.880, 0.850, 0.760),
		"stripe1": Color(0.100, 0.440, 0.180), "stripe2": Color(0.050, 0.260, 0.100), "letter_color": Color(1.000, 0.970, 0.880),
		"bumper": Color(0.260, 0.260, 0.280), "seat": Color(0.300, 0.240, 0.200), "seat2": Color(0.840, 0.820, 0.760),
		"dest": "MIRPUR", "seat_rows": 11,
	}
