extends "res://scripts/bus_look.gd"
## Shah Fateh Ali Paribahan — model script (v0.16.0).
## Owns the look of this bus: the body style and colours come from its own
## design file (design.gd). The shared shape builder is scripts/bus_look.gd
## with scripts/bus_shell.gd, bus_details.gd and bus_interior.gd.
## The physics and the gears stay in the shared controller scripts/bus.gd.

const Design = preload("res://buses/shahfateh/design.gd")


func _design() -> Dictionary:
	return Design.data()
