extends Camera3D
## Smooth third-person chase camera. Widens the FOV while boosting.

var target: Kart
var track: TrackData
var distance := 6.5
var height := 2.6


func _ready() -> void:
	fov = 70.0
	far = 1500.0


func snap() -> void:
	if target == null:
		return
	global_position = _desired()
	look_at(target.global_position + Vector3.UP * 1.0, Vector3.UP)
	reset_physics_interpolation()


func _desired() -> Vector3:
	var back := -target.forward_flat()
	var pos := target.global_position + back * distance + Vector3.UP * height
	if track != null:
		pos.y = maxf(pos.y, track.height_at(pos.x, pos.z) + 1.2)
	return pos


func _physics_process(dt: float) -> void:
	if target == null:
		return
	global_position = global_position.lerp(_desired(), clampf(8.0 * dt, 0.0, 1.0))
	var look := target.global_position + Vector3.UP * 1.0 + target.forward_flat() * 2.0
	if global_position.distance_to(look) > 0.1:
		look_at(look, Vector3.UP)
	var target_fov := 70.0 + clampf(target.speed - 15.0, 0.0, 25.0) * 0.3
	if target.is_boosting():
		target_fov += 12.0
	fov = lerpf(fov, target_fov, clampf(4.0 * dt, 0.0, 1.0))
