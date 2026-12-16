extends Area3D
## Homing shell. Hugs the ground and curves toward the closest kart ahead.

const SPEED := 50.0
const TURN_RATE := 2.8
const LIFETIME := 7.0

var owner_kart: Kart
var race
var dir := Vector3.FORWARD
var _age := 0.0
var _target: Kart
var _mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 1.0
	cs.shape = shape
	add_child(cs)

	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 0.7
	_mesh.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.1, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(0.5, 0.0, 0.0)
	mat.metallic = 0.3
	mat.roughness = 0.2
	_mesh.material_override = mat
	add_child(_mesh)
	body_entered.connect(_on_body_entered)


func launch(from: Vector3, direction: Vector3) -> void:
	global_position = from
	dir = Vector3(direction.x, 0.0, direction.z).normalized()
	_target = _pick_target()


func _pick_target() -> Kart:
	if race == null:
		return null
	var best: Kart = null
	var best_d := 160.0
	for k in race.karts:
		if k == owner_kart:
			continue
		var to: Vector3 = k.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < best_d and dir.dot(to.normalized()) > 0.35:
			best_d = d
			best = k
	return best


func _physics_process(dt: float) -> void:
	_age += dt
	if _age > LIFETIME:
		queue_free()
		return
	if _target != null and is_instance_valid(_target):
		var to := _target.global_position - global_position
		to.y = 0.0
		var ang := dir.signed_angle_to(to, Vector3.UP)
		var turn := clampf(ang, -TURN_RATE * dt, TURN_RATE * dt)
		dir = dir.rotated(Vector3.UP, turn).normalized()
	var next := global_position + dir * SPEED * dt

	# Stick to whatever is underneath (road or terrain).
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(next + Vector3.UP * 4.0, next + Vector3.DOWN * 8.0, 1)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		queue_free()
		return
	var ground: Vector3 = hit.position
	if ground.y - global_position.y > 2.5:
		queue_free()   # ran into a hillside
		return
	global_position = ground + Vector3.UP * 0.55
	_mesh.rotate_y(12.0 * dt)


func _on_body_entered(body: Node3D) -> void:
	if not (body is Kart):
		return
	if body == owner_kart and _age < 0.5:
		return
	(body as Kart).hit()
	queue_free()
