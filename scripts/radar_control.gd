extends Control
class_name RadarControl

var player_pos: Vector3 = Vector3.ZERO
var player_yaw: float = 0.0
var vehicles: Array = []
var bots: Array = []
var remotes: Array = []

func _draw() -> void:
	var sz := size
	var r := minf(sz.x, sz.y) * 0.5
	var center := sz * 0.5
	draw_circle(center, r - 2.0, Color(0.02, 0.06, 0.16, 0.86))
	draw_arc(center, r - 2.0, 0.0, TAU, 36, Color(0.22, 0.74, 0.98, 0.7), 2.5)

	draw_line(Vector2(center.x, 4.0), Vector2(center.x, sz.y - 4.0), Color(0.45, 0.55, 0.7, 0.45), 3.0)
	draw_line(Vector2(4.0, center.y), Vector2(sz.x - 4.0, center.y), Color(0.45, 0.55, 0.7, 0.45), 3.0)

	var sc := (r - 6.0) / GameState.WORLD_RADIUS

	for v in vehicles:
		if not is_instance_valid(v):
			continue
		var armed: bool = bool(v.cfg.get("armed", false))
		var col := Color(0.29, 0.92, 0.48) if armed else Color(0.22, 0.74, 0.98)
		var pt := center + Vector2(v.position.x, v.position.z) * sc
		draw_rect(Rect2(pt - Vector2(3.0, 3.0), Vector2(6.0, 6.0)), col)

	for b in bots:
		if not b.get("alive", false):
			continue
		var bn: Node3D = b.get("node")
		if is_instance_valid(bn):
			var pt := center + Vector2(bn.position.x, bn.position.z) * sc
			draw_circle(pt, 3.2, Color(0.95, 0.25, 0.25))

	for rp in remotes:
		var rn: Node3D = rp.get("avatar")
		if is_instance_valid(rn):
			var pt := center + Vector2(rn.position.x, rn.position.z) * sc
			draw_circle(pt, 3.8, Color(0.98, 0.84, 0.20))

	# Player Arrow
	var p_pt := center + Vector2(player_pos.x, player_pos.z) * sc
	draw_circle(p_pt, 4.5, Color.WHITE)
	var fwd := Vector2(sin(player_yaw), cos(player_yaw)) * 8.0
	draw_line(p_pt, p_pt + fwd, Color(0.22, 0.95, 0.85), 2.5)
