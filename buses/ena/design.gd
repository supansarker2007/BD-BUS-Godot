extends RefCounted
## Ena Transport — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: copper brown body, dark navy skirt and sweeping wave, cream white stripe, white 'Ena' script, white roof (Ena Hyundai Universe coach).
## Basis: Wikimedia Commons photos 'ENA 0567 Ena Transport Hyundai Universe coach, Bangladesh. (33350000834).jpg' and 'Ena Hyundai Universe coach, Bangladesh. (32083087766).jpg' show a brown/copper body with dark navy lower sweep and white Ena script. Rebuilt from those photos on 2027-01-02 (old red palette removed).

static func data() -> Dictionary:
	return {
		"operator": "Ena", "lettering": "ENA", "logo": "ENA", "cls": "Company bus",
		"front": "hyundai", "rear": "high", "lamps": "quad", "mirror": "coach",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.420, 0.260, 0.160), "paint2": Color(0.070, 0.100, 0.180), "roof": Color(0.900, 0.890, 0.850),
		"stripe1": Color(0.930, 0.900, 0.840), "stripe2": Color(0.090, 0.120, 0.200), "letter_color": Color(1.000, 0.980, 0.940),
		"bumper": Color(0.090, 0.110, 0.160), "seat": Color(0.360, 0.220, 0.160), "seat2": Color(0.880, 0.850, 0.800),
		"dest": "RAJSHAHI", "seat_rows": 11,
	}
