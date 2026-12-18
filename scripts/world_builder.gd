extends Node3D
class_name WorldBuilder

var window_mats: Array[StandardMaterial3D] = []
var street_lights: Array[OmniLight3D] = []
var lamp_bulb_mats: Array[StandardMaterial3D] = []
var clouds: Array[Dictionary] = []

func build_world(root: Node3D) -> void:
	_build_ground_and_roads(root)
	_build_skyscrapers(root)
	_build_billboards(root)
	_build_street_lamps(root)
	_build_ramps(root)
	_build_mountains_ocean_clouds(root)
	_load_4k_blender_scenery(root)

func _make_window_tex(accent: Color) -> ImageTexture:
	var img := Image.create(256, 512, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.09, 0.13, 0.21))
	for y in range(16, 494, 34):
		for x in range(14, 240, 38):
			var lit := ((x * 7 + y * 13) % 5) != 0
			var c := accent if lit else Color(0.05, 0.07, 0.13)
			img.fill_rect(Rect2i(x, y, 26, 20), c)
	return ImageTexture.create_from_image(img)

func _make_asphalt_tex() -> ImageTexture:
	var img := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.16, 0.19, 0.25))
	# Crisp asphalt grain + road grid lines
	for i in 6500:
		var gx := (i * 193) % 512
		var gy := (i * 317) % 512
		var v := 0.13 + float((i * 29) % 10) * 0.008
		img.set_pixel(gx, gy, Color(v, v + 0.02, v + 0.05))
	for x in range(0, 512, 64):
		img.fill_rect(Rect2i(x, 0, 2, 512), Color(0.22, 0.27, 0.35))
		img.fill_rect(Rect2i(0, x, 512, 2), Color(0.22, 0.27, 0.35))
	return ImageTexture.create_from_image(img)

func _build_ground_and_roads(root: Node3D) -> void:
	var ground_tex := _make_asphalt_tex()
	var gmat := StandardMaterial3D.new()
	gmat.albedo_texture = ground_tex
	gmat.uv1_scale = Vector3(14.0, 14.0, 1.0)
	gmat.roughness = 0.85

	var gmesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = GameState.WORLD_RADIUS + 4.0
	cyl.bottom_radius = GameState.WORLD_RADIUS + 4.0
	cyl.height = 0.8
	cyl.radial_segments = 64
	gmesh.mesh = cyl
	gmesh.material_override = gmat
	gmesh.position.y = -0.4
	gmesh.receive_shadow = true
	root.add_child(gmesh)

	var road_mat := StandardMaterial3D.new()
	road_mat.albedo_color = Color(0.08, 0.11, 0.17)
	road_mat.roughness = 0.72

	for is_ns in [true, false]:
		var road := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(18.0, GameState.WORLD_RADIUS * 1.85) if is_ns else Vector2(GameState.WORLD_RADIUS * 1.85, 18.0)
		road.mesh = pm
		road.material_override = road_mat
		road.position.y = 0.02
		road.receive_shadow = true
		root.add_child(road)

		var stripe_mat := StandardMaterial3D.new()
		stripe_mat.albedo_color = Color(0.98, 0.82, 0.25)
		stripe_mat.emission_enabled = true
		stripe_mat.emission = Color(0.95, 0.75, 0.15)
		stripe_mat.emission_energy_multiplier = 0.4
		for p in range(-90, 95, 12):
			if abs(p) < 10:
				continue
			var st := MeshInstance3D.new()
			var sm := PlaneMesh.new()
			sm.size = Vector2(0.45, 5.2) if is_ns else Vector2(5.2, 0.45)
			st.mesh = sm
			st.material_override = stripe_mat
			st.position = Vector3(0.0 if is_ns else float(p), 0.035, float(p) if is_ns else 0.0)
			root.add_child(st)

	# Glowing Central Plaza Circle
	var plaza_mat := StandardMaterial3D.new()
	plaza_mat.albedo_color = Color(0.11, 0.23, 0.54)
	plaza_mat.emission_enabled = true
	plaza_mat.emission = Color(0.02, 0.52, 0.82)
	plaza_mat.emission_energy_multiplier = 0.35
	var plaza := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 10.5
	pcyl.bottom_radius = 10.5
	pcyl.height = 0.05
	plaza.mesh = pcyl
	plaza.material_override = plaza_mat
	plaza.position.y = 0.025
	root.add_child(plaza)

