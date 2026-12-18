extends Node3D
class_name VehicleEntity

var veh_id: String = ""
var kind: String = "sedan"
var cfg: Dictionary = {}
var speed: float = 0.0
var vel_y: float = 0.0
var yaw: float = 0.0
var turret_yaw: float = 0.0
var cannon_cd: float = 0.0
var driver_id: String = ""

var model_holder: Node3D = null
var turret_pivot: Node3D = null
var seat_mount: Node3D = null
var left_spot: SpotLight3D = null
var right_spot: SpotLight3D = null
var under_glow_mat: StandardMaterial3D = null

func setup(p_id: String, p_kind: String, start_pos: Vector3, start_yaw: float) -> void:
	veh_id = p_id
	kind = p_kind
	cfg = GameState.VEHICLES.get(kind, GameState.VEHICLES["sedan"])
	position = start_pos
	yaw = start_yaw
	turret_yaw = start_yaw
	rotation.y = yaw
	_build_visual()

func _build_visual() -> void:
	model_holder = Node3D.new()
	add_child(model_holder)

	seat_mount = Node3D.new()
	seat_mount.position = Vector3(0.0, 2.05 if cfg.get("armed", false) else 0.7, 0.0)
	add_child(seat_mount)

	var mpath: String = str(cfg.get("model", ""))
	if not mpath.is_empty() and ResourceLoader.exists(mpath):
		var res := load(mpath)
		if res is PackedScene:
			var inst := (res as PackedScene).instantiate()
			model_holder.add_child(inst)
			for m in inst.find_children("*", "MeshInstance3D", true, false):
				if m is MeshInstance3D:
					m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		else:
			_build_procedural_shell()
	elif kind == "tank":
		_build_panzer_tank()
	else:
		_build_procedural_shell()

	# Glowing underbody neon pad
	var neon_col: Color = cfg.get("neon", Color(0.22, 0.74, 0.98))
	under_glow_mat = StandardMaterial3D.new()
	under_glow_mat.albedo_color = Color(neon_col.r, neon_col.g, neon_col.b, 0.42)
	under_glow_mat.emission_enabled = true
	under_glow_mat.emission = neon_col
	under_glow_mat.emission_energy_multiplier = 1.6
	under_glow_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	under_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var pad := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.4, 5.1)
	pad.mesh = pm
	pad.material_override = under_glow_mat
	pad.position.y = 0.04
	add_child(pad)

	# Dual Real Mobile SpotLight3D Headlights (activated when player drives or at Night)
	var head_z := 2.45 if bool(cfg.get("armed", false)) else 2.2
	left_spot = _make_headlight(Vector3(-0.7, 0.72, head_z))
	right_spot = _make_headlight(Vector3(0.7, 0.72, head_z))
	add_child(left_spot)
	add_child(right_spot)
	set_headlights(0.0)

func _make_headlight(pos: Vector3) -> SpotLight3D:
	var sp := SpotLight3D.new()
	sp.position = pos
	sp.rotation_degrees = Vector3(-6.0, 180.0, 0.0)
	sp.light_color = Color(1.0, 0.96, 0.80)
	sp.light_energy = 0.0
	sp.spot_range = 34.0
	sp.spot_angle = 36.0
	sp.spot_attenuation = 1.3
	sp.shadow_enabled = false
	return sp

func set_headlights(energy: float) -> void:
	if left_spot:
		left_spot.light_energy = energy
		left_spot.visible = energy > 0.05
	if right_spot:
		right_spot.light_energy = energy
		right_spot.visible = energy > 0.05
	if under_glow_mat:
		under_glow_mat.emission_energy_multiplier = 1.2 + energy * 0.45

func _build_procedural_shell() -> void:
	var b := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2.0, 1.0, 4.5)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cfg.get("neon", Color(0.15, 0.35, 0.85))
	mat.metallic = 0.75
	mat.roughness = 0.22
	b.mesh = box
	b.material_override = mat
	b.position.y = 0.65
	model_holder.add_child(b)

