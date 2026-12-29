extends Node
## v0.15.0 economy (folded in from the parked v0.8.0 work). Autoloaded as
## "Economy". Taka (Tk) amounts, simple whole numbers.
## - fuel goes down with distance and engine load; refill at a real fuel
##   station POI (amenity=fuel) from the map data, at FUEL_PRICE per litre;
## - repair cost grows with collisions and rough-road wear;
## - fares add up per passenger carried per stop;
## - a day summary (fares, fuel, repair, profit) at the end of each route day;
## - money, fuel, day and debt save in user://economy.cfg between sessions;
## - never stuck: a small emergency top-up when fuel and money are both low;
##   it is paid back from the next day's fares.

signal changed

const SurfaceRide = preload("res://scripts/surface_ride.gd")
const PATH := "user://economy.cfg"
const START_MONEY := 5000
const TANK_L := 220.0
const START_FUEL := 140.0
const BASE_L_PER_KM := 0.24
const LOAD_FUEL_FACTOR := 0.45
const FUEL_PRICE := 105
const REFUEL_LOT := 80.0
const COLLISION_REPAIR := 250
const ROUGH_REPAIR_PER_KM := 18.0
const TOPUP_L := 25.0
const TOPUP_COST := 600

var save_path := PATH
var money := START_MONEY
var fuel_l := START_FUEL
var day := 1
var topup_debt := 0
var repair_accum := 0.0
var repair_total_day := 0
var day_fares := 0
var day_fuel_used := 0.0
var day_fuel_cost := 0
var day_start_money := START_MONEY
var day_repair := 0
var day_topup_paid := 0
var summary: Dictionary = {}
var last_note := ""
var _loaded := false


func _ready() -> void:
	load_economy()


func load_economy() -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(save_path) == OK:
		money = maxi(0, int(cfg.get_value("economy", "money", START_MONEY)))
		fuel_l = clampf(float(cfg.get_value("economy", "fuel_l", START_FUEL)), 0.0, TANK_L)
		day = maxi(1, int(cfg.get_value("economy", "day", 1)))
		topup_debt = maxi(0, int(cfg.get_value("economy", "topup_debt", 0)))
		repair_accum = maxf(0.0, float(cfg.get_value("economy", "repair_accum", 0.0)))
	else:
		money = START_MONEY
		fuel_l = START_FUEL
		day = 1
		topup_debt = 0
		repair_accum = 0.0
	day_start_money = money
	day_fares = 0
	day_fuel_used = 0.0
	day_fuel_cost = 0
	day_repair = 0
	day_topup_paid = 0


func save_economy() -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("economy", "money", money)
	cfg.set_value("economy", "fuel_l", fuel_l)
	cfg.set_value("economy", "day", day)
	cfg.set_value("economy", "topup_debt", topup_debt)
	cfg.set_value("economy", "repair_accum", repair_accum)
	return cfg.save(save_path)


func reset_all() -> void:
	money = START_MONEY
	fuel_l = START_FUEL
	day = 1
	topup_debt = 0
	repair_accum = 0.0
	day_start_money = money
	day_fares = 0
	day_fuel_used = 0.0
	day_fuel_cost = 0
	day_repair = 0
	day_topup_paid = 0
	summary = {}
	changed.emit()


## Litres per kilometre for this engine load (0..1 throttle / rpm load).
func burn_l_per_km(load: float) -> float:
	return BASE_L_PER_KM * (1.0 + LOAD_FUEL_FACTOR * clampf(load, 0.0, 1.0))


## Fuel used over a distance (metres). Returns litres burned.
func consume(distance_m: float, load: float) -> float:
	if distance_m <= 0.0:
		return 0.0
	var need := burn_l_per_km(load) * distance_m / 1000.0
	var used := minf(fuel_l, need)
	fuel_l = maxf(0.0, fuel_l - used)
	day_fuel_used += used
	day_fuel_cost = int(round(day_fuel_used * float(FUEL_PRICE)))
	return used


func has_fuel() -> bool:
	return fuel_l > 0.01


## Collision damage in taka -> repair bill.
func add_collision_damage(strength: float = 1.0) -> int:
	var cost := int(round(float(COLLISION_REPAIR) * clampf(strength, 0.5, 3.0)))
	repair_accum += float(cost)
	changed.emit()
	return cost


