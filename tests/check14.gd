extends SceneTree
## Headless check for v0.14.0 graphics pass: all 24 building model types (both
## LODs) and their materials, every graphics preset level and effect switch,
## MultiMesh placement with colliders, water skip, road tree placement (never
## on the carriageway), night glow toggles, and triangle / draw call counts
## per preset. Prints PASS/FAIL counts and a cost table.

var checks := 0
var fails := 0


func check(c: bool, m: String) -> void:
	checks += 1
	if c:
		print("CHECK14 PASS ", m)
	else:
		fails += 1
		print("CHECK14 FAIL ", m)


func _initialize() -> void:
	_run.call_deferred()


func _mesh_sig(m: ArrayMesh) -> String:
	var h := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		for p in v:
			h = (h * 31 + int(p.x * 10.0) + int(p.y * 100.0) * 7 + int(p.z * 10.0) * 13) & 0x7fffffff
	return str(h) + ":" + str(m.get_surface_count())


func _run() -> void:
	var KIT = preload("res://scripts/city_kit.gd")
	var sd = get_root().get_node_or_null("Settings")
	if sd == null:
		sd = preload("res://scripts/settings.gd").new()
		sd.name = "Settings"
		get_root().add_child(sd)
	await process_frame

	# ------------------------------------------------------ building models
	check(KIT.model_count() == 24, "building model library has 24 types (%d)" % KIT.model_count())
	var kinds := {}
	for spec in KIT.MODELS:
		var k := str(spec["kind"])
		kinds[k] = int(kinds.get(k, 0)) + 1
	check(int(kinds.get("residential", 0)) == 8 and int(kinds.get("shop_row", 0)) == 4 and int(kinds.get("shanty", 0)) == 4 and int(kinds.get("tower", 0)) == 4 and int(kinds.get("mosque", 0)) == 4, "model mix: %d residential, %d shop rows, %d tin shanties, %d glass towers, %d mosques" % [int(kinds.get("residential", 0)), int(kinds.get("shop_row", 0)), int(kinds.get("shanty", 0)), int(kinds.get("tower", 0)), int(kinds.get("mosque", 0))])
	var sigs := {}
	var total0 := 0
	var total1 := 0
	var bad := 0
	var rows: Array = []
	for i in KIT.model_count():
		var m0: ArrayMesh = KIT.mesh_for(i, KIT.LOD0)
		var m1: ArrayMesh = KIT.mesh_for(i, KIT.LOD1)
		var t0: int = KIT.triangle_count(i, KIT.LOD0)
		var t1: int = KIT.triangle_count(i, KIT.LOD1)
		total0 += t0
		total1 += t1
		var ok := m0 != null and m1 != null and m0.get_surface_count() == 2 and m1.get_surface_count() == 1 and t0 > t1 and t1 > 0
		var mat0 = m0.surface_get_material(0)
		var mat1 = m0.surface_get_material(1)
		if not (mat0 is StandardMaterial3D and mat1 is ShaderMaterial and m1.surface_get_material(0) is StandardMaterial3D):
			ok = false
		if not (mat0 as StandardMaterial3D).vertex_color_use_as_albedo:
			ok = false
		if not ok:
			bad += 1
		sigs[_mesh_sig(m0)] = true
		rows.append("%s LOD0=%d LOD1=%d" % [str(KIT.MODELS[i]["id"]), t0, t1])
	check(bad == 0, "all 24 models load LOD0 (2 surfaces: walls + openings) and LOD1 (1 surface) with materials, LOD0 heavier than LOD1")
	check(sigs.size() == 24, "all 24 models are distinct meshes (%d unique)" % sigs.size())
	check(total0 > 5000 and total1 < total0 / 4, "model triangle totals: LOD0 %d, LOD1 %d" % [total0, total1])
	var res_spec: Dictionary = KIT.MODELS[4]
	var h_res: float = float(int(res_spec["floors"])) * float(KIT.FLOOR_H)
	check(h_res >= 4.0 * KIT.FLOOR_H - 0.01 and h_res <= 8.0 * KIT.FLOOR_H + 0.01, "residential models span 4 to 8 storeys at %.1f m per floor" % KIT.FLOOR_H)
	# Placement rules from the real OSM tags.
	check(int(KIT.pick_model({"amenity": "place_of_worship"}, "s", 200.0)) >= 20, "place_of_worship picks a mosque model")
	check(int(KIT.pick_model({"building": "apartments"}, "s", 200.0)) <= 7, "apartments pick a residential model")
	check(int(KIT.pick_model({"building": "commercial", "shop": "yes"}, "s", 150.0)) >= 8 and int(KIT.pick_model({"building": "commercial", "shop": "yes"}, "s", 150.0)) <= 11, "shop/commercial picks a shop-row model")
	check(int(KIT.pick_model({"building": "hut"}, "s", 20.0)) >= 12 and int(KIT.pick_model({"building": "hut"}, "s", 20.0)) <= 15, "small huts pick a tin shanty cluster")
	var ot: int = KIT.pick_model({"building": "office"}, "office_big", 500.0)
	check(ot >= 16 and ot <= 19, "large office picks a glass tower model")

	# Materials load and react to night / glow.
	var mat: ShaderMaterial = KIT.opening_material(0.0)
	KIT.set_night(1.0)
	var n1 = mat.get_shader_parameter("night")
	KIT.set_night(0.0)
	check(float(n1) == 1.0 and float(mat.get_shader_parameter("night")) == 0.0, "opening shader loads and night uniform switches lit windows")
	KIT.set_glow(0.6)
	check(absf(float(mat.get_shader_parameter("glow")) - 0.6) < 0.01, "opening shader glow uniform follows the preset")
	KIT.set_glow(1.0)
	check(KIT.wall_material() is StandardMaterial3D and KIT.wall_material().vertex_color_use_as_albedo, "wall material is PBR standard with vertex colours")

	# ------------------------------------------------------ preset levels
	var prev_q := int(sd.get_value("graphics", "quality"))
	for q in 4:
		sd.set_quality(q)
		var rv: Dictionary = sd.render_values()
		var fx: Dictionary = sd.PRESET_FX[q]
		var ok := true
		for k in sd.FX_KEYS:
			if int(rv[k]) != int(fx[k]):
				ok = false
		check(ok, "preset %s loads all 8 effect switches (buildings=%d trees=%d ground=%d refl=%d glow=%d shafts=%d vignette=%d pbr=%d)" % [str(sd.QUALITY_NAMES[q]), int(rv["building_detail"]), int(rv["trees"]), int(rv["ground_detail"]), int(rv["reflections"]), int(rv["glow"]), int(rv["light_shafts"]), int(rv["vignette"]), int(rv["bus_pbr"])])
		check(int(rv["quality"]) == q, "preset %s reports quality index %d" % [str(sd.QUALITY_NAMES[q]), q])
		sd.apply(null)
		check(int(sd.applied.get("quality", -1)) == q, "preset %s applies cleanly through Settings.apply" % str(sd.QUALITY_NAMES[q]))
	sd.set_quality(prev_q)
	var default_rv: Dictionary = sd.render_values()
	check(int(sd.SECTIONS["graphics"]["quality"]) == 1 and int(sd.PRESET_FX[1]["light_shafts"]) == 0 and int(sd.PRESET_FX[1]["glow"]) == 1, "default level is Medium (60 fps target): glow on, light shafts off")
	check(int(default_rv.get("building_detail", -1)) >= 0, "default render values contain the effect switches")
	for k in sd.FX_NAMES:
		check((sd.FX_NAMES[k] as Array).size() >= 2, "Settings UI has a choice list for '%s'" % k)

	# Cost table per preset (model library + building budget).
	var lines: Array = []
	for q in 4:
		var c: Dictionary = KIT.preset_cost(q)
		check(int(c["model_types"]) == 24 and int(c["lod0_models"]) == 24 and int(c["lod0_tris"]) == total0 and int(c["lod1_tris"]) == total1, "cost table for %s: LOD0 %d tris / %d draw calls, LOD1 %d tris / %d draw calls" % [str(sd.QUALITY_NAMES[q]), int(c["lod0_tris"]), int(c["lod0_draw_calls"]), int(c["lod1_tris"]), int(c["lod1_draw_calls"])])
		lines.append("CHECK14 COST preset=%s building_lod=%d building_dist=%.0f lod0_types=%d lod1_types=%d lod0_tris=%d lod1_tris=%d lod0_draw_calls=%d lod1_draw_calls=%d" % [str(sd.QUALITY_NAMES[q]), int(c["building_lod"]), float(c["building_dist"]), int(c["lod0_models"]), int(c["lod1_models"]), int(c["lod0_tris"]), int(c["lod1_tris"]), int(c["lod0_draw_calls"]), int(c["lod1_draw_calls"])])
		print(lines[lines.size() - 1])

	# ------------------------------------------------------ placement test
	WaterIndex.clear()
	var wd = preload("res://scripts/world_detail.gd").new()
	wd.name = "WD"
	get_root().add_child(wd)
	await process_frame
	wd.set_night(0.0)
	wd.set_gfx_preset(2)
	# Three footprints around the origin: a house, a shop row and a mosque.
	var made := 0
	var cx_list := [-60.0, 0.0, 60.0]
	var tag_list := [{"building": "house"}, {"building": "commercial", "shop": "yes"}, {"amenity": "place_of_worship"}]
	for fi in 3:
		var cx: float = float(cx_list[fi])
		var g: Array = []
		for corner in [Vector2(cx - 6.0, -30.0), Vector2(cx + 6.0, -30.0), Vector2(cx + 6.0, -20.0), Vector2(cx - 6.0, -20.0)]:
			var ll := Geo.world_to_lat_lon(Vector3(corner.x, 0.0, corner.y))
			g.append(float(ll.x))
			g.append(float(ll.y))
		wd._b_features.append({"t": tag_list[fi], "g": g, "cx": cx, "cz": -25.0, "minx": cx - 6.0, "maxx": cx + 6.0, "minz": -30.0, "maxz": -20.0})
		made += 1
	wd._build_buildings(Vector3.ZERO)
	await process_frame
	var mm_nodes := 0
	var mm_instances := 0
	var draws_ok := true
	var shadow_ok := true
	if wd._b_node != null:
		for ch in wd._b_node.get_children():
			if ch is MultiMeshInstance3D:
				mm_nodes += 1
				mm_instances += ch.multimesh.instance_count
				var exp_draws := 0
				for s in ch.multimesh.mesh.get_surface_count():
					exp_draws += 1
				if exp_draws < 1 or exp_draws > 2:
					draws_ok = false
	var st: Dictionary = wd._b_last_stats
	check(int(st.get("buildings", 0)) == made and mm_instances == made, "3 footprints placed as MultiMesh instances (%d instances in %d MultiMesh nodes)" % [mm_instances, mm_nodes])
	check(draws_ok and mm_nodes <= made and int(st.get("building_draw_calls", 0)) <= mm_nodes * 2, "one MultiMesh per model type/LOD: %d nodes for %d buildings, %d draw calls (per-building boxes would need %d)" % [mm_nodes, made, int(st.get("building_draw_calls", 0)), made * 5])
	check(int(st.get("building_triangles", 0)) > 0 and int(st.get("lod0_instances", 0)) == 3, "near buildings use the detailed LOD0 (%d instances, %d triangles)" % [int(st.get("lod0_instances", 0)), int(st.get("building_triangles", 0))])
	check(wd._b_collider != null and wd._b_collider.get_child_count() == 3, "every placed building keeps one coarse box collider")
	# Water skip: mark a point as water and rebuild.
	WaterIndex.set_tile("test", [PackedVector2Array([Vector2(50.0, -40.0), Vector2(70.0, -40.0), Vector2(70.0, -10.0), Vector2(50.0, -10.0)])])
	wd._b_gfx_dirty = true
	wd._build_buildings(Vector3.ZERO)
	await process_frame
	check(int(wd._b_last_stats.get("buildings", 0)) == 2 and wd._b_water_skips >= 1, "building on water is skipped (%d built, %d water skips)" % [int(wd._b_last_stats.get("buildings", 0)), wd._b_water_skips])
	# Preset Low: only simple LOD1 far models, lower draw calls.
	wd.set_gfx_preset(0)
	wd._b_gfx_dirty = true
	wd._build_buildings(Vector3.ZERO)
	await process_frame
	check(int(wd._b_last_stats.get("lod0_instances", -1)) == 0 and int(wd._b_last_stats.get("lod1_instances", 0)) == 2, "Low preset uses only the simple LOD1 models (%d instances)" % int(wd._b_last_stats.get("lod1_instances", 0)))
	var night_mat: ShaderMaterial = KIT.opening_material(0.0)
	wd.set_night(1.0)
	check(absf(float(night_mat.get_shader_parameter("night")) - 1.0) < 0.001, "night reaches the building window shader")
	wd.queue_free()
	WaterIndex.clear()

	# ------------------------------------------------------ street trees/lamps
	var road_lat_lon: Array = []
	for wx in [-120.0, 120.0]:
		var ll2 := Geo.world_to_lat_lon(Vector3(wx, 0.0, 0.0))
		road_lat_lon.append({"lat": float(ll2.x), "lon": float(ll2.y)})
	var sd_node = preload("res://scripts/street_detail.gd").new()
	sd_node.name = "SD"
	get_root().add_child(sd_node)
	await process_frame
	sd_node.set_gfx_preset(2)
	sd_node.add_tile("t0", [{"tags": {"highway": "primary"}, "geometry": road_lat_lon}])
	sd_node.update(0.0, Vector3.ZERO, 0.0)
	await process_frame
	var trees_ok: bool = sd_node._trees_mi != null and sd_node._trees_mi.multimesh.instance_count > 0
	var min_off := INF
	if trees_ok:
		for p in sd_node._tree_points:
			# Road runs along Z = 0 (east-west); offset across the road is |z|.
			min_off = minf(min_off, absf((p as Vector3).z))
	check(trees_ok and min_off > Geo.road_width({"highway": "primary"}) * 0.5 + 1.0, "roadside trees are instanced in one MultiMesh (%d trees) and stay off the carriageway (nearest %.1f m from the centre line)" % [0 if not trees_ok else sd_node._trees_mi.multimesh.instance_count, min_off])
	check(sd_node.lamps_built > 0 and sd_node._halos != null and sd_node._shafts != null, "street lamps built with halo and light-shaft meshes (%d lamps)" % sd_node.lamps_built)
	sd_node.set_night(1.0)
	check(sd_node._shafts.visible and sd_node._halos.visible, "High preset at night shows lamp halos and light shafts")
	sd_node.set_gfx_preset(1)
	sd_node.set_night(1.0)
	check(not sd_node._shafts.visible and sd_node._halos.visible, "Medium preset at night keeps halos but hides light shafts")
	sd_node.set_night(0.0)
	check(not sd_node._halos.visible and not sd_node._shafts.visible, "day hides lamp halos and light shafts")
	sd_node.set_gfx_preset(0)
	sd_node.update(0.0, Vector3.ZERO, 0.0)
	await process_frame
	check(sd_node._trees_mi == null, "Low preset builds no roadside trees")
	sd_node.queue_free()

	# ------------------------------------------------------ atmosphere
	var atm = preload("res://scripts/atmosphere.gd").new()
	get_root().add_child(atm)
	await process_frame
	var rv_on: Dictionary = {"vignette": 1, "glow": 1}
	atm.apply_gfx(rv_on, 0.0)
	check(atm._vignette.visible and atm._flare.visible, "vignette and sun flare layers show when their switches are on")
	atm.apply_gfx({"vignette": 0, "glow": 0}, 0.0)
	check(not atm._vignette.visible and not atm._flare.visible, "vignette and sun flare hide when switched off")
	atm.apply_gfx({"vignette": 1, "glow": 1}, 1.0)
	check(atm._vignette.visible and not atm._flare.visible, "sun flare fades out at night")
	atm.queue_free()

	# ------------------------------------------------------ bus PBR
	var look = preload("res://scripts/bus_look.gd").new()
	get_root().add_child(look)
	await process_frame
	look.build([])
	look.apply_gfx({"bus_pbr": 1, "reflections": 1})
	var paint: StandardMaterial3D = look._mat["paint"]
	var glass: StandardMaterial3D = look._mat["glass"]
	check(paint.metallic > 0.5 and paint.roughness < 0.35 and paint.clearcoat_enabled and paint.rim_enabled, "bus paint has PBR clearcoat finish and reflection sheen (metallic %.2f, roughness %.2f)" % [paint.metallic, paint.roughness])
	check(glass.roughness < 0.08 and glass.metallic > 0.15, "bus glass has sharper gloss (roughness %.2f)" % glass.roughness)
	look.apply_gfx({"bus_pbr": 0, "reflections": 0})
	check(paint.metallic < 0.3 and not paint.clearcoat_enabled, "Low preset switches the bus paint PBR off")
	look.queue_free()

	print("CHECK14 MODELS " + " | ".join(rows))
	print("CHECK14 SUMMARY checks=%d pass=%d fails=%d" % [checks, checks - fails, fails])
	quit(1 if fails > 0 else 0)
