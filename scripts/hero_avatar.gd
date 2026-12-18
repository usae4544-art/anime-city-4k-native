extends Node3D
class_name HeroAvatar

var model_root: Node3D = null
var skeleton: Skeleton3D = null
var anim_player: AnimationPlayer = null
var weapon_attach: BoneAttachment3D = null
var weapon_holder: Node3D = null
var _current_clip: String = ""
var _fallback_clip: String = ""
var _loaded_path: String = ""
var _equipped_weapon: String = ""

static var _weapon_cache: Dictionary = {}

func load_hero_model(model_path: String) -> void:
	if model_path == _loaded_path and model_root != null:
		return
	_loaded_path = model_path
	_current_clip = ""
	if model_root != null:
		model_root.queue_free()
		model_root = null
	skeleton = null
	anim_player = null
	weapon_attach = null
	weapon_holder = null

	var res := load(model_path)
	if res is PackedScene:
		model_root = res.instantiate()
		add_child(model_root)
		_normalize_instance_height(model_root, 1.85)
		_setup_rig_and_shadows(model_root)
	else:
		_build_fallback_capsule()

func _normalize_instance_height(root: Node3D, target_h: float) -> void:
	var min_y := 1e9
	var max_y := -1e9
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D and node.mesh != null:
			var aabb: AABB = node.mesh.get_aabb()
			var xf: Transform3D = root.global_transform.affine_inverse() * node.global_transform
			for i in 8:
				var pt := xf * aabb.get_endpoint(i)
				min_y = minf(min_y, pt.y)
				max_y = maxf(max_y, pt.y)
	var h := max_y - min_y
	if h > 0.01 and (h < 1.2 or h > 2.3):
		var s := target_h / h
		root.scale = Vector3.ONE * s
		root.position.y = -min_y * s
	elif min_y < 1e8 and absf(min_y) > 0.06:
		root.position.y = -min_y

	if not _equipped_weapon.is_empty():
		var w := _equipped_weapon
		_equipped_weapon = ""
		equip_weapon(w)

func _build_fallback_capsule() -> void:
	var m := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.75
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.22, 0.74, 0.98)
	mat.metallic = 0.2
	mat.roughness = 0.35
	m.mesh = cap
	m.material_override = mat
	m.position.y = 0.88
	model_root = Node3D.new()
	model_root.add_child(m)
	add_child(model_root)

func _setup_rig_and_shadows(root: Node) -> void:
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if node is MeshInstance3D:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var skels := root.find_children("*", "Skeleton3D", true, false)
	if not skels.is_empty() and skels[0] is Skeleton3D:
		skeleton = skels[0] as Skeleton3D
		var bname := "ForeArm.R"
		if skeleton.find_bone(bname) == -1:
			# Fallback for Sophia FBX Mixamo bone naming
			for cand in ["RightForeArm", "mixamorig:RightHand", "RightHand", "hand_r"]:
				if skeleton.find_bone(cand) != -1:
					bname = cand
					break
		if skeleton.find_bone(bname) != -1:
			weapon_attach = BoneAttachment3D.new()
			weapon_attach.bone_name = bname
			skeleton.add_child(weapon_attach)
			weapon_holder = Node3D.new()
			weapon_holder.position = Vector3(0.0, 0.16, 0.04)
			weapon_holder.rotation_degrees = Vector3(90.0, 0.0, 0.0)
			weapon_attach.add_child(weapon_holder)

	var anims := root.find_children("*", "AnimationPlayer", true, false)
	if not anims.is_empty() and anims[0] is AnimationPlayer:
		anim_player = anims[0] as AnimationPlayer
		var list := anim_player.get_animation_list()
		if not list.is_empty():
			_fallback_clip = list[0]
		for aname in list:
			var a := anim_player.get_animation(aname)
			if a != null:
				if aname in ["Idle", "Walk", "Run", "Drive", "Aim"] or list.size() == 1:
					a.loop_mode = Animation.LOOP_LINEAR
				else:
					a.loop_mode = Animation.LOOP_NONE
		play_state("Idle")

func equip_weapon(weapon_id: String) -> void:
	if weapon_id == _equipped_weapon:
		return
	_equipped_weapon = weapon_id
	if weapon_holder == null:
		return
	for ch in weapon_holder.get_children():
		ch.queue_free()
	var cfg: Dictionary = GameState.WEAPONS.get(weapon_id, {})
	var mpath: String = str(cfg.get("model", ""))
	if mpath.is_empty():
		return
	if not _weapon_cache.has(mpath):
		_weapon_cache[mpath] = load(mpath)
	var wres = _weapon_cache[mpath]
	if wres is PackedScene:
		var inst := (wres as PackedScene).instantiate()
		inst.scale = Vector3.ONE * 0.72
		weapon_holder.add_child(inst)

func play_state(clip_name: String) -> void:
	if anim_player == null:
		return
	var target := clip_name
	if not anim_player.has_animation(target):
		if anim_player.has_animation("Idle"):
			target = "Idle"
		elif not _fallback_clip.is_empty():
			target = _fallback_clip
		else:
			return
	if target == _current_clip and anim_player.is_playing():
		return
	_current_clip = target
	anim_player.play(target, 0.16)
