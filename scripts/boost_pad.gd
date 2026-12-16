extends Area3D
## Dash panel on the road: instant boost when driven over.

var _mat: StandardMaterial3D
var _t := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.2, 2.0, 4.5)
	cs.shape = shape
	cs.position.y = 0.6
	add_child(cs)

	# Chevron texture pointing forward (-Z)
	var img := Image.create_empty(32, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 32:
			var cx := absf(x - 15.5)
			var band := fposmod(y + cx * 1.2, 24.0)
			var on := band < 9.0
			img.set_pixel(x, y, Color(1.0, 0.85, 0.1) if on else Color(1.0, 0.35, 0.0))
	_mat = StandardMaterial3D.new()
	_mat.albedo_texture = ImageTexture.create_from_image(img)
	_mat.emission_enabled = true
	_mat.emission_texture = _mat.albedo_texture
	_mat.emission_energy_multiplier = 1.5
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(3.0, 4.2)
	mi.mesh = plane
	mi.material_override = _mat
	mi.position.y = 0.1
	add_child(mi)
	body_entered.connect(_on_body_entered)


func _process(dt: float) -> void:
	_t += dt
	_mat.uv1_offset.y = fposmod(_t * 1.5, 1.0)


func _on_body_entered(body: Node3D) -> void:
	if body is Kart:
		var k := body as Kart
		k.start_boost(0.9)
		k.speed = maxf(k.speed, Kart.MAX_SPEED)