func _build_skyscrapers(root: Node3D) -> void:
	for b in GameState.CITY_BUILDINGS:
		var col: Color = b["col"]
		var tex := _make_window_tex(col)
		var wmat := StandardMaterial3D.new()
		wmat.albedo_texture = tex
		wmat.emission_enabled = true
		wmat.emission_texture = tex
		wmat.emission = Color.WHITE
		wmat.emission_energy_multiplier = 0.28
		wmat.roughness = 0.42
		wmat.metallic = 0.25
		window_mats.append(wmat)

		var bm := MeshInstance3D.new()
		var box := BoxMesh.new()
		var bw := float(b["w"])
		var bh := float(b["h"])
		var bd := float(b["d"])
		box.size = Vector3(bw, bh, bd)
		bm.mesh = box
		bm.material_override = wmat
		bm.position = Vector3(float(b["x"]), bh * 0.5, float(b["z"]))
		bm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		bm.receive_shadow = true
		root.add_child(bm)

		var trim := MeshInstance3D.new()
		var tbox := BoxMesh.new()
		tbox.size = Vector3(bw + 0.55, 0.7, bd + 0.55)
		var tmat := StandardMaterial3D.new()
		tmat.albedo_color = col
		tmat.emission_enabled = true
		tmat.emission = col
		tmat.emission_energy_multiplier = 1.15
		trim.mesh = tbox
		trim.material_override = tmat
		trim.position = Vector3(float(b["x"]), bh + 0.35, float(b["z"]))
		root.add_child(trim)

func _build_billboards(root: Node3D) -> void:
	var specs := [
		{"x": -16.5, "z": -18.0, "ry": 22.0, "tex": "res://assets/images/banner_anime.jpg"},
		{"x": 16.5, "z": -18.0, "ry": -22.0, "tex": "res://assets/images/banner_candy.jpg"},
	]
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.18, 0.23, 0.31)
	pole_mat.metallic = 0.65

	for sp in specs:
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.22
		pm.bottom_radius = 0.25
		pm.height = 6.2
		pole.mesh = pm
		pole.material_override = pole_mat
		pole.position = Vector3(float(sp["x"]), 3.1, float(sp["z"]))
		root.add_child(pole)

		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color.WHITE
		if ResourceLoader.exists(sp["tex"]):
			var t := load(sp["tex"])
			if t is Texture2D:
				bmat.albedo_texture = t
				bmat.emission_enabled = true
				bmat.emission_texture = t
				bmat.emission = Color.WHITE
				bmat.emission_energy_multiplier = 0.45
		window_mats.append(bmat)

		var board := MeshInstance3D.new()
		var bx := BoxMesh.new()
		bx.size = Vector3(6.8, 4.4, 0.3)
		board.mesh = bx
		board.material_override = bmat
		board.position = Vector3(float(sp["x"]), 6.4, float(sp["z"]))
		board.rotation_degrees.y = float(sp["ry"])
		root.add_child(board)

func _build_street_lamps(root: Node3D) -> void:
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.12, 0.16, 0.22)
	pole_mat.metallic = 0.7

	var positions := [
		Vector2(-11, -18), Vector2(11, -18), Vector2(-11, 18), Vector2(11, 18),
		Vector2(-11, -44), Vector2(11, -44), Vector2(-11, 44), Vector2(11, 44),
		Vector2(-44, -11), Vector2(44, -11), Vector2(-44, 11), Vector2(44, 11),
	]
	for idx in positions.size():
		var lp: Vector2 = positions[idx]
		var pole := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.14
		pm.bottom_radius = 0.22
		pm.height = 6.2
		pole.mesh = pm
		pole.material_override = pole_mat
		pole.position = Vector3(lp.x, 3.1, lp.y)
		root.add_child(pole)

		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color(1.0, 0.94, 0.55)
		bmat.emission_enabled = true
		bmat.emission = Color(0.99, 0.80, 0.18)
		bmat.emission_energy_multiplier = 0.5
		lamp_bulb_mats.append(bmat)

		var bulb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.84
		bulb.mesh = sm
		bulb.material_override = bmat
		bulb.position = Vector3(lp.x, 6.4, lp.y)
		root.add_child(bulb)

		if idx < 8:
			var om := OmniLight3D.new()
			om.position = Vector3(lp.x, 6.0, lp.y)
			om.light_color = Color(1.0, 0.88, 0.52)
			om.light_energy = 0.0
			om.omni_range = 24.0
			om.shadow_enabled = false
			root.add_child(om)
			street_lights.append(om)

