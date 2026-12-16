extends Area3D
## Dropped hazard. Spins out the first kart that touches it.

var owner_kart: Kart
var _age := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.9
	cs.shape = shape
	cs.position.y = 0.5
	add_child(cs)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.85, 0.15)
	mat.roughness = 0.5
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.22
	mesh.height = 1.1
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.position = Vector3(0, 0.35, 0)
		mi.rotation = Vector3(deg_to_rad(65.0), TAU * i / 3.0, 0.0)
		add_child(mi)
	body_entered.connect(_on_body_entered)


func _process(dt: float) -> void:
	_age += dt


func _on_body_entered(body: Node3D) -> void:
	if not (body is Kart):
		return
	if body == owner_kart and _age < 0.8:
		return
	(body as Kart).hit()
	queue_free()
