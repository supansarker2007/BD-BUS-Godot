extends RefCounted
## Shah Fateh Ali — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: silver-white body and roof, black sweeping wave stripe, dark lettering, silver bumper (Shah Fateh Ali Hino AK1J / SKS Hino P11C coach).
## Basis: Wikimedia Commons photos 'Shah Fote Ali Hino AK1J coach. (30214528655).jpg' and 'Shah Fote Ali SKS Hino P11C, Bangladesh (26005200386).jpg' show a white/silver coach with a black swoosh and dark lettering. Rebuilt from those photos on 2027-01-02 (old maroon palette removed).

static func data() -> Dictionary:
	return {
		"operator": "Shah Fateh Ali", "lettering": "SHAH FATEH ALI", "logo": "SHAH FATEH ALI", "cls": "AC coach",
		"front": "hyundai", "rear": "smooth", "lamps": "stack", "mirror": "coach",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.850, 0.860, 0.860), "paint2": Color(0.100, 0.100, 0.120), "roof": Color(0.930, 0.930, 0.920),
		"stripe1": Color(0.070, 0.070, 0.080), "stripe2": Color(0.450, 0.470, 0.500), "letter_color": Color(0.080, 0.080, 0.100),
		"bumper": Color(0.700, 0.710, 0.730), "seat": Color(0.280, 0.280, 0.320), "seat2": Color(0.860, 0.860, 0.840),
		"dest": "DHAKA", "seat_rows": 11,
	}
