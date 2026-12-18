extends Node

const WORLD_RADIUS: float = 118.0
const SAVE_PATH: String = "user://anime_4k_save.json"

const HEROES: Array[Dictionary] = [
	{"id": "mask_blue", "name": "Cyber Mask", "tag": "4K Full-Res", "speed": 9.8, "max_hp": 135, "model": "res://assets/4k/hero_mask_blue.glb"},
	{"id": "demon_horns", "name": "Demon Ronin", "tag": "4K Full-Res", "speed": 10.0, "max_hp": 145, "model": "res://assets/4k/hero_demon_horns.glb"},
	{"id": "pigtails", "name": "Twin-Tail Striker", "tag": "4K Full-Res", "speed": 9.6, "max_hp": 125, "model": "res://assets/4k/hero_pigtails.glb"},
	{"id": "brown_hair", "name": "Sakura Scout", "tag": "4K Full-Res", "speed": 9.4, "max_hp": 125, "model": "res://assets/4k/hero_brown_hair.glb"},
	{"id": "school_boy", "name": "Tokyo Ace", "tag": "4K Full-Res", "speed": 9.5, "max_hp": 130, "model": "res://assets/4k/hero_school_boy.glb"},
	{"id": "assault_girl", "name": "Tactical Valkyrie", "tag": "4K Full-Res", "speed": 9.7, "max_hp": 135, "model": "res://assets/4k/hero_assault_girl.glb"},
	{"id": "bomber_jacket", "name": "Neon Street", "tag": "4K Full-Res", "speed": 9.5, "max_hp": 125, "model": "res://assets/4k/hero_bomber_jacket.glb"},
	{"id": "blonde_dress", "name": "Celeste 3D", "tag": "4K Full-Res", "speed": 9.2, "max_hp": 125, "model": "res://assets/4k/hero_blonde_dress.glb"},
	{"id": "hoodie_cargo", "name": "Shadow Hoodie", "tag": "4K Full-Res", "speed": 9.7, "max_hp": 130, "model": "res://assets/4k/hero_hoodie_cargo.glb"},
	{"id": "casual", "name": "Urban Runner", "tag": "4K Full-Res", "speed": 9.4, "max_hp": 120, "model": "res://assets/4k/hero_casual.glb"},
	{"id": "papercraft_boy", "name": "Origami Hero", "tag": "4K Full-Res", "speed": 9.3, "max_hp": 120, "model": "res://assets/4k/hero_papercraft_boy.glb"},
	{"id": "sophia", "name": "Sophia 4K Scan", "tag": "4K Animated", "speed": 9.2, "max_hp": 140, "model": "res://assets/4k/hero_sophia.glb"},
	{"id": "boy2", "name": "Street Boy 3D", "tag": "2K AO Baked", "speed": 9.5, "max_hp": 130, "model": "res://assets/4k/hero_boy2.glb"},
	{"id": "fantasy_girl", "name": "Fantasy Emerald", "tag": "2K AO Baked", "speed": 9.6, "max_hp": 135, "model": "res://assets/4k/hero_fantasy_girl.glb"},
	{"id": "futuristic_girl", "name": "Cyber Future", "tag": "2K AO Baked", "speed": 9.9, "max_hp": 135, "model": "res://assets/4k/hero_futuristic_girl.glb"},
	{"id": "golden_dress", "name": "Golden Royal", "tag": "2K AO Baked", "speed": 9.3, "max_hp": 140, "model": "res://assets/4k/hero_golden_dress.glb"},
	{"id": "gothic_dress", "name": "Gothic Rose", "tag": "2K AO Baked", "speed": 9.4, "max_hp": 130, "model": "res://assets/4k/hero_gothic_dress.glb"},
	{"id": "red_techwear", "name": "Red Techwear", "tag": "2K AO Baked", "speed": 10.0, "max_hp": 135, "model": "res://assets/4k/hero_red_techwear.glb"},
	{"id": "white_wedding", "name": "White Bride 3D", "tag": "2K AO Baked", "speed": 9.2, "max_hp": 130, "model": "res://assets/4k/hero_white_wedding.glb"},
]

const WEAPONS: Dictionary = {
	"fist": {"id": "fist", "name": "Combat Strike", "rate": 0.34, "damage": 35, "range": 3.5, "projectile": false, "model": ""},
	"glock": {"id": "glock", "name": "Glock-17", "rate": 0.22, "damage": 38, "range": 60.0, "speed": 85.0, "spread": 0.02, "projectile": true, "model": "res://assets/4k/wpn_glock.glb"},
	"ak47": {"id": "ak47", "name": "AK-74 Rifle", "rate": 0.11, "damage": 30, "range": 78.0, "speed": 98.0, "spread": 0.04, "projectile": true, "model": "res://assets/4k/wpn_ak74.glb"},
	"mp40": {"id": "mp40", "name": "MP-40 SMG", "rate": 0.09, "damage": 24, "range": 68.0, "speed": 92.0, "spread": 0.05, "projectile": true, "model": "res://assets/4k/wpn_mp40.glb"},
}
const WEAPON_ORDER: Array[String] = ["fist", "glock", "ak47", "mp40"]

