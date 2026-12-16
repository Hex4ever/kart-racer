extends Control
## Top-down track map with a dot per kart.

var race
var _pts := PackedVector2Array()
var _scale := 1.0
var _center := Vector2.ZERO


func _build() -> void:
	var track: TrackData = race.track
	var minv := Vector2(INF, INF)
	var maxv := Vector2(-INF, -INF)
	var raw := PackedVector2Array()
	var steps := 200
	for i in steps + 1:
		var p := track.point_at(track.length * i / steps)
		var v := Vector2(p.x, p.z)
		raw.append(v)
		minv = minv.min(v)
		maxv = maxv.max(v)
	_center = (minv + maxv) * 0.5
	var ext := maxv - minv
	_scale = (minf(size.x, size.y) - 20.0) / maxf(ext.x, ext.y)
	for v in raw:
		_pts.append(_to_map(v))


func _to_map(v: Vector2) -> Vector2:
	return (v - _center) * _scale + size * 0.5


func _draw() -> void:
	if race == null or race.track == null:
		return
	if _pts.is_empty():
		_build()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	draw_polyline(_pts, Color(0, 0, 0, 0.6), 9.0, true)
	draw_polyline(_pts, Color(0.85, 0.85, 0.9), 5.0, true)
	draw_circle(_pts[0], 5.0, Color.WHITE)
	for k in race.karts:
		var gp: Vector3 = k.global_position
		var m := _to_map(Vector2(gp.x, gp.z))
		var r := 7.0 if k.is_player else 5.0
		draw_circle(m, r + 1.5, Color.BLACK)
		draw_circle(m, r, k.body_color)
