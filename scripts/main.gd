extends Node3D

const HeroAvatarScript = preload("res://scripts/hero_avatar.gd")
const VehicleEntityScript = preload("res://scripts/vehicle_controller.gd")
const WorldBuilderScript = preload("res://scripts/world_builder.gd")
const SfxSynthScript = preload("res://scripts/sfx_synth.gd")
const NetRelayScript = preload("res://scripts/net_relay.gd")
const RadarControlScript = preload("res://scripts/radar_control.gd")

enum LightMode { DAY, SUNSET, NIGHT }

var world_root: Node3D
var world_builder: WorldBuilder
var sfx: SfxSynth
var net_relay: NetRelay
var world_env: WorldEnvironment
var sky_mat: ProceduralSkyMaterial
var sun_light: DirectionalLight3D
var cam: Camera3D

# Player state
var screen_mode: String = "lobby" # lobby | playing
var player_avatar: HeroAvatar
var player_pos: Vector3 = Vector3(0.0, 0.0, 6.0)
var player_vel: Vector3 = Vector3.ZERO
var player_yaw: float = 0.0
var player_hp: float = 135.0
var player_max_hp: float = 135.0
var weapon_id: String = "glock"
var fire_cd: float = 0.0
var elapsed: float = 0.0

var driving_veh: VehicleEntity = null
var near_veh: VehicleEntity = null

# Camera & Touch Controls
var cam_yaw: float = 0.0
var cam_pitch: float = 0.34
var shake_timer: float = 0.0
var _joy_touch_idx: int = -1
var _joy_origin: Vector2 = Vector2.ZERO
var _joy_vec: Vector2 = Vector2.ZERO
var _cam_touch_idx: int = -1
var _cam_last: Vector2 = Vector2.ZERO
var _hold_fire: bool = false
var _net_timer: float = 0.0
var _unread_chat: int = 0

# World entities
var vehicles: Array[VehicleEntity] = []
var bots: Array[Dictionary] = []
var crates: Array[Dictionary] = []
var projectiles: Array[Dictionary] = []
var particles: Array[Dictionary] = []
var remotes: Dictionary = {} # peer_id -> Dictionary

# Lighting
var light_mode: int = LightMode.DAY

# UI Refs
var ui_layer: CanvasLayer
var lobby_panel: Control
var hud_panel: Control
var lbl_hero_title: Label
var lbl_hero_sub: Label
var btn_quality: Button
var btn_play_solo: Button
var btn_play_public: Button
var btn_play_private: Button
var room_input: LineEdit
var lbl_net_lobby: Label

var lbl_hp: Label
var bar_hp: ProgressBar
var lbl_coins: Label
var lbl_mission: Label
var lbl_speed: Label
var lbl_online: Label
var lbl_toast: Label
var _toast_timer: float = 0.0

var btn_fire: Button
var btn_jump: Button
var btn_drive: Button
var btn_weapon: Button
var btn_light: Button
var btn_chat_toggle: Button
var chat_drawer: PanelContainer
var chat_log: RichTextLabel
var chat_input: LineEdit
var radar: RadarControl
var joy_visual: Control

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if screen_mode == "playing" and what == NOTIFICATION_WM_GO_BACK_REQUEST:
			_back_to_lobby()
		else:
			get_tree().quit()

func _ready() -> void:
	get_tree().set_auto_accept_quit(false)
	_setup_environment_and_lights()
	sfx = SfxSynthScript.new()
	add_child(sfx)
	net_relay = NetRelayScript.new()
	add_child(net_relay)
	net_relay.message_received.connect(_on_net_message)
	net_relay.status_changed.connect(_on_net_status)

	world_root = Node3D.new()
	add_child(world_root)
	world_builder = WorldBuilderScript.new()
	world_root.add_child(world_builder)
	world_builder.build_world(world_root)

	_spawn_vehicles()
	_spawn_bots()
	_spawn_crates()
	_spawn_player()
	_build_native_ui()
	_apply_lighting(LightMode.DAY)
	_apply_quality_settings()
	_refresh_lobby_hero_ui()

func _setup_environment_and_lights() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.78
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.15
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.14
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0022

	world_env = WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	sun_light = DirectionalLight3D.new()
	sun_light.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 160.0
	sun_light.shadow_bias = 0.04
	add_child(sun_light)

	cam = Camera3D.new()
	cam.fov = 62.0
	cam.far = 650.0
	add_child(cam)

func _apply_quality_settings() -> void:
	var ultra := GameState.quality_ultra
	sun_light.shadow_enabled = true
	world_env.environment.glow_enabled = ultra
	get_viewport().msaa_3d = Viewport.MSAA_2X if ultra else Viewport.MSAA_DISABLED
	get_viewport().scaling_3d_scale = 1.0 if ultra else 0.80
	if btn_quality != null:
		btn_quality.text = "✨ QUALITY: ULTRA 4K" if ultra else "⚡ QUALITY: 60 FPS SMOOTH"

