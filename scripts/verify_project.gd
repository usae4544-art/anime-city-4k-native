extends SceneTree

func _init() -> void:
	var gs_script: GDScript = load("res://scripts/game_state.gd")
	var gs: Node = gs_script.new()

	# 1. Verify all 19 Heroes, 3 Weapons GLBs, 4 Vehicle GLBs, and Scenery/Billboards exist in project
	assert(gs.HEROES.size() == 19, "Expected 19 4K Heroes")
	var missing := []
	for h in gs.HEROES:
		var p: String = str(h["model"])
		if not ResourceLoader.exists(p):
			missing.append(p)
	for wk in ["glock", "ak47", "mp40"]:
		var wp: String = str(gs.WEAPONS[wk]["model"])
		if not ResourceLoader.exists(wp):
			missing.append(wp)
	for vk in ["corvette", "sedan", "sport", "cascavel"]:
		var vp: String = str(gs.VEHICLES[vk]["model"])
		if not ResourceLoader.exists(vp):
			missing.append(vp)
	for ep in [
		"res://assets/4k/city_sf.glb",
		"res://assets/4k/env_fir_tree.glb",
		"res://assets/4k/env_grass.glb",
		"res://assets/4k/prop_light_pack.glb",
		"res://assets/4k/prop_phone.glb",
		"res://assets/4k/prop_laptop.glb",
		"res://assets/4k/prop_vending.glb",
		"res://assets/images/banner_anime.jpg",
		"res://assets/images/banner_candy.jpg",
	]:
		if not ResourceLoader.exists(ep):
			missing.append(ep)

	if not missing.is_empty():
		printerr("MISSING 4K ASSETS: ", missing)
		quit(1)
		return

	# 2. Verify collision & ramp physics
	var b: Dictionary = gs.CITY_BUILDINGS[0]
	var col_pos: Vector2 = gs.resolve_building_collisions(float(b["x"]), float(b["z"]), 0.55)
	assert(absf(col_pos.x - float(b["x"])) >= float(b["w"]) * 0.45 or absf(col_pos.y - float(b["z"])) >= float(b["d"]) * 0.45)
	assert(gs.get_ground_height_at(0.0, 0.0) == 0.0)
	assert(gs.get_ground_height_at(0.0, -32.0) > 1.0)

	print("=== GODOT 4K NATIVE ASSET & PHYSICS CHECK PASSED: 19 Heroes + Vehicles + Weapons + Scenery ===")
	gs.free()
	quit(0)
