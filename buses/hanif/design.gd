extends RefCounted
## Hanif Enterprise — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: dark olive-black body, gold/cream leaf wave stripe, green roof, white 'HANIF' lettering (Hanif Enterprise Volvo B9R coach).
## Basis: Wikimedia Commons photo 'Hanif Enterprise Volvo B9R coach, Bangladesh (29859035391).jpg' shows a dark green-black Volvo B9R with green roof, cream/gold swoosh graphics and white HANIF letters. Rebuilt from that photo on 2027-01-02 (old blue palette removed).

static func data() -> Dictionary:
	return {
		"operator": "Hanif", "lettering": "HANIF", "logo": "HANIF", "cls": "AC coach",
		"front": "volvo", "rear": "vent", "lamps": "quad", "mirror": "coach",
		"roof_style": "sleeper", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.120, 0.170, 0.100), "paint2": Color(0.060, 0.090, 0.050), "roof": Color(0.420, 0.520, 0.300),
		"stripe1": Color(0.880, 0.840, 0.660), "stripe2": Color(0.620, 0.560, 0.300), "letter_color": Color(1.000, 1.000, 1.000),
		"bumper": Color(0.180, 0.190, 0.180), "seat": Color(0.300, 0.240, 0.300), "seat2": Color(0.880, 0.860, 0.820),
		"dest": "CHITTAGONG", "seat_rows": 11,
	}