func _apply_lighting(mode: int) -> void:
	light_mode = mode
	var env := world_env.environment
	if mode == LightMode.DAY:
		sky_mat.sky_top_color = Color(0.05, 0.45, 0.86)
		sky_mat.sky_horizon_color = Color(0.58, 0.83, 0.98)
		sky_mat.ground_bottom_color = Color(0.18, 0.24, 0.34)
		sky_mat.ground_horizon_color = Color(0.45, 0.65, 0.82)
		sun_light.light_color = Color(1.0, 0.98, 0.92)
		sun_light.light_energy = 1.9
		sun_light.rotation_degrees = Vector3(-54.0, 38.0, 0.0)
		env.fog_light_color = Color(0.62, 0.84, 0.98)
		env.fog_density = 0.0018
		env.tonemap_exposure = 1.15
		world_builder.set_lighting_intensity(0.20, 0.0)
	elif mode == LightMode.SUNSET:
		sky_mat.sky_top_color = Color(0.18, 0.09, 0.38)
		sky_mat.sky_horizon_color = Color(0.96, 0.42, 0.14)
		sky_mat.ground_bottom_color = Color(0.12, 0.08, 0.18)
		sky_mat.ground_horizon_color = Color(0.68, 0.28, 0.22)
		sun_light.light_color = Color(1.0, 0.56, 0.24)
		sun_light.light_energy = 1.5
		sun_light.rotation_degrees = Vector3(-16.0, 75.0, 0.0)
		env.fog_light_color = Color(0.88, 0.42, 0.26)
		env.fog_density = 0.0026
		env.tonemap_exposure = 1.22
		world_builder.set_lighting_intensity(1.1, 2.2)
	else:
		sky_mat.sky_top_color = Color(0.01, 0.03, 0.09)
		sky_mat.sky_horizon_color = Color(0.06, 0.13, 0.28)
		sky_mat.ground_bottom_color = Color(0.01, 0.02, 0.05)
		sky_mat.ground_horizon_color = Color(0.04, 0.09, 0.20)
		sun_light.light_color = Color(0.45, 0.62, 0.98)
		sun_light.light_energy = 0.45
		sun_light.rotation_degrees = Vector3(-42.0, -55.0, 0.0)
		env.fog_light_color = Color(0.04, 0.09, 0.20)
		env.fog_density = 0.0032
		env.tonemap_exposure = 1.28
		world_builder.set_lighting_intensity(2.2, 4.0)

	if driving_veh != null:
		driving_veh.set_headlights(3.8 if light_mode != LightMode.DAY else 0.9)
	if btn_light != null:
		btn_light.text = ["☀️ DAY", "🌆 SUNSET", "🌃 NIGHT"][light_mode]

func _spawn_player() -> void:
	if player_avatar != null:
		player_avatar.queue_free()
	player_avatar = HeroAvatarScript.new()
	world_root.add_child(player_avatar)
	var h := GameState.get_selected_hero()
	player_max_hp = float(h.get("max_hp", 130))
	player_hp = player_max_hp
	player_avatar.load_hero_model(str(h["model"]))
	player_avatar.equip_weapon(weapon_id)
	player_avatar.position = player_pos

func _spawn_vehicles() -> void:
	for vdef in GameState.INITIAL_VEHICLES:
		var veh := VehicleEntityScript.new()
		world_root.add_child(veh)
		veh.setup(str(vdef["id"]), str(vdef["kind"]), Vector3(float(vdef["x"]), 0.0, float(vdef["z"])), float(vdef["yaw"]))
		vehicles.append(veh)

func _spawn_bots() -> void:
	var bot_models := [
		"res://assets/4k/hero_assault_girl.glb",
		"res://assets/4k/hero_demon_horns.glb",
		"res://assets/4k/hero_mask_blue.glb",
		"res://assets/4k/hero_hoodie_cargo.glb",
		"res://assets/4k/hero_boy2.glb",
		"res://assets/4k/hero_red_techwear.glb",
	]
	var spots := [
		Vector2(-18, -36), Vector2(22, -36), Vector2(-36, 18),
		Vector2(36, -18), Vector2(-18, 42), Vector2(42, 22),
	]
	for i in spots.size():
		var av := HeroAvatarScript.new()
		world_root.add_child(av)
		av.load_hero_model(bot_models[i % bot_models.size()])
		av.equip_weapon("ak47" if i % 2 == 0 else "glock")
		var sp: Vector2 = spots[i]
		av.position = Vector3(sp.x, 0.0, sp.y)
		bots.append({
			"node": av,
			"home": sp,
			"ang": float(i) * 1.1,
			"hp": 100.0,
			"alive": true,
			"respawn": 0.0,
			"fire_cd": 1.2,
		})

func _spawn_crates() -> void:
	var crate_mat := StandardMaterial3D.new()
	crate_mat.albedo_color = Color(0.74, 0.45, 0.16)
	crate_mat.roughness = 0.72
	var barrel_mat := StandardMaterial3D.new()
	barrel_mat.albedo_color = Color(0.85, 0.16, 0.16)
	barrel_mat.metallic = 0.45
	barrel_mat.roughness = 0.35

	var pts := [
		Vector2(-14, -10), Vector2(14, 10), Vector2(-32, -16), Vector2(32, -16),
		Vector2(-16, 32), Vector2(16, -32), Vector2(44, 14), Vector2(-44, -14),
	]
	for i in pts.size():
		var is_barrel := (i % 2) == 1
		var m := MeshInstance3D.new()
		if is_barrel:
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.55
			cyl.bottom_radius = 0.55
			cyl.height = 1.4
			m.mesh = cyl
			m.material_override = barrel_mat
		else:
			var bx := BoxMesh.new()
			bx.size = Vector3(1.3, 1.3, 1.3)
			m.mesh = bx
			m.material_override = crate_mat
		var p: Vector2 = pts[i]
		m.position = Vector3(p.x, 0.7, p.y)
		world_root.add_child(m)
		crates.append({"node": m, "pos": p, "barrel": is_barrel, "alive": true, "respawn": 0.0})

