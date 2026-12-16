extends Area3D
## Floating "?" box. Breaks on contact, hands out an item, respawns.

const RESPAWN := 2.5

var race
var cube: MeshInstance3D
var label: Label3D
var _respawn_timer := 0.0
var _t := 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 2.0, 1.8)
	cs.shape = shape
	add_child(cs)

	cube = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE * 1.2
	cube.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.8, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = Color(0.3, 0.5, 1.0)
	mat.emission_energy_multiplier = 0.6
	mat.metallic = 0.4
	mat.roughness = 0.1
	cube.material_override = mat
	add_child(cube)

	label = Label3D.new()
	label.text = "?"
	label.font_size = 96
	label.outline_size = 16
	label.pixel_size = 0.01
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(1, 0.95, 0.3)
	add_child(label)

	_t = randf() * TAU
	body_entered.connect(_on_body_entered)


func _process(dt: float) -> void:
	_t += dt
	cube.rotation = Vector3(_t * 0.7, _t, 0.0)
	var bob := sin(_t * 2.0) * 0.15
	cube.position.y = bob
	label.position.y = bob
	if _respawn_timer > 0.0:
		_respawn_timer -= dt
		if _respawn_timer <= 0.0:
			_set_active(true)


func _on_body_entered(body: Node3D) -> void:
	if _respawn_timer > 0.0 or not (body is Kart):
		return
	var kart := body as Kart
	if kart.item == Kart.Item.NONE and race != null:
		kart.give_item(race.roll_item(kart))
	_set_active(false)
	_respawn_timer = RESPAWN


func _set_active(on: bool) -> void:
	cube.visible = on
	label.visible = on