const VEHICLES: Dictionary = {
	"corvette": {
		"kind": "corvette", "name": "Corvette C7 Stingray", "max_speed": 40.0, "rev_speed": 14.0,
		"accel": 30.0, "turn_rate": 2.9, "radius": 2.1, "armed": false, "cooldown": 0.0, "damage": 0,
		"blast_radius": 0.0, "neon": Color(0.25, 0.55, 1.0), "model": "res://assets/4k/car_corvette_c7.glb"
	},
	"sedan": {
		"kind": "sedan", "name": "Anime 4K GT Sedan", "max_speed": 33.0, "rev_speed": 12.0,
		"accel": 24.0, "turn_rate": 2.6, "radius": 2.15, "armed": false, "cooldown": 0.0, "damage": 0,
		"blast_radius": 0.0, "neon": Color(0.22, 0.74, 0.98), "model": "res://assets/4k/car_sedan_anime.glb"
	},
	"sport": {
		"kind": "sport", "name": "Audi R8 Crimson", "max_speed": 38.0, "rev_speed": 14.0,
		"accel": 28.0, "turn_rate": 2.8, "radius": 2.05, "armed": false, "cooldown": 0.0, "damage": 0,
		"blast_radius": 0.0, "neon": Color(0.95, 0.22, 0.26), "model": "res://assets/4k/car_audi_r8.glb"
	},
	"cascavel": {
		"kind": "cascavel", "name": "EE-9 Cascavel Tank", "max_speed": 24.0, "rev_speed": 11.0,
		"accel": 17.0, "turn_rate": 2.0, "radius": 2.65, "armed": true, "cooldown": 1.15, "damage": 110,
		"blast_radius": 7.5, "neon": Color(0.32, 0.85, 0.45), "model": "res://assets/4k/car_tank_cascavel.glb"
	},
	"tank": {
		"kind": "tank", "name": "Panzer-X Heavy Tank", "max_speed": 19.5, "rev_speed": 10.0,
		"accel": 14.5, "turn_rate": 1.75, "radius": 2.8, "armed": true, "cooldown": 1.35, "damage": 135,
		"blast_radius": 8.8, "neon": Color(0.28, 0.92, 0.42), "model": ""
	},
}

const CITY_BUILDINGS: Array[Dictionary] = [
	{"x": -24.0, "z": -24.0, "w": 14.0, "d": 14.0, "h": 24.0, "col": Color(0.22, 0.74, 0.98)},
	{"x": -48.0, "z": -24.0, "w": 16.0, "d": 14.0, "h": 31.0, "col": Color(0.96, 0.45, 0.71)},
	{"x": -24.0, "z": -48.0, "w": 14.0, "d": 16.0, "h": 21.0, "col": Color(0.99, 0.84, 0.25)},
	{"x": -52.0, "z": -52.0, "w": 18.0, "d": 18.0, "h": 36.0, "col": Color(0.22, 0.74, 0.98)},
	{"x": 24.0, "z": -24.0, "w": 14.0, "d": 14.0, "h": 27.0, "col": Color(0.96, 0.45, 0.71)},
	{"x": 48.0, "z": -24.0, "w": 16.0, "d": 14.0, "h": 20.0, "col": Color(0.99, 0.84, 0.25)},
	{"x": 24.0, "z": -48.0, "w": 14.0, "d": 16.0, "h": 32.0, "col": Color(0.22, 0.74, 0.98)},
	{"x": 52.0, "z": -52.0, "w": 18.0, "d": 18.0, "h": 28.0, "col": Color(0.96, 0.45, 0.71)},
	{"x": -24.0, "z": 24.0, "w": 14.0, "d": 14.0, "h": 22.0, "col": Color(0.99, 0.84, 0.25)},
	{"x": -48.0, "z": 24.0, "w": 16.0, "d": 14.0, "h": 17.0, "col": Color(0.22, 0.74, 0.98)},
	{"x": -24.0, "z": 48.0, "w": 14.0, "d": 16.0, "h": 24.0, "col": Color(0.96, 0.45, 0.71)},
	{"x": 26.0, "z": 26.0, "w": 16.0, "d": 12.0, "h": 11.0, "col": Color(0.28, 0.88, 0.48)},
	{"x": 52.0, "z": 26.0, "w": 14.0, "d": 14.0, "h": 13.0, "col": Color(0.28, 0.88, 0.48)},
	{"x": 26.0, "z": 52.0, "w": 14.0, "d": 14.0, "h": 17.0, "col": Color(0.99, 0.84, 0.25)},
]