# --- NATIVE ANDROID UI CONSTRUCTION (ZERO WEBVIEW) ---
func _build_native_ui() -> void:
	ui_layer = CanvasLayer.new()
	add_child(ui_layer)

	# 1. LOBBY OVERLAY
	lobby_panel = Control.new()
	lobby_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	lobby_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(lobby_panel)

	var left_card := PanelContainer.new()
	left_card.position = Vector2(36, 36)
	left_card.size = Vector2(520, 620)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.07, 0.16, 0.88)
	style.border_color = Color(0.22, 0.74, 0.98, 0.7)
	style.set_border_width_all(2)
	style.set_corner_radius_all(18)
	style.content_margin_left = 22
	style.content_margin_right = 22
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	left_card.add_theme_stylebox_override("panel", style)
	lobby_panel.add_child(left_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	left_card.add_child(vbox)

	var hdr := Label.new()
	hdr.text = "ANIME CITY 4K NATIVE"
	hdr.add_theme_font_size_override("font_size", 32)
	hdr.add_theme_color_override("font_color", Color(0.45, 0.88, 1.0))
	vbox.add_child(hdr)

	var sub := Label.new()
	sub.text = "Vulkan / GLES3 C++ Engine • Zero WebView • 19 4K Heroes"
	sub.add_theme_font_size_override("font_size", 15)
	sub.add_theme_color_override("font_color", Color(0.75, 0.85, 0.96))
	vbox.add_child(sub)

	lbl_hero_title = Label.new()
	lbl_hero_title.add_theme_font_size_override("font_size", 24)
	vbox.add_child(lbl_hero_title)

	lbl_hero_sub = Label.new()
	lbl_hero_sub.add_theme_font_size_override("font_size", 16)
	lbl_hero_sub.add_theme_color_override("font_color", Color(0.98, 0.84, 0.32))
	vbox.add_child(lbl_hero_sub)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 12)
	vbox.add_child(nav_row)
	var btn_prev := _make_btn("◀ PREV HERO", Vector2(210, 56), Color(0.14, 0.24, 0.42))
	btn_prev.pressed.connect(func(): _cycle_hero(-1))
	nav_row.add_child(btn_prev)
	var btn_next := _make_btn("NEXT HERO ▶", Vector2(210, 56), Color(0.14, 0.24, 0.42))
	btn_next.pressed.connect(func(): _cycle_hero(1))
	nav_row.add_child(btn_next)

	btn_quality = _make_btn("✨ QUALITY: ULTRA 4K", Vector2(432, 52), Color(0.18, 0.30, 0.52))
	btn_quality.pressed.connect(func():
		GameState.quality_ultra = not GameState.quality_ultra
		GameState.save_progress()
		_apply_quality_settings()
	)
	vbox.add_child(btn_quality)

	btn_play_solo = _make_btn("▶ PLAY SOLO OFFLINE CITY", Vector2(432, 62), Color(0.06, 0.52, 0.36))
	btn_play_solo.pressed.connect(func(): _start_game("offline", ""))
	vbox.add_child(btn_play_solo)

	btn_play_public = _make_btn("🌐 JOIN PUBLIC ONLINE WORLD", Vector2(432, 56), Color(0.08, 0.42, 0.78))
	btn_play_public.pressed.connect(func(): _start_game("public", "MAIN"))
	vbox.add_child(btn_play_public)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 10)
	vbox.add_child(room_row)
	room_input = LineEdit.new()
	room_input.placeholder_text = "Room Code (or blank = Host)"
	room_input.custom_minimum_size = Vector2(230, 52)
	room_row.add_child(room_input)
	btn_play_private = _make_btn("🔑 ROOM PLAY", Vector2(192, 52), Color(0.48, 0.22, 0.74))
	btn_play_private.pressed.connect(func():
		var code := room_input.text.strip_edges().to_upper()
		if code.is_empty():
			code = "R" + str(randi() % 89999 + 10000)
			room_input.text = code
		_start_game("private", code)
	)
	room_row.add_child(btn_play_private)

	lbl_net_lobby = Label.new()
	lbl_net_lobby.text = "Ready • Cars: Corvette C7, Audi R8, Sedan, Cascavel & Panzer Tanks"
	lbl_net_lobby.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_net_lobby.add_theme_font_size_override("font_size", 14)
	vbox.add_child(lbl_net_lobby)

	# 2. IN-GAME HUD OVERLAY
	hud_panel = Control.new()
	hud_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.visible = false
	ui_layer.add_child(hud_panel)

	# Top-Left Status Card
	var top_card := VBoxContainer.new()
	top_card.position = Vector2(28, 22)
	top_card.add_theme_constant_override("separation", 6)
	hud_panel.add_child(top_card)

	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 12)
	top_card.add_child(r1)
	bar_hp = ProgressBar.new()
	bar_hp.custom_minimum_size = Vector2(220, 26)
	bar_hp.value = 100.0
	r1.add_child(bar_hp)
	lbl_hp = Label.new()
	lbl_hp.text = "HP 135"
	lbl_hp.add_theme_font_size_override("font_size", 18)
	r1.add_child(lbl_hp)
	lbl_coins = Label.new()
	lbl_coins.text = "🪙 120"
	lbl_coins.add_theme_font_size_override("font_size", 18)
	r1.add_child(lbl_coins)

	lbl_mission = Label.new()
	lbl_mission.add_theme_font_size_override("font_size", 16)
	lbl_mission.add_theme_color_override("font_color", Color(0.98, 0.88, 0.36))
	top_card.add_child(lbl_mission)

	lbl_online = Label.new()
	lbl_online.text = "👤 Solo"
	lbl_online.add_theme_font_size_override("font_size", 15)
	top_card.add_child(lbl_online)

	lbl_speed = Label.new()
	lbl_speed.visible = false
	lbl_speed.add_theme_font_size_override("font_size", 22)
	lbl_speed.add_theme_color_override("font_color", Color(0.32, 0.92, 1.0))
	top_card.add_child(lbl_speed)

	# Top-Right Utility Buttons + Radar
	var top_btns := HBoxContainer.new()
	top_btns.anchor_left = 1.0
	top_btns.anchor_right = 1.0
	top_btns.offset_left = -520
	top_btns.offset_right = -20
	top_btns.offset_top = 20
	top_btns.offset_bottom = 74
	top_btns.add_theme_constant_override("separation", 10)
	hud_panel.add_child(top_btns)

	btn_light = _make_btn("☀️ DAY", Vector2(128, 52), Color(0.12, 0.22, 0.38))
	btn_light.pressed.connect(func(): _apply_lighting((light_mode + 1) % 3))
	top_btns.add_child(btn_light)

	btn_chat_toggle = _make_btn("💬 CHAT", Vector2(118, 52), Color(0.18, 0.26, 0.45))
	btn_chat_toggle.pressed.connect(func():
		chat_drawer.visible = not chat_drawer.visible
		if chat_drawer.visible:
			_unread_chat = 0
	)
	top_btns.add_child(btn_chat_toggle)

	var btn_lobby := _make_btn("🏠 LOBBY", Vector2(120, 52), Color(0.45, 0.16, 0.24))
	btn_lobby.pressed.connect(_back_to_lobby)
	top_btns.add_child(btn_lobby)

	radar = RadarControlScript.new()
	radar.anchor_left = 1.0
	radar.anchor_right = 1.0
	radar.offset_left = -168
	radar.offset_right = -20
	radar.offset_top = 86
	radar.offset_bottom = 234
	radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(radar)

	# Bottom-Right Action Pads
	var act_grid := Control.new()
	act_grid.anchor_left = 1.0
	act_grid.anchor_right = 1.0
	act_grid.anchor_top = 1.0
	act_grid.anchor_bottom = 1.0
	act_grid.offset_left = -420
	act_grid.offset_right = -24
	act_grid.offset_top = -310
	act_grid.offset_bottom = -24
	act_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_panel.add_child(act_grid)

	btn_fire = _make_btn("🔥 SHOOT", Vector2(160, 120), Color(0.84, 0.16, 0.18))
	btn_fire.position = Vector2(220, 150)
	btn_fire.button_down.connect(func(): _hold_fire = true; _try_fire_or_attack())
	btn_fire.button_up.connect(func(): _hold_fire = false)
	act_grid.add_child(btn_fire)

	btn_jump = _make_btn("🦘 JUMP", Vector2(130, 88), Color(0.10, 0.45, 0.78))
	btn_jump.position = Vector2(70, 178)
	btn_jump.pressed.connect(_on_jump_or_horn)
	act_grid.add_child(btn_jump)

	btn_weapon = _make_btn("🔫 GLOCK", Vector2(145, 76), Color(0.24, 0.28, 0.38))
	btn_weapon.position = Vector2(235, 56)
	btn_weapon.pressed.connect(_cycle_weapon)
	act_grid.add_child(btn_weapon)

	btn_drive = _make_btn("🚗 DRIVE", Vector2(145, 76), Color(0.08, 0.56, 0.34))
	btn_drive.position = Vector2(68, 76)
	btn_drive.visible = false
	btn_drive.pressed.connect(_toggle_drive)
	act_grid.add_child(btn_drive)

	# Virtual Joystick Visual (bottom-left)
	joy_visual = Control.new()
	joy_visual.anchor_top = 1.0
	joy_visual.anchor_bottom = 1.0
	joy_visual.offset_left = 36
	joy_visual.offset_right = 240
	joy_visual.offset_top = -240
	joy_visual.offset_bottom = -36
	joy_visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	joy_visual.draw.connect(func():
		var c := joy_visual.size * 0.5
		joy_visual.draw_circle(c, 74.0, Color(0.06, 0.12, 0.24, 0.45))
		joy_visual.draw_arc(c, 74.0, 0.0, TAU, 32, Color(0.35, 0.82, 1.0, 0.65), 3.0)
		var knob := c + _joy_vec * 54.0
		joy_visual.draw_circle(knob, 28.0, Color(0.32, 0.84, 1.0, 0.82))
	)
	hud_panel.add_child(joy_visual)

	# Toast Notification
	lbl_toast = Label.new()
	lbl_toast.anchor_left = 0.5
	lbl_toast.anchor_right = 0.5
	lbl_toast.offset_left = -280
	lbl_toast.offset_right = 280
	lbl_toast.offset_top = 92
	lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_toast.add_theme_font_size_override("font_size", 20)
	lbl_toast.visible = false
	hud_panel.add_child(lbl_toast)

	# Chat Drawer
	chat_drawer = PanelContainer.new()
	chat_drawer.position = Vector2(28, 128)
	chat_drawer.size = Vector2(400, 260)
	chat_drawer.visible = false
	chat_drawer.add_theme_stylebox_override("panel", style)
	hud_panel.add_child(chat_drawer)
	var cvbox := VBoxContainer.new()
	chat_drawer.add_child(cvbox)
	chat_log = RichTextLabel.new()
	chat_log.custom_minimum_size = Vector2(350, 175)
	cvbox.add_child(chat_log)
	var crow := HBoxContainer.new()
	cvbox.add_child(crow)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Type message..."
	chat_input.custom_minimum_size = Vector2(250, 40)
	crow.add_child(chat_input)
	var btn_send := _make_btn("SEND", Vector2(96, 40), Color(0.10, 0.52, 0.35))
	btn_send.pressed.connect(_send_chat)
	crow.add_child(btn_send)

