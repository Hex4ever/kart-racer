extends Node3D
## Thrown forward in an arc. Explodes when a kart touches it or when the
## fuse runs out, spinning out every kart inside the blast.

const FUSE := 3.0
const BLAST_RADIUS := 8.0

var owner_kart: Kart
var race
var velocity := Vector3.ZERO
var _age := 0.0
var _landed := false
var _exploded := false
var _body: MeshInstance3D
var _spark: CPUParticles3D
var _mat: StandardMaterial3D


func _ready() -> void:
	_body = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 1.1
	_body.mesh = sm
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = Color(0.08, 0.08, 0.1)
	_mat.metallic = 0.4
	_mat.roughness = 0.3
	_mat.emission_enabled = true
	_mat.emission = Color(1, 0.2, 0.05)
	_mat.emission_energy_multiplier = 0.0
	_body.material_override = _mat
	add_child(_body)

	var cap := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.15
	cm.bottom_radius = 0.18
	cm.height = 0.2
	cap.mesh = cm
	cap.position.y = 0.58
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = Color(0.6, 0.6, 0.62)
	cap_mat.metallic = 0.8
	cap.material_override = cap_mat
	add_child(cap)

	_spark = CPUParticles3D.new()
	var pm := BoxMesh.new()
	pm.size = Vector3.ONE * 0.06
	var pmat := StandardMaterial3D.new()
	pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pmat.vertex_color_use_as_albedo = true
	pm.material = pmat
	_spark.mesh = pm
	_spark.amount = 20
	_spark.lifetime = 0.35
	_spark.direction = Vector3.UP
	_spark.spread = 60.0
	_spark.initial_velocity_min = 1.5
	_spark.initial_velocity_max = 3.0
	_spark.gravity = Vector3(0, -4, 0)
	_spark.color = Color(1.0, 0.7, 0.2)
	_spark.position.y = 0.75
	add_child(_spark)


func throw(from: Vector3, forward: Vector3, kart_speed: float) -> void:
	global_position = from
	var f := Vector3(forward.x, 0.0, forward.z).normalized()
	velocity = f * (maxf(kart_speed, 0.0) + 16.0) + Vector3.UP * 9.0


func _physics_process(dt: float) -> void:
	if _exploded:
		return
	_age += dt
	# Flash faster as the fuse burns down.
	var rate := lerpf(3.0, 14.0, clampf(_age / FUSE, 0.0, 1.0))
	_mat.emission_energy_multiplier = 3.0 if fmod(_age * rate, 1.0) < 0.5 else 0.0

	if not _landed:
		velocity.y -= 25.0 * dt
		var next := global_position + velocity * dt
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(global_position, next + Vector3.DOWN * 0.55, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and velocity.y < 0.0:
			global_position = hit.position + Vector3.UP * 0.55
			_landed = true
		else:
			global_position = next

	if _age >= FUSE:
		_explode()
		return
	if race != null and _age > 0.4:
		for k in race.karts:
			if k == owner_kart and _age < 2.0:
				continue   # don't let the thrower drive straight into it
			if k.global_position.distance_to(global_position) < 1.8:
				_explode()
				return
	if global_position.y < -100.0:
		queue_free()


func _explode() -> void:
	_exploded = true
	_body.visible = false
	_spark.emitting = false
	if race != null:
		for k in race.karts:
			if k.global_position.distance_to(global_position) < BLAST_RADIUS:
				k.hit()

	# Expanding fireball
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	ball.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.55, 0.1, 0.85)
	ball.material_override = m
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.2)
	light.light_energy = 8.0
	light.omni_range = 18.0
	add_child(light)

	var tw := create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * BLAST_RADIUS, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.5)
	tw.tween_property(light, "light_energy", 0.0, 0.5)
	tw.chain().tween_callback(queue_free)
