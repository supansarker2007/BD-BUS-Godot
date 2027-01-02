extends RefCounted
## Shyamoli Paribahan — design file for the v0.16.9 bus model.
## Owns the livery colours, stripe, lettering, destination and body style of
## this bus, so one bus can be restyled without touching any other bus.
## Source colours: deep green body and lower skirt, yellow band with red pinstripe, white roof, yellow 'SHYAMOLI' lettering (Shyamoli Paribahan coach).
## Basis: Shyamoli Paribahan classic green/yellow livery (operator gallery shyamolinrtravels.com and Kompas report on the Shyamoli livery, 2023-06-23). Rebuilt with a red pinstripe for contrast on 2027-01-02; confirm shades on a phone photo.

static func data() -> Dictionary:
	return {
		"operator": "Shyamoli", "lettering": "SHYAMOLI", "logo": "SHYAMOLI", "cls": "AC coach",
		"front": "hyundai", "rear": "smooth", "lamps": "quad", "mirror": "coach",
		"roof_style": "ac", "deco": "wave", "drive_style": "coach",
		"paint": Color(0.050, 0.360, 0.150), "paint2": Color(0.030, 0.220, 0.090), "roof": Color(0.930, 0.930, 0.900),
		"stripe1": Color(1.000, 0.860, 0.200), "stripe2": Color(0.800, 0.120, 0.100), "letter_color": Color(1.000, 0.950, 0.450),
		"bumper": Color(0.060, 0.300, 0.130), "seat": Color(0.200, 0.360, 0.320), "seat2": Color(0.840, 0.880, 0.820),
		"dest": "SYLHET", "seat_rows": 11,
	}