func _make_btn(txt: String, min_sz: Vector2, bg: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(12)
	sb.border_color = Color(1, 1, 1, 0.28)
	sb.set_border_width_all(2)
	b.add_theme_stylebox_override("normal", sb)
	var sbp := sb.duplicate()
	sbp.bg_color = bg.lightened(0.22)
	b.add_theme_stylebox_override("pressed", sbp)
	b.add_theme_font_size_override("font_size", 17)
	return b

func _cycle_hero(dir: int) -> void:
	GameState.selected_hero_idx = (GameState.selected_hero_idx + dir + GameState.HEROES.size()) % GameState.HEROES.size()
	GameState.save_progress()
	_spawn_player()
	_refresh_lobby_hero_ui()

func _refresh_lobby_hero_ui() -> void:
	var h := GameState.get_selected_hero()
	lbl_hero_title.text = "%s (%d/%d)" % [str(h["name"]), GameState.selected_hero_idx + 1, GameState.HEROES.size()]
	lbl_hero_sub.text = "%s • Speed %.1f • HP %d" % [str(h["tag"]), float(h["speed"]), int(h["max_hp"])]

func _start_game(mode: String, code: String) -> void:
	GameState.room_mode = mode
	GameState.room_code = code
	screen_mode = "playing"
	lobby_panel.visible = false
	hud_panel.visible = true
	if mode != "offline":
		net_relay.connect_room(mode, code)
		_show_toast("🌐 Room: " + ("PUBLIC CITY" if mode == "public" else code))
	else:
		net_relay.disconnect_relay()
		_show_toast("🏙️ Welcome to Anime City 4K!")

func _back_to_lobby() -> void:
	if driving_veh != null:
		_exit_vehicle()
	screen_mode = "lobby"
	hud_panel.visible = false
	lobby_panel.visible = true
	net_relay.disconnect_relay()

func _show_toast(msg: String) -> void:
	lbl_toast.text = msg
	lbl_toast.visible = true
	_toast_timer = 2.6

# --- MULTI-TOUCH + KEYBOARD INPUT ---
func _unhandled_input(event: InputEvent) -> void:
	if screen_mode != "playing":
		return
	var vp_w := get_viewport().get_visible_rect().size.x
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			if st.position.x < vp_w * 0.44 and _joy_touch_idx == -1:
				_joy_touch_idx = st.index
				_joy_origin = st.position
				_joy_vec = Vector2.ZERO
				joy_visual.queue_redraw()
			elif st.position.x >= vp_w * 0.44 and _cam_touch_idx == -1:
				_cam_touch_idx = st.index
				_cam_last = st.position
		else:
			if st.index == _joy_touch_idx:
				_joy_touch_idx = -1
				_joy_vec = Vector2.ZERO
				joy_visual.queue_redraw()
			elif st.index == _cam_touch_idx:
				_cam_touch_idx = -1
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if sd.index == _joy_touch_idx:
			var delta_px := sd.position - _joy_origin
			var clamped := delta_px.limit_length(72.0) / 72.0
			_joy_vec = clamped
			joy_visual.queue_redraw()
		elif sd.index == _cam_touch_idx:
			var d := sd.position - _cam_last
			_cam_last = sd.position
			cam_yaw -= d.x * 0.0055
			cam_pitch = clampf(cam_pitch + d.y * 0.0045, 0.08, 0.85)

func _cycle_weapon() -> void:
	var idx := (GameState.WEAPON_ORDER.find(weapon_id) + 1) % GameState.WEAPON_ORDER.size()
	weapon_id = GameState.WEAPON_ORDER[idx]
	player_avatar.equip_weapon(weapon_id)
	btn_weapon.text = "🔫 " + str(GameState.WEAPONS[weapon_id]["name"]).to_upper()
	_show_toast("Equipped: " + str(GameState.WEAPONS[weapon_id]["name"]))

func _on_jump_or_horn() -> void:
	if driving_veh != null:
		sfx.play("horn")
		return
	var floor_y := GameState.get_ground_height_at(player_pos.x, player_pos.z)
	if player_pos.y <= floor_y + 0.08:
		player_vel.y = 10.6
		sfx.play("jump")
		player_avatar.play_state("Jump")

func _toggle_drive() -> void:
	if driving_veh != null:
		_exit_vehicle()
		return
	if near_veh != null:
		driving_veh = near_veh
		driving_veh.driver_id = net_relay.self_id
		sfx.play("enter")
		driving_veh.set_headlights(3.8 if light_mode != LightMode.DAY else 0.9)
		_show_toast("🚗 Driving " + str(driving_veh.cfg["name"]))

func _exit_vehicle() -> void:
	if driving_veh == null:
		return
	driving_veh.set_headlights(0.0)
	driving_veh.driver_id = ""
	player_pos = Vector3(
		driving_veh.position.x - cos(driving_veh.yaw) * 3.1,
		driving_veh.position.y,
		driving_veh.position.z + sin(driving_veh.yaw) * 3.1
	)
	driving_veh = null

func _try_fire_or_attack() -> void:
	if screen_mode != "playing":
		return
	if driving_veh != null:
		if bool(driving_veh.cfg.get("armed", false)):
			if driving_veh.cannon_cd > 0.0:
				return
			driving_veh.cannon_cd = float(driving_veh.cfg.get("cooldown", 1.2))
			var byaw := driving_veh.turret_yaw if driving_veh.kind == "tank" else driving_veh.yaw
			var dir := Vector3(sin(byaw), 0.0, cos(byaw))
			var sx := driving_veh.position + dir * 4.5 + Vector3(0.0, 1.85, 0.0)
			_spawn_projectile(sx, dir, true, true, float(driving_veh.cfg.get("damage", 110)))
			sfx.play("cannon")
			shake_timer = 0.28
			_advance_mission("tank_shot", 1)
			net_relay.send_event({"type": "SHOT", "peerId": net_relay.self_id, "x": sx.x, "y": sx.y, "z": sx.z, "dx": dir.x, "dz": dir.z, "tank": true})
		else:
			sfx.play("horn")
		return

	if fire_cd > 0.0:
		return
	var w: Dictionary = GameState.WEAPONS[weapon_id]
	fire_cd = float(w["rate"])
	if not bool(w["projectile"]):
		sfx.play("punch")
		var hit_pos := player_pos + Vector3(sin(player_yaw), 1.1, cos(player_yaw)) * 1.5
		_spawn_burst(hit_pos, Color(0.25, 0.80, 1.0), 8)
		_apply_blast_damage(hit_pos, float(w["range"]), float(w["damage"]))
		return

	sfx.play("glock" if weapon_id == "glock" else ("mp40" if weapon_id == "mp40" else "ak47"))
	var ayaw := player_yaw + (randf() - 0.5) * float(w.get("spread", 0.03))
	var d := Vector3(sin(ayaw), 0.0, cos(ayaw))
	var mx := player_pos + d * 0.9 + Vector3(0.0, 1.32, 0.0)
	_spawn_projectile(mx, d, false, true, float(w["damage"]))
	net_relay.send_event({"type": "SHOT", "peerId": net_relay.self_id, "x": mx.x, "y": mx.y, "z": mx.z, "dx": d.x, "dz": d.z, "tank": false})

func _spawn_projectile(pos: Vector3, dir: Vector3, is_tank: bool, is_owner: bool, dmg: float) -> void:
	var m := MeshInstance3D.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.45, 0.08) if is_tank else Color(1.0, 0.95, 0.45)
	if is_tank:
		var sp := SphereMesh.new()
		sp.radius = 0.34
		sp.height = 0.68
		m.mesh = sp
	else:
		var bx := BoxMesh.new()
		bx.size = Vector3(0.09, 0.09, 0.72)
		m.mesh = bx
	m.material_override = mat
	m.position = pos
	m.rotation.y = atan2(dir.x, dir.z)
	world_root.add_child(m)
	var spd := 46.0 if is_tank else 86.0
	projectiles.append({
		"node": m, "vel": Vector3(dir.x * spd, 3.0 if is_tank else 0.0, dir.z * spd),
		"tank": is_tank, "owner": is_owner, "dmg": dmg, "life": 2.4 if is_tank else 0.75
	})