## Rough-road wear in taka for a distance driven on this surface.
func add_rough_wear(surface: String, distance_m: float) -> float:
	if distance_m <= 0.0:
		return 0.0
	# wear_per_m is per 10 m of asphalt-class road; scale to a per-km bill.
	var w: float = SurfaceRide.wear_per_m(surface) * distance_m * ROUGH_REPAIR_PER_KM
	repair_accum += w
	return w


func repair_due() -> int:
	return int(round(repair_accum))


## Fare for passengers who got off: route pays per passenger per stop.
func add_fare(taka: int) -> void:
	if taka <= 0:
		return
	money += taka
	day_fares += taka
	changed.emit()


func is_fuel_station_poi(tags: Dictionary) -> bool:
	var t := (str(tags.get("type", "")) + " " + str(tags.get("name", "")) + " " + str(tags.get("amenity", "")) + " " + str(tags.get("shop", ""))).to_lower()
	return t.contains("fuel") or t.contains("petrol") or t.contains("filling") or t.contains("pump") or t.contains("gas_station") or t.contains("service_station")


## Refill at a pump: call only when the bus is near a real fuel station POI.
## Buys up to REFUEL_LOT litres (less if money or tank space runs out).
func refuel_at_pump(litres: float = REFUEL_LOT) -> Dictionary:
	var room := maxf(0.0, TANK_L - fuel_l)
	var want := minf(litres, room)
	var affordable := float(money) / float(FUEL_PRICE)
	var buy := minf(want, affordable)
	if buy < 1.0:
		return {"ok": false, "litres": 0.0, "cost": 0, "note": "No fuel space or not enough money."}
	var cost := int(round(buy * float(FUEL_PRICE)))
	money -= cost
	fuel_l = minf(TANK_L, fuel_l + buy)
	last_note = "Refuelled %.0f L for Tk %d at the pump." % [buy, cost]
	changed.emit()
	return {"ok": true, "litres": buy, "cost": cost, "note": last_note}


## True when the player cannot reach a pump: low fuel and low money.
func can_emergency_topup() -> bool:
	return fuel_l < 15.0 and money < TOPUP_COST and topup_debt == 0


## Small emergency top-up. The note says it comes out of next day's fares.
func emergency_topup() -> Dictionary:
	if not can_emergency_topup():
		return {"ok": false, "litres": 0.0, "note": ""}
	fuel_l = minf(TANK_L, maxf(fuel_l, 0.0) + TOPUP_L)
	topup_debt += TOPUP_COST
	last_note = "Emergency fuel: %.0f L. Tk %d comes out of the next day's fares." % [TOPUP_L, TOPUP_COST]
	changed.emit()
	return {"ok": true, "litres": TOPUP_L, "note": last_note}


## End of the route day: pay repair and top-up debt, build the summary, save.
func finish_day() -> Dictionary:
	var fares := day_fares
	var fuel_cost := int(round(day_fuel_used * float(FUEL_PRICE)))
	var repair := int(round(repair_accum))
	day_repair = repair
	repair_accum = 0.0
	var debt_paid := mini(topup_debt, money)
	money -= debt_paid
	topup_debt -= debt_paid
	day_topup_paid = debt_paid
	var repair_paid := mini(repair, money)
	money -= repair_paid
	var profit := fares - fuel_cost - repair - debt_paid
	summary = {
		"day": day, "fares": fares, "fuel": fuel_cost, "repair": repair,
		"debt_paid": debt_paid, "profit": profit, "money": money,
		"start_money": day_start_money, "carried_over": topup_debt,
	}
	day += 1
	day_fares = 0
	day_fuel_used = 0.0
	day_fuel_cost = 0
	day_repair = 0
	day_start_money = money
	save_economy()
	changed.emit()
	return summary


## Short readable line for the HUD: "Tk 5200 · Fuel 120 L · Day 1".
func hud_line() -> String:
	return "Tk %d  ·  Fuel %.0f L  ·  Day %d%s" % [money, fuel_l, day, ("  ·  Debt Tk %d" % topup_debt) if topup_debt > 0 else ""]


## Readable summary text for the day summary screen.
func summary_lines(s: Dictionary) -> Array:
	return [
		"Fares today:  Tk %d" % int(s.get("fares", 0)),
		"Fuel used:  Tk %d" % int(s.get("fuel", 0)),
		"Repair:  Tk %d" % int(s.get("repair", 0)),
		"Emergency fuel paid back:  Tk %d" % int(s.get("debt_paid", 0)),
		"Profit today:  Tk %d" % int(s.get("profit", 0)),
		"Money in hand:  Tk %d" % int(s.get("money", 0)),
	]
