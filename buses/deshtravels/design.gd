extends RefCounted
## Desh Travels — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: bright yellow body and roof, black front and lower stripe, red accent, white 'Desh Travels' lettering (Desh Travels Hyundai Universe).
## Basis: Wikimedia Commons photos 'Desh Travels 8799 Hyundai Universe Express, Bangladesh (30799405886).jpg' (yellow coach with black front and red/green logo) and 'Desh Travels Hyundai Universe (24477522281).jpg' (cream/black older coach). Rebuilt from the yellow coach on 2027-01-02.

static func data() -> Dictionary:
	return {
		"operator": "Desh Travels", "lettering": "DESH TRAVELS", "logo": "DESH", "cls": "AC coach",
		"front": "hyundai", "rear": "high", "lamps": "stack", "mirror": "coach",
		"roof_style": "ac", "deco": "band", "drive_style": "coach",
		"paint": Color(0.930, 0.800, 0.080), "paint2": Color(0.080, 0.080, 0.090), "roof": Color(0.930, 0.800, 0.080),
		"stripe1": Color(0.080, 0.080, 0.090), "stripe2": Color(0.720, 0.100, 0.080), "letter_color": Color(0.080, 0.080, 0.090),
		"bumper": Color(0.100, 0.100, 0.110), "seat": Color(0.220, 0.220, 0.240), "seat2": Color(0.880, 0.860, 0.800),
		"dest": "SYLHET", "seat_rows": 11,
	}