func _spawn_burst(pos: Vector3, col: Color, count: int = 12) -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var sp := SphereMesh.new()
	sp.radius = 0.16
	sp.height = 0.32
	for i in count:
		var p := MeshInstance3D.new()
		p.mesh = sp
		p.material_override = mat
		p.position = pos
		world_root.add_child(p)
		var a := randf() * TAU
		var s := 3.0 + randf() * 8.0
		particles.append({"node": p, "vel": Vector3(cos(a) * s, 3.0 + randf() * 7.0, sin(a) * s), "life": 0.45 + randf() * 0.35})

func _apply_blast_damage(center: Vector3, radius: float, base_dmg: float) -> void:
	for b in bots:
		if not bool(b["alive"]):
			continue
		var bn: Node3D = b["node"]
		var d := Vector2(bn.position.x - center.x, bn.position.z - center.z).length()
		if d <= radius:
			b["hp"] = float(b["hp"]) - base_dmg * maxf(0.25, 1.0 - d / maxf(radius, 0.01))
			if float(b["hp"]) <= 0.0:
				b["alive"] = false
				b["respawn"] = 10.0
				bn.visible = false
				_spawn_burst(bn.position + Vector3(0, 1.0, 0), Color(0.95, 0.35, 0.25), 14)
				GameState.coins += 25
				sfx.play("coin")
				_advance_mission("bot_ko", 1)

	for cr in crates:
		if not bool(cr["alive"]):
			continue
		var cn: Node3D = cr["node"]
		var d := Vector2(cn.position.x - center.x, cn.position.z - center.z).length()
		if d <= radius:
			cr["alive"] = false
			cr["respawn"] = 14.0
			cn.visible = false
			GameState.coins += 15
			_advance_mission("crate_break", 1)
			if bool(cr["barrel"]):
				sfx.play("explosion")
				shake_timer = 0.25
				_spawn_burst(cn.position + Vector3(0, 0.8, 0), Color(1.0, 0.48, 0.1), 18)
				_apply_blast_damage(cn.position, 6.0, 70.0)