func _build_ramps(root: Node3D) -> void:
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.96, 0.62, 0.05)
	rmat.emission_enabled = true
	rmat.emission = Color(0.75, 0.35, 0.02)
	rmat.emission_energy_multiplier = 0.3
	rmat.roughness = 0.38

	for r in GameState.STUNT_RAMPS:
		var rm := MeshInstance3D.new()
		var box := BoxMesh.new()
		var rw := float(r["w"])
		var rl := float(r["l"])
		var rh := float(r["h"])
		box.size = Vector3(rw, 0.42, rl)
		rm.mesh = box
		rm.material_override = rmat
		rm.position = Vector3(float(r["x"]), rh * 0.42, float(r["z"]))
		var slope := atan2(rh, rl)
		var d: String = str(r["dir"])
		if d == "north":
			rm.rotation.x = slope
		elif d == "west":
			rm.rotation.y = PI * 0.5
			rm.rotation.x = slope
		elif d == "east":
			rm.rotation.y = -PI * 0.5
			rm.rotation.x = slope
		root.add_child(rm)

func _build_mountains_ocean_clouds(root: Node3D) -> void:
	# Coastal Blue Ocean surrounding City Island
	var omat := StandardMaterial3D.new()
	omat.albedo_color = Color(0.03, 0.32, 0.56)
	omat.metallic = 0.55
	omat.roughness = 0.16
	var ocean := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = 480.0
	om.bottom_radius = 480.0
	om.height = 0.2
	ocean.mesh = om
	ocean.material_override = omat
	ocean.position.y = -0.95
	root.add_child(ocean)

	# Distant Mountains
	var mmat := StandardMaterial3D.new()
	mmat.albedo_color = Color(0.19, 0.24, 0.32)
	mmat.roughness = 0.9
	for i in 20:
		var a := (float(i) / 20.0) * TAU
		var dist := GameState.WORLD_RADIUS + 46.0 + float(i % 3) * 14.0
		var h := 26.0 + float(i % 4) * 10.0
		var mtn := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.8
		cm.bottom_radius = 15.0 + float(i % 3) * 4.0
		cm.height = h
		cm.radial_segments = 6
		mtn.mesh = cm
		mtn.material_override = mmat
		mtn.position = Vector3(cos(a) * dist, h * 0.45, sin(a) * dist)
		root.add_child(mtn)

	# Soft Drifting Clouds
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(1.0, 1.0, 1.0, 0.78)
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for i in 12:
		var cg := Node3D.new()
		var ang := (float(i) / 12.0) * TAU
		var rad := 78.0 + float(i % 4) * 18.0
		cg.position = Vector3(cos(ang) * rad, 38.0 + float(i % 3) * 6.0, sin(ang) * rad)
		for k in 3:
			var p := MeshInstance3D.new()
			var sp := SphereMesh.new()
			sp.radius = 4.2 - float(k) * 0.7
			sp.height = (4.2 - float(k) * 0.7) * 1.4
			p.mesh = sp
			p.material_override = cmat
			p.position = Vector3((k - 1) * 3.5, float(k % 2) * 1.1, 0.0)
			p.scale = Vector3(1.5, 0.7, 1.0)
			cg.add_child(p)
		root.add_child(cg)
		clouds.append({"node": cg, "ang": ang, "rad": rad, "spd": 0.015 + float(i % 3) * 0.004})