func _build_panzer_tank() -> void:
	var armor := StandardMaterial3D.new()
	armor.albedo_color = Color(0.24, 0.36, 0.12)
	armor.metallic = 0.45
	armor.roughness = 0.48

	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.13, 0.17)
	dark.metallic = 0.65
	dark.roughness = 0.55

	var hull := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(3.2, 1.15, 5.2)
	hull.mesh = hm
	hull.material_override = armor
	hull.position.y = 0.86
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	model_holder.add_child(hull)

	for tx in [-1.65, 1.65]:
		var tr := MeshInstance3D.new()
		var tm := BoxMesh.new()
		tm.size = Vector3(0.68, 0.96, 5.5)
		tr.mesh = tm
		tr.material_override = dark
		tr.position = Vector3(tx, 0.48, 0.0)
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		model_holder.add_child(tr)

	turret_pivot = Node3D.new()
	turret_pivot.position = Vector3(0.0, 1.74, -0.1)
	model_holder.add_child(turret_pivot)

	var thead := MeshInstance3D.new()
	var thm := BoxMesh.new()
	thm.size = Vector3(2.15, 0.84, 2.55)
	thead.mesh = thm
	thead.material_override = armor
	thead.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	turret_pivot.add_child(thead)

	var barrel := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.16
	bm.bottom_radius = 0.21
	bm.height = 3.9
	barrel.mesh = bm
	barrel.material_override = dark
	barrel.rotation_degrees.x = 90.0
	barrel.position = Vector3(0.0, 0.05, 2.45)
	barrel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	turret_pivot.add_child(barrel)

	var muzzle := MeshInstance3D.new()
	var mm := CylinderMesh.new()
	mm.top_radius = 0.25
	mm.bottom_radius = 0.25
	mm.height = 0.36
	muzzle.mesh = mm
	muzzle.material_override = armor
	muzzle.rotation_degrees.x = 90.0
	muzzle.position = Vector3(0.0, 0.05, 4.35)
	turret_pivot.add_child(muzzle)

	seat_mount.position = Vector3(0.0, 2.22, -0.2)

func step_physics(delta: float, throttle: float, steer: float, cam_yaw: float, is_driven: bool) -> void:
	cannon_cd = maxf(0.0, cannon_cd - delta)
	var max_spd := float(cfg.get("max_speed", 30.0))
	var rev_spd := float(cfg.get("rev_speed", 12.0))
	var accel := float(cfg.get("accel", 22.0))
	var turn_rate := float(cfg.get("turn_rate", 2.5))
	var rad := float(cfg.get("radius", 2.1))

	if is_driven:
		if absf(throttle) > 0.08:
			var tgt := max_spd * throttle if throttle > 0.0 else rev_spd * throttle
			speed = move_toward(speed, tgt, accel * delta)
		else:
			speed = move_toward(speed, 0.0, 18.0 * delta)
		if absf(speed) > 0.6:
			var dir_sign := 1.0 if speed >= 0.0 else -1.0
			yaw -= steer * turn_rate * dir_sign * delta
	else:
		speed = move_toward(speed, 0.0, 14.0 * delta)

	var nx := position.x + sin(yaw) * speed * delta
	var nz := position.z + cos(yaw) * speed * delta
	var resolved := GameState.resolve_building_collisions(nx, nz, rad)
	if resolved.distance_to(Vector2(nx, nz)) > 0.05:
		speed *= 0.25
	position.x = resolved.x
	position.z = resolved.y

	var floor_y := GameState.get_ground_height_at(position.x, position.z)
	if position.y <= floor_y + 0.05 and floor_y > 0.15 and absf(speed) > 10.0:
		vel_y = maxf(vel_y, absf(speed) * 0.26)
	vel_y -= 22.0 * delta
	position.y += vel_y * delta
	if position.y <= floor_y:
		position.y = floor_y
		vel_y = 0.0

	if is_driven and kind == "tank":
		var tgt_turret := cam_yaw + PI
		var diff := wrapf(tgt_turret - turret_yaw, -PI, PI)
		turret_yaw += diff * minf(1.0, delta * 6.0)

	rotation.y = yaw
	if model_holder != null:
		# Subtle suspension roll & pitch during cornering/braking
		var target_roll := clampf(steer * (speed / maxf(max_spd, 1.0)) * 0.06, -0.07, 0.07)
		model_holder.rotation.z = lerpf(model_holder.rotation.z, target_roll if is_driven else 0.0, minf(1.0, delta * 8.0))
	if turret_pivot != null:
		turret_pivot.rotation.y = turret_yaw - yaw