func _advance_mission(evt: String, amt: int) -> void:
	var m: Dictionary = GameState.MISSIONS[GameState.mission_idx % GameState.MISSIONS.size()]
	var mid: String = str(m["id"])
	if (mid.begins_with("bots") and evt == "bot_ko") or (mid.begins_with("crates") and evt == "crate_break") or (mid.begins_with("tank") and evt == "tank_shot"):
		GameState.mission_prog += amt
		if GameState.mission_prog >= int(m["target"]):
			GameState.coins += int(m["reward"])
			GameState.mission_idx = (GameState.mission_idx + 1) % GameState.MISSIONS.size()
			GameState.mission_prog = 0
			sfx.play("coin")
			_show_toast("🏆 Mission Complete! +" + str(m["reward"]) + " Coins")
		GameState.save_progress()

func _process(delta: float) -> void:
	var dt := minf(delta, 0.05)
	elapsed += dt
	fire_cd = maxf(0.0, fire_cd - dt)
	shake_timer = maxf(0.0, shake_timer - dt)
	if _toast_timer > 0.0:
		_toast_timer -= dt
		if _toast_timer <= 0.0:
			lbl_toast.visible = false

	world_builder.animate_clouds(dt)
	_step_world(dt)
	_update_visuals_and_camera(dt)

func _read_combined_move_input() -> Vector2:
	var kv := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT): kv.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT): kv.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP): kv.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN): kv.y += 1.0
	if kv.length() > 0.01:
		kv = kv.normalized()
	if _joy_vec.length() > 0.06:
		return _joy_vec
	return kv