func _load_4k_blender_scenery(root: Node3D) -> void:
	# 1. Douglas Fir 4K Bark Forest Perimeter
	if ResourceLoader.exists("res://assets/4k/env_fir_tree.glb"):
		var tres := load("res://assets/4k/env_fir_tree.glb")
		if tres is PackedScene:
			for i in 22:
				var ang := (float(i) / 22.0) * TAU + 0.14
				var rad := 93.0 + float(i % 3) * 4.5
				var tx := cos(ang) * rad
				var tz := sin(ang) * rad
				if absf(tx) < 12.0 or absf(tz) < 12.0:
					continue
				var t := (tres as PackedScene).instantiate()
				t.position = Vector3(tx, 0.0, tz)
				t.rotation.y = float(i) * 1.1
				root.add_child(t)

	# 2. Park Grass Tufts
	if ResourceLoader.exists("res://assets/4k/env_grass.glb"):
		var gres := load("res://assets/4k/env_grass.glb")
		if gres is PackedScene:
			for i in 26:
				var ang := (float(i) / 26.0) * TAU
				var rad := 85.0 + float(i % 4) * 3.6
				var gx := cos(ang) * rad
				var gz := sin(ang) * rad
				if absf(gx) < 12.0 or absf(gz) < 12.0:
					continue
				var g := (gres as PackedScene).instantiate()
				g.position = Vector3(gx, 0.0, gz)
				g.rotation.y = float(i) * 0.8
				root.add_child(g)

	# 3. LightPack Lamps near Downtown Plaza
	if ResourceLoader.exists("res://assets/4k/prop_light_pack.glb"):
		var lres := load("res://assets/4k/prop_light_pack.glb")
		if lres is PackedScene:
			for p in [Vector2(-11.5, -18.5), Vector2(11.5, -18.5), Vector2(-11.5, 18.5), Vector2(11.5, 18.5)]:
				var l := (lres as PackedScene).instantiate()
				l.position = Vector3(p.x, 0.0, p.y)
				root.add_child(l)

	# 4. Cyber Lounge Tables (Dell Laptop + Studio Headphones + Vending Machines)
	var desk_mat := StandardMaterial3D.new()
	desk_mat.albedo_color = Color(0.11, 0.16, 0.25)
	desk_mat.metallic = 0.55
	desk_mat.roughness = 0.35
	for dx in [-13.5, 13.5]:
		var desk := MeshInstance3D.new()
		var dbox := BoxMesh.new()
		dbox.size = Vector3(1.6, 0.92, 1.0)
		desk.mesh = dbox
		desk.material_override = desk_mat
		desk.position = Vector3(dx, 0.46, -16.8)
		root.add_child(desk)

	if ResourceLoader.exists("res://assets/4k/prop_laptop.glb"):
		var lap_res := load("res://assets/4k/prop_laptop.glb")
		if lap_res is PackedScene:
			var lap := (lap_res as PackedScene).instantiate()
			lap.position = Vector3(-13.5, 1.05, -16.8)
			lap.rotation_degrees.y = 28.0
			root.add_child(lap)

	if ResourceLoader.exists("res://assets/4k/prop_phone.glb"):
		var ph_res := load("res://assets/4k/prop_phone.glb")
		if ph_res is PackedScene:
			var ph := (ph_res as PackedScene).instantiate()
			ph.position = Vector3(13.5, 0.95, -16.8)
			ph.rotation_degrees.y = -32.0
			root.add_child(ph)

	if ResourceLoader.exists("res://assets/4k/prop_vending.glb"):
		var vr := load("res://assets/4k/prop_vending.glb")
		if vr is PackedScene:
			for vspot in [Vector3(-13.5, 0.0, -13.5), Vector3(13.5, 0.0, -13.5)]:
				var vm := (vr as PackedScene).instantiate()
				vm.position = vspot
				vm.rotation_degrees.y = 45.0 if vspot.x < 0.0 else -45.0
				root.add_child(vm)

	# 5. San Francisco High-Detail Coastal Skyline across Northern Waterfront
	if ResourceLoader.exists("res://assets/4k/city_sf.glb"):
		var sf_res := load("res://assets/4k/city_sf.glb")
		if sf_res is PackedScene:
			var sf := (sf_res as PackedScene).instantiate()
			sf.position = Vector3(0.0, -0.4, -158.0)
			root.add_child(sf)

func animate_clouds(delta: float) -> void:
	for c in clouds:
		c["ang"] = float(c["ang"]) + float(c["spd"]) * delta
		var a := float(c["ang"])
		var r := float(c["rad"])
		var n: Node3D = c["node"]
		n.position.x = cos(a) * r
		n.position.z = sin(a) * r
		n.rotation.y = -a

func set_lighting_intensity(window_glow: float, lamp_energy: float) -> void:
	for m in window_mats:
		m.emission_energy_multiplier = window_glow
	for bm in lamp_bulb_mats:
		bm.emission_energy_multiplier = 0.4 + lamp_energy * 0.4
	for ol in street_lights:
		ol.light_energy = lamp_energy
		ol.visible = lamp_energy > 0.05