const STUNT_RAMPS: Array[Dictionary] = [
	{"x": 0.0, "z": -32.0, "w": 7.0, "l": 10.0, "h": 3.2, "dir": "north"},
	{"x": 34.0, "z": 0.0, "w": 7.0, "l": 10.0, "h": 3.0, "dir": "east"},
	{"x": -64.0, "z": 0.0, "w": 8.0, "l": 11.0, "h": 3.8, "dir": "west"},
]

const INITIAL_VEHICLES: Array[Dictionary] = [
	{"id": "veh_corvette_1", "kind": "corvette", "x": -7.0, "z": 12.0, "yaw": 0.0},
	{"id": "veh_tank_1", "kind": "tank", "x": 16.0, "z": 18.0, "yaw": -2.356},
	{"id": "veh_sport_1", "kind": "sport", "x": 8.0, "z": -10.0, "yaw": 3.14159},
	{"id": "veh_cascavel_1", "kind": "cascavel", "x": 38.0, "z": 38.0, "yaw": -1.57},
	{"id": "veh_sedan_1", "kind": "sedan", "x": -36.0, "z": 4.0, "yaw": 1.57},
	{"id": "veh_tank_2", "kind": "tank", "x": -32.0, "z": -36.0, "yaw": 0.785},
]

const MISSIONS: Array[Dictionary] = [
	{"id": "bots_5", "title": "City Patrol Sweep", "target": 5, "reward": 250},
	{"id": "crates_6", "title": "Supply & Barrel Blast", "target": 6, "reward": 200},
	{"id": "tank_3", "title": "Tank Cannon Rampage", "target": 3, "reward": 300},
]

var selected_hero_idx: int = 0
var quality_ultra: bool = true
var coins: int = 120
var mission_idx: int = 0
var mission_prog: int = 0
var player_name: String = "Hero-4K"
var room_mode: String = "offline" # offline | public | private
var room_code: String = ""

func _ready() -> void:
	load_save()

func get_selected_hero() -> Dictionary:
	return HEROES[clampi(selected_hero_idx, 0, HEROES.size() - 1)]

func get_hero_by_id(hero_id: String) -> Dictionary:
	for h in HEROES:
		if h["id"] == hero_id:
			return h
	return HEROES[0]

func load_save() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		coins = int(parsed.get("coins", 120))
		selected_hero_idx = clampi(int(parsed.get("hero_idx", 0)), 0, HEROES.size() - 1)
		mission_idx = int(parsed.get("mission_idx", 0))
		mission_prog = int(parsed.get("mission_prog", 0))
		quality_ultra = bool(parsed.get("quality_ultra", true))
		player_name = str(parsed.get("player_name", "Hero-4K"))

func save_progress() -> void:
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({
		"coins": coins,
		"hero_idx": selected_hero_idx,
		"mission_idx": mission_idx,
		"mission_prog": mission_prog,
		"quality_ultra": quality_ultra,
		"player_name": player_name,
	}))

func resolve_building_collisions(px: float, pz: float, rad: float) -> Vector2:
	var x := px
	var z := pz
	for b in CITY_BUILDINGS:
		var hw: float = float(b["w"]) * 0.5 + rad
		var hd: float = float(b["d"]) * 0.5 + rad
		var dx := x - float(b["x"])
		var dz := z - float(b["z"])
		if absf(dx) < hw and absf(dz) < hd:
			var ox := hw - absf(dx)
			var oz := hd - absf(dz)
			if ox < oz:
				x += ox if dx >= 0.0 else -ox
			else:
				z += oz if dz >= 0.0 else -oz
	var dist := sqrt(x * x + z * z)
	var max_r := WORLD_RADIUS - rad
	if dist > max_r and dist > 0.001:
		var s := max_r / dist
		x *= s
		z *= s
	return Vector2(x, z)

func get_ground_height_at(px: float, pz: float) -> float:
	var best_y := 0.0
	for r in STUNT_RAMPS:
		var rx := float(r["x"])
		var rz := float(r["z"])
		var rw := float(r["w"])
		var rl := float(r["l"])
		var rh := float(r["h"])
		var d: String = str(r["dir"])
		var t := -1.0
		if d == "north" and absf(px - rx) <= rw * 0.5 and absf(pz - rz) <= rl * 0.5:
			t = 1.0 - (pz - (rz - rl * 0.5)) / rl
		elif d == "south" and absf(px - rx) <= rw * 0.5 and absf(pz - rz) <= rl * 0.5:
			t = (pz - (rz - rl * 0.5)) / rl
		elif d == "east" and absf(pz - rz) <= rw * 0.5 and absf(px - rx) <= rl * 0.5:
			t = (px - (rx - rl * 0.5)) / rl
		elif d == "west" and absf(pz - rz) <= rw * 0.5 and absf(px - rx) <= rl * 0.5:
			t = 1.0 - (px - (rx - rl * 0.5)) / rl
		if t >= 0.0:
			best_y = maxf(best_y, clampf(t, 0.0, 1.0) * rh)
	return best_y