func _step_world(dt: float) -> void:
	if _hold_fire and screen_mode == "playing":
		_try_fire_or_attack()
	if Input.is_key_pressed(KEY_SPACE) and screen_mode == "playing":
		_on_jump_or_horn()

	var inp := _read_combined_move_input() if screen_mode == "playing" else Vector2.ZERO
	for v in vehicles:
		var is_drv := (v == driving_veh)
		v.step_physics(dt, -inp.y if is_drv else 0.0, inp.x if is_drv else 0.0, cam_yaw, is_drv)

	if driving_veh != null:
		player_pos = driving_veh.position
		player_yaw = driving_veh.yaw
		player_vel = Vector3.ZERO
	else:
		var hdef := GameState.get_selected_hero()
		var max_spd := float(hdef["speed"])
		var c := cos(cam_yaw)
		var s := sin(cam_yaw)
		var dx := inp.x * c + inp.y * s
		var dz := -inp.x * s + inp.y * c
		var mag := minf(1.0, inp.length())
		var tvx := dx * max_spd if mag > 0.05 else 0.0
		var tvz := dz * max_spd if mag > 0.05 else 0.0
		var acc := 15.0 if mag > 0.05 else 13.0
		player_vel.x = lerpf(player_vel.x, tvx, minf(1.0, dt * acc))
		player_vel.z = lerpf(player_vel.z, tvz, minf(1.0, dt * acc))

		var hspd := Vector2(player_vel.x, player_vel.z).length()
		if hspd > 0.15:
			var moved := GameState.resolve_building_collisions(player_pos.x + player_vel.x * dt, player_pos.z + player_vel.z * dt, 0.55)
			player_pos.x = moved.x
			player_pos.z = moved.y
			var tyaw := atan2(player_vel.x, player_vel.z)
			player_yaw += wrapf(tyaw - player_yaw, -PI, PI) * minf(1.0, dt * 12.0)

		var floor_y := GameState.get_ground_height_at(player_pos.x, player_pos.z)
		player_vel.y -= 24.0 * dt
		player_pos.y += player_vel.y * dt
		if player_pos.y <= floor_y:
			player_pos.y = floor_y
			player_vel.y = 0.0

	# Nearest enterable vehicle
	near_veh = null
	if driving_veh == null:
		var best_d := 5.2
		for v in vehicles:
			var d := Vector2(v.position.x - player_pos.x, v.position.z - player_pos.z).length()
			if d < best_d:
				best_d = d
				near_veh = v

	# Update projectiles
	for i in range(projectiles.size() - 1, -1, -1):
		var pr := projectiles[i]
		pr["life"] = float(pr["life"]) - dt
		var pn: Node3D = pr["node"]
		var vel: Vector3 = pr["vel"]
		if bool(pr["tank"]):
			vel.y -= 7.0 * dt
			pr["vel"] = vel
		var next_p := pn.position + vel * dt
		var hit := false
		if next_p.y <= 0.1 or float(pr["life"]) <= 0.0:
			hit = true
		elif bool(pr["owner"]):
			for b in bots:
				if not bool(b["alive"]):
					continue
				var bn: Node3D = b["node"]
				if Vector2(bn.position.x - next_p.x, bn.position.z - next_p.z).length() < 1.1:
					hit = true
					break
		if hit:
			if bool(pr["tank"]):
				sfx.play("explosion")
				_spawn_burst(next_p, Color(1.0, 0.5, 0.12), 20)
				if bool(pr["owner"]):
					_apply_blast_damage(next_p, 8.2, float(pr["dmg"]))
			else:
				_spawn_burst(next_p, Color(1.0, 0.92, 0.45), 6)
				if bool(pr["owner"]):
					_apply_blast_damage(next_p, 1.5, float(pr["dmg"]))
			pn.queue_free()
			projectiles.remove_at(i)
		else:
			pn.position = next_p

	# Bots Patrol & Respawn
	for b in bots:
		if not bool(b["alive"]):
			b["respawn"] = float(b["respawn"]) - dt
			if float(b["respawn"]) <= 0.0:
				b["alive"] = true
				b["hp"] = 100.0
				var bn: HeroAvatar = b["node"]
				bn.visible = true
			continue
		b["ang"] = float(b["ang"]) + dt * 0.45
		var bn: HeroAvatar = b["node"]
		var home: Vector2 = b["home"]
		var tx := home.x + cos(float(b["ang"])) * 6.0
		var tz := home.y + sin(float(b["ang"])) * 6.0
		var move := Vector2(tx - bn.position.x, tz - bn.position.z)
		if move.length() > 0.2:
			var step := move.normalized() * 3.8 * dt
			bn.position.x += step.x
			bn.position.z += step.y
			bn.rotation.y = atan2(move.x, move.y)
			bn.play_state("Walk")
		if screen_mode == "playing" and driving_veh == null:
			var dp := Vector2(player_pos.x - bn.position.x, player_pos.z - bn.position.z).length()
			if dp < 20.0:
				b["fire_cd"] = float(b["fire_cd"]) - dt
				if float(b["fire_cd"]) <= 0.0:
					b["fire_cd"] = 2.1
					player_hp = maxf(0.0, player_hp - 6.0)
					if player_hp <= 0.0:
						player_hp = player_max_hp
						player_pos = Vector3(0.0, 0.0, 6.0)
						_show_toast("💫 Respawned at Downtown Plaza!")

	# Crates respawn
	for cr in crates:
		if not bool(cr["alive"]):
			cr["respawn"] = float(cr["respawn"]) - dt
			if float(cr["respawn"]) <= 0.0:
				cr["alive"] = true
				(cr["node"] as Node3D).visible = true

	# Particles
	for i in range(particles.size() - 1, -1, -1):
		var pt := particles[i]
		pt["life"] = float(pt["life"]) - dt
		var pn: Node3D = pt["node"]
		if float(pt["life"]) <= 0.0:
			pn.queue_free()
			particles.remove_at(i)
			continue
		var v: Vector3 = pt["vel"]
		v.y -= 15.0 * dt
		pt["vel"] = v
		pn.position += v * dt
		pn.position.y = maxf(0.06, pn.position.y)

	# Online Sync Packet
	if net_relay.active and screen_mode == "playing":
		_net_timer += dt
		if _net_timer >= 0.14:
			_net_timer = 0.0
			var hdef := GameState.get_selected_hero()
			net_relay.send_state({
				"type": "WORLD_STATE", "peerId": net_relay.self_id, "name": GameState.player_name,
				"heroId": hdef["id"], "x": snappedf(player_pos.x, 0.01), "y": snappedf(player_pos.y, 0.01),
				"z": snappedf(player_pos.z, 0.01), "yaw": snappedf(player_yaw, 0.001),
				"speed": snappedf(Vector2(player_vel.x, player_vel.z).length(), 0.1),
				"weaponId": weapon_id, "veh": driving_veh.kind if driving_veh != null else "",
			})

func _update_visuals_and_camera(dt: float) -> void:
	if player_avatar != null:
		if driving_veh != null:
			player_avatar.position = driving_veh.seat_mount.global_position
			player_avatar.rotation.y = driving_veh.turret_yaw if driving_veh.kind == "tank" else driving_veh.yaw
			var show_driver := bool(driving_veh.cfg.get("armed", false))
			player_avatar.visible = show_driver
			player_avatar.play_state("Drive")
		else:
			player_avatar.visible = true
			player_avatar.position = player_pos
			player_avatar.rotation.y = player_yaw
			var floor_y := GameState.get_ground_height_at(player_pos.x, player_pos.z)
			var hspd := Vector2(player_vel.x, player_vel.z).length()
			if player_pos.y > floor_y + 0.18:
				player_avatar.play_state("Jump")
			elif hspd > 6.2:
				player_avatar.play_state("Run")
			elif hspd > 0.6:
				player_avatar.play_state("Walk")
			elif weapon_id != "fist":
				player_avatar.play_state("Aim")
			else:
				player_avatar.play_state("Idle")

	# Remote online players smooth interpolation
	for pid in remotes.keys():
		var rp: Dictionary = remotes[pid]
		var av: HeroAvatar = rp["avatar"]
		var tgt := Vector3(float(rp["tx"]), float(rp["ty"]), float(rp["tz"]))
		av.position = av.position.lerp(tgt, minf(1.0, dt * 10.0))
		av.rotation.y = lerp_angle(av.rotation.y, float(rp["tyaw"]), minf(1.0, dt * 10.0))
		av.play_state("Run" if float(rp["spd"]) > 1.2 else "Idle")

	if screen_mode == "playing":
		var dist := 13.5 if driving_veh != null else 7.4
		var shk := Vector3((randf() - 0.5) * 0.4, (randf() - 0.5) * 0.3, 0.0) if shake_timer > 0.0 else Vector3.ZERO
		var desired := Vector3(
			player_pos.x + sin(cam_yaw) * dist * cos(cam_pitch),
			player_pos.y + 2.2 + sin(cam_pitch) * dist,
			player_pos.z + cos(cam_yaw) * dist * cos(cam_pitch)
		) + shk
		cam.position = cam.position.lerp(desired, minf(1.0, dt * 9.0))
		cam.look_at(player_pos + Vector3(0.0, 1.35, 0.0))
		_sync_hud()
	else:
		# Cinematic Turntable Close-Up of 4K Character in Lobby!
		var ang := elapsed * 0.42
		cam.position = Vector3(player_pos.x + sin(ang) * 4.2, 1.95, player_pos.z + cos(ang) * 4.2)
		cam.look_at(player_pos + Vector3(0.0, 1.10, 0.0))

func _sync_hud() -> void:
	bar_hp.value = (player_hp / maxf(player_max_hp, 1.0)) * 100.0
	lbl_hp.text = "HP %d" % int(player_hp)
	lbl_coins.text = "🪙 %d" % GameState.coins
	var cur_m: Dictionary = GameState.MISSIONS[GameState.mission_idx % GameState.MISSIONS.size()]
	lbl_mission.text = "🎯 %s: %d/%d" % [str(cur_m["title"]), GameState.mission_prog, int(cur_m["target"])]

	if driving_veh != null:
		lbl_speed.visible = true
		lbl_speed.text = "%s • %d km/h" % [str(driving_veh.cfg["name"]), int(absf(driving_veh.speed) * 3.6)]
		btn_drive.visible = true
		btn_drive.text = "🚶 EXIT"
		btn_jump.text = "📣 HORN"
		btn_fire.text = "💥 FIRE" if bool(driving_veh.cfg.get("armed", false)) else "📣 HORN"
	else:
		lbl_speed.visible = false
		btn_jump.text = "🦘 JUMP"
		btn_fire.text = "🔥 SHOOT" if bool(GameState.WEAPONS[weapon_id]["projectile"]) else "👊 HIT"
		btn_drive.visible = (near_veh != null)
		if near_veh != null:
			btn_drive.text = "🚗 DRIVE"

	radar.player_pos = player_pos
	radar.player_yaw = player_yaw
	radar.vehicles = vehicles
	radar.bots = bots
	radar.remotes = remotes.values()
	radar.queue_redraw()

func _on_net_status(st: String) -> void:
	var n := 1 + remotes.size()
	lbl_online.text = ("🌐 %d Online • %s" % [n, st]) if net_relay.active else "👤 Solo"
	btn_chat_toggle.text = ("💬 %d" % _unread_chat) if _unread_chat > 0 else "💬 CHAT"

func _send_chat() -> void:
	var txt := chat_input.text.strip_edges()
	if txt.is_empty():
		return
	chat_input.text = ""
	chat_log.append_text("[color=#38bdf8]You:[/color] " + txt + "\n")
	net_relay.send_event({"type": "CHAT", "peerId": net_relay.self_id, "name": GameState.player_name, "text": txt})

func _on_net_message(pkt: Dictionary) -> void:
	var pid := str(pkt.get("peerId", ""))
	if pid.is_empty():
		return
	var typ := str(pkt.get("type", ""))
	if typ == "WORLD_STATE":
		if not remotes.has(pid):
			var av := HeroAvatarScript.new()
			world_root.add_child(av)
			var h := GameState.get_hero_by_id(str(pkt.get("heroId", "mask_blue")))
			av.load_hero_model(str(h["model"]))
			remotes[pid] = {"avatar": av, "tx": float(pkt.get("x", 0)), "ty": float(pkt.get("y", 0)), "tz": float(pkt.get("z", 0)), "tyaw": float(pkt.get("yaw", 0)), "spd": float(pkt.get("speed", 0))}
		else:
			var rp: Dictionary = remotes[pid]
			rp["tx"] = float(pkt.get("x", 0))
			rp["ty"] = float(pkt.get("y", 0))
			rp["tz"] = float(pkt.get("z", 0))
			rp["tyaw"] = float(pkt.get("yaw", 0))
			rp["spd"] = float(pkt.get("speed", 0))
	elif typ == "CHAT":
		chat_log.append_text("[color=#facc15]" + str(pkt.get("name", "Player")) + ":[/color] " + str(pkt.get("text", "")) + "\n")
		if not chat_drawer.visible:
			_unread_chat += 1
	elif typ == "SHOT":
		_spawn_projectile(
			Vector3(float(pkt.get("x", 0)), float(pkt.get("y", 1.2)), float(pkt.get("z", 0))),
			Vector3(float(pkt.get("dx", 0)), 0.0, float(pkt.get("dz", 1))),
			bool(pkt.get("tank", false)), false, 0.0
		)
