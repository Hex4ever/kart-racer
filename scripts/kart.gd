class_name Kart
extends RigidBody3D
## Arcade kart. The physics body is a sliding sphere (rotation locked, no
## friction); the script sets its velocity along the ground each tick, and a
## separate top-level model is aligned to the ground for visuals.
## Drive with the player's input or with the built-in CPU driver.

signal item_changed(kart: Kart)

enum Item { NONE, BOOST, TRIPLE_BOOST, BANANA, SHELL, TRIPLE_BANANA, BOMB, LIGHTNING, SHIELD, STAR, ROCKET }
const ITEM_NAMES := ["", "BOOST", "BOOST x3", "BANANA", "SHELL", "BANANA x3", "BOMB", "LIGHTNING", "SHIELD", "STAR", "ROCKET"]
const ITEM_COLORS := [
	Color(1, 1, 1), Color(1.0, 0.55, 0.1), Color(1.0, 0.55, 0.1), Color(1.0, 0.85, 0.15), Color(0.95, 0.15, 0.15),
	Color(1.0, 0.85, 0.15), Color(0.45, 0.45, 0.5), Color(1.0, 0.95, 0.4), Color(0.3, 0.85, 1.0), Color(1.0, 0.8, 0.1),
	Color(0.75, 0.35, 1.0),
]
const ROLL_TIME := 1.1        # item roulette spin before you can use it
const SHIELD_TIME := 10.0
const STAR_TIME := 7.0
const ROCKET_TIME := 4.0
const SHRINK_TIME := 4.5

const BALL_RADIUS := 0.7
const MAX_SPEED := 30.0
const OFFROAD_SPEED := 16.0
const BOOST_EXTRA := 12.0
const ACCEL := 20.0
const BRAKE := 38.0
const REVERSE_MAX := 9.0
const STEER_RATE := 2.3
const DRIFT_MIN_SPEED := 12.0
const DRIFT_TIERS := [1.0, 2.0, 3.0]            # charge needed for blue / orange / purple
const DRIFT_BOOSTS := [0.0, 0.6, 1.0, 1.5]      # boost seconds per tier
const TIER_COLORS := [Color(1, 1, 1), Color(0.3, 0.7, 1.0), Color(1.0, 0.55, 0.1), Color(0.8, 0.3, 1.0)]

## Blender models in assets/karts, picked per racer with kart_type.
const KART_MODELS := {
	"classic": "res://assets/karts/kart_classic.glb",
	"speedster": "res://assets/karts/kart_speedster.glb",
	"bruiser": "res://assets/karts/kart_bruiser.glb",
}
## Light stat differences between the three karts (multipliers).
const KART_STATS := {
	"classic":   {"speed": 1.0,  "accel": 1.0,  "handling": 1.0,  "offroad": 1.0,  "mass": 60.0},
	"speedster": {"speed": 1.05, "accel": 0.9,  "handling": 1.08, "offroad": 0.9,  "mass": 50.0},
	"bruiser":   {"speed": 0.98, "accel": 0.88, "handling": 0.9,  "offroad": 1.2,  "mass": 90.0},
}

var is_player := false
var kart_name := "Kart"
var kart_type := "classic"
var stats: Dictionary = KART_STATS["classic"]
var body_color := Color.RED
var track: TrackData
var race        # main.gd

# Driving state
var speed := 0.0
var heading := 0.0
var grounded := false
var on_road := true
var ground_normal := Vector3.UP
var smooth_normal := Vector3.UP
var input_enabled := false

var drifting := false
var drift_dir := 0.0
var drift_charge := 0.0
var drift_visual := 0.0
var hop_time := 0.0
var boost_time := 0.0
var spin_time := 0.0
var spin_angle := 0.0
var invuln_time := 0.0

var item: Item = Item.NONE
var item_uses := 0
var item_roll := 0.0       # > 0 while the roulette is spinning
var shield_time := 0.0
var star_time := 0.0
var rocket_time := 0.0
var shrink_time := 0.0
var aura: MeshInstance3D
var aura_mat: StandardMaterial3D
var _fx_t := 0.0

# Race progress
var lap := 0
var last_offset := 0.0
var halfway := true
var finished := false
var finish_time := 0.0
var race_pos := 1
var autopilot := false

# CPU driver
var ai_lane := 0.0
var ai_speed_mult := 1.0
var ai_item_timer := 0.0
var stuck_time := 0.0

# Visual nodes
var model: Node3D
var body_pivot: Node3D
var wheels: Array[Node3D] = []
var wheel_spinners: Array[Node3D] = []
var _last_steer := 0.0
var sparks: Array[CPUParticles3D] = []
var flame: CPUParticles3D

var _drift_was_held := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 3
	stats = KART_STATS.get(kart_type, KART_STATS["classic"])
	mass = stats["mass"]
	gravity_scale = 2.2
	lock_rotation = true
	can_sleep = false
	continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.0
	pm.bounce = 0.1
	physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = BALL_RADIUS
	cs.shape = sphere
	add_child(cs)
	_build_model()


# ------------------------------------------------------------------ Model

func _build_model() -> void:
	model = Node3D.new()
	model.top_level = true
	add_child(model)
	body_pivot = Node3D.new()
	model.add_child(body_pivot)

	if not _load_glb_model():
		_build_box_model()
	_build_effects()


## Loads the Blender kart for this racer's kart_type. Returns false if the
## file is missing so the simple box kart is used instead.
func _load_glb_model() -> bool:
	var inst := Kart.instantiate_model(kart_type, body_color)
	if inst == null:
		return false
	body_pivot.add_child(inst)

	# Wheel pivots are named <Prefix>_WheelFL/FR/RL/RR. Each pivot steers;
	# a new child node holds the tyre parts and spins.
	for suffix in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		var found := inst.find_children("*" + suffix, "Node3D", true, false)
		if found.is_empty():
			continue
		var pivot := found[0] as Node3D
		var spinner := Node3D.new()
		spinner.name = "Spin"
		var parts := pivot.get_children()
		pivot.add_child(spinner)
		for part in parts:
			pivot.remove_child(part)
			spinner.add_child(part)
		wheels.append(pivot)
		wheel_spinners.append(spinner)
	return true


## Loads a kart GLB and tints its "Paint" material. Also used by the kart
## select screen. Returns null if the model file is missing.
static func instantiate_model(type: String, color: Color) -> Node3D:
	var path: String = KART_MODELS.get(type, "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	var scene: PackedScene = load(path)
	if scene == null:
		return null
	var inst := scene.instantiate() as Node3D
	tint_model(inst, color)
	return inst


static func tint_model(inst: Node, color: Color) -> void:
	for mi in inst.find_children("*", "MeshInstance3D", true, false):
		var mesh_inst := mi as MeshInstance3D
		for s in mesh_inst.mesh.get_surface_count():
			var m := mesh_inst.mesh.surface_get_material(s)
			if m != null and m.resource_name.begins_with("Paint") and m is BaseMaterial3D:
				var tinted := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
				tinted.albedo_color = color
				mesh_inst.set_surface_override_material(s, tinted)


func _build_box_model() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = body_color
	paint.metallic = 0.3
	paint.roughness = 0.35
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.08, 0.08, 0.1)
	dark.roughness = 0.6
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.95, 0.8, 0.65)

	_box(body_pivot, Vector3(1.4, 0.35, 2.2), Vector3(0, 0.45, 0), paint)          # chassis
	_box(body_pivot, Vector3(1.0, 0.3, 0.9), Vector3(0, 0.75, 0.25), dark)         # seat
	_box(body_pivot, Vector3(1.2, 0.25, 0.6), Vector3(0, 0.55, -1.05), paint)      # nose
	_box(body_pivot, Vector3(1.6, 0.08, 0.4), Vector3(0, 1.05, 1.05), paint)       # spoiler
	_box(body_pivot, Vector3(0.08, 0.35, 0.3), Vector3(0.6, 0.85, 1.05), dark)
	_box(body_pivot, Vector3(0.08, 0.35, 0.3), Vector3(-0.6, 0.85, 1.05), dark)
	var head := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.28
	hs.height = 0.56
	head.mesh = hs
	head.material_override = skin
	head.position = Vector3(0, 1.25, 0.2)
	body_pivot.add_child(head)
	var helmet := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.32
	hm.height = 0.45
	hm.is_hemisphere = true
	helmet.mesh = hm
	helmet.material_override = paint
	helmet.position = Vector3(0, 1.3, 0.2)
	body_pivot.add_child(helmet)
	_box(body_pivot, Vector3(0.9, 0.45, 0.45), Vector3(0, 0.95, 0.35), paint)      # driver torso

	var wheel_mesh := CylinderMesh.new()
	wheel_mesh.top_radius = 0.35
	wheel_mesh.bottom_radius = 0.35
	wheel_mesh.height = 0.3
	for p in [Vector3(0.8, 0.35, -0.8), Vector3(-0.8, 0.35, -0.8), Vector3(0.85, 0.38, 0.8), Vector3(-0.85, 0.38, 0.8)]:
		var holder := Node3D.new()      # steering yaw
		holder.position = p
		body_pivot.add_child(holder)
		var spinner := Node3D.new()     # rolling
		holder.add_child(spinner)
		var w := MeshInstance3D.new()
		w.mesh = wheel_mesh
		w.material_override = dark
		w.rotation.z = PI / 2.0
		spinner.add_child(w)
		wheels.append(holder)
		wheel_spinners.append(spinner)


func _build_effects() -> void:
	# Bubble used for shield / star / rocket
	aura = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.6
	sm.height = 2.6
	aura.mesh = sm
	aura_mat = StandardMaterial3D.new()
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	aura_mat.albedo_color = Color(0.3, 0.85, 1.0, 0.22)
	aura.material_override = aura_mat
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.position = Vector3(0, 0.8, 0)
	aura.visible = false
	body_pivot.add_child(aura)

	# Drift sparks at the rear wheels
	for x: float in [0.85, -0.85]:
		var p := _make_particles(0.06, 32, 0.3)
		p.position = Vector3(x, 0.1, 1.0)
		p.direction = Vector3(0, 1, 1)
		p.spread = 35.0
		p.initial_velocity_min = 3.0
		p.initial_velocity_max = 6.0
		p.gravity = Vector3(0, -12, 0)
		body_pivot.add_child(p)
		sparks.append(p)

	# Boost exhaust
	flame = _make_particles(0.18, 40, 0.25)
	flame.position = Vector3(0, 0.55, 1.25)
	flame.direction = Vector3(0, 0.2, 1)
	flame.spread = 12.0
	flame.initial_velocity_min = 6.0
	flame.initial_velocity_max = 9.0
	flame.gravity = Vector3.ZERO
	flame.color = Color(1.0, 0.6, 0.15)
	body_pivot.add_child(flame)

	# Name tag for CPU racers
	if not is_player:
		var tag := Label3D.new()
		tag.text = kart_name
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.font_size = 48
		tag.outline_size = 10
		tag.pixel_size = 0.01
		tag.position = Vector3(0, 2.4, 0)
		tag.modulate = body_color.lightened(0.3)
		tag.no_depth_test = false
		body_pivot.add_child(tag)


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _make_particles(size: float, amount: int, life: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3.ONE * size
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	m.material = mat
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.emitting = false
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	return p


# ------------------------------------------------------------------ Placement

func place_at_offset(offset: float, lane: float) -> void:
	var p := track.point_at(offset) + track.right_at(offset) * lane
	var t := track.tangent_at(offset)
	global_position = p + Vector3.UP * (BALL_RADIUS + 0.3)
	heading = atan2(-t.x, -t.z)
	linear_velocity = Vector3.ZERO
	speed = 0.0
	drifting = false
	last_offset = fposmod(offset, track.length)
	_update_model(0.0)
	reset_physics_interpolation()
	model.reset_physics_interpolation()


func respawn() -> void:
	var off := track.closest_offset(global_position)
	place_at_offset(off, 0.0)
	spin_time = 0.0
	boost_time = 0.0
	invuln_time = 1.5


func forward_flat() -> Vector3:
	return Vector3(-sin(heading), 0.0, -cos(heading))


func race_progress() -> float:
	return lap * track.length + last_offset


func is_boosting() -> bool:
	return boost_time > 0.0


func drift_tier() -> int:
	var tier := 0
	for i in DRIFT_TIERS.size():
		if drift_charge >= DRIFT_TIERS[i]:
			tier = i + 1
	return tier


# ------------------------------------------------------------------ Tick

func _physics_process(dt: float) -> void:
	if track == null:
		return
	var throttle := 0.0
	var steer := 0.0
	var drift_held := false
	var use_item := false

	if input_enabled and spin_time <= 0.0:
		if is_player and not autopilot:
			throttle = Input.get_action_strength("accelerate") - Input.get_action_strength("brake")
			steer = Input.get_axis("steer_left", "steer_right")
			drift_held = Input.is_action_pressed("drift")
			use_item = Input.is_action_just_pressed("use_item")
			if Input.is_action_just_pressed("respawn"):
				respawn()
		else:
			var ai := _ai_input(dt, ai_lane)
			throttle = ai.x
			steer = ai.y
			drift_held = ai.z > 0.5
			use_item = _ai_wants_item(dt)

	if rocket_time > 0.0 and input_enabled:
		var auto := _ai_input(dt, 0.0)
		throttle = 1.0
		steer = auto.y
		drift_held = false

	_last_steer = steer
	_ground_check()
	_update_drift(dt, steer, drift_held)
	_update_speed(dt, throttle)
	_update_heading(dt, steer)
	_apply_velocity(dt)
	_ram_check()
	if use_item:
		_use_item()
	_update_progress()
	_update_timers(dt)
	_update_model(dt)
	_check_out_of_bounds()


func _ground_check() -> void:
	var space := get_world_3d().direct_space_state
	var from := global_position
	var to := from + Vector3.DOWN * (BALL_RADIUS + 0.45)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := space.intersect_ray(q)
	grounded = not hit.is_empty()
	if grounded:
		ground_normal = hit.normal
		var col: Object = hit.collider
		on_road = col is Node and (col as Node).is_in_group("road")
	else:
		ground_normal = Vector3.UP


func _update_drift(dt: float, steer: float, held: bool) -> void:
	var just_pressed := held and not _drift_was_held
	_drift_was_held = held
	if just_pressed and grounded and hop_time <= 0.0:
		hop_time = 0.25
	if not drifting:
		if held and absf(steer) > 0.3 and speed > DRIFT_MIN_SPEED and (grounded or hop_time > 0.0):
			drifting = true
			drift_dir = signf(steer)
			drift_charge = 0.0
	else:
		# Steering into the drift charges faster, counter-steering slower.
		drift_charge += dt * (1.0 + 0.9 * maxf(0.0, steer * drift_dir) - 0.4 * maxf(0.0, -steer * drift_dir))
		if not held or speed < DRIFT_MIN_SPEED * 0.6 or spin_time > 0.0:
			var tier := drift_tier()
			if tier > 0 and spin_time <= 0.0:
				start_boost(DRIFT_BOOSTS[tier])
			drifting = false
			drift_charge = 0.0
	var tier_now := drift_tier() if drifting else 0
	for s in sparks:
		s.emitting = drifting and grounded and tier_now > 0
		s.color = TIER_COLORS[tier_now]


func _update_speed(dt: float, throttle: float) -> void:
	if rocket_time > 0.0:
		speed = move_toward(speed, MAX_SPEED * 1.5, 60.0 * dt)
		return
	var star := star_time > 0.0
	var top := MAX_SPEED * float(stats["speed"])
	if grounded and not on_road and not is_boosting() and not star:
		top = OFFROAD_SPEED * float(stats["offroad"])
	if star:
		top += 5.0
	if shrink_time > 0.0:
		top *= 0.7
	top *= ai_speed_mult
	if is_boosting():
		top = (MAX_SPEED * float(stats["speed"]) + BOOST_EXTRA) * ai_speed_mult
		speed = move_toward(speed, top, 70.0 * dt)
		return
	if spin_time > 0.0:
		speed = move_toward(speed, 0.0, 45.0 * dt)
		return
	if throttle > 0.05:
		var target := top * throttle
		if speed < target:
			speed = move_toward(speed, target, ACCEL * float(stats["accel"]) * dt)
		else:
			speed = move_toward(speed, target, 14.0 * dt)
	elif throttle < -0.05:
		if speed > 0.5:
			speed = move_toward(speed, 0.0, BRAKE * dt)
		else:
			speed = move_toward(speed, -REVERSE_MAX, ACCEL * 0.6 * dt)
	else:
		speed = move_toward(speed, 0.0, 9.0 * dt)


func _update_heading(dt: float, steer: float) -> void:
	var amount := steer
	if drifting:
		# Locked into the drift direction; steering tightens or widens it.
		amount = drift_dir * remap(steer * drift_dir, -1.0, 1.0, 0.35, 1.3)
	var speed_factor := clampf(absf(speed) / 8.0, 0.0, 1.0)
	# Slightly less agile at very high speed.
	speed_factor *= 1.0 - clampf((absf(speed) - MAX_SPEED) / 30.0, 0.0, 0.3)
	var dir := 1.0 if speed >= 0.0 else -1.0
	var rate := STEER_RATE * float(stats["handling"]) * (0.5 if not grounded else 1.0)
	heading -= amount * rate * speed_factor * dir * dt


func _apply_velocity(dt: float) -> void:
	var fwd := forward_flat()
	if grounded:
		var n := ground_normal
		var fwd_g := (fwd - n * fwd.dot(n)).normalized()
		var target := fwd_g * speed
		var v := linear_velocity
		var vn := n * v.dot(n)
		var vt := v - vn
		var grip := 3.5 if drifting else 9.0
		vt = vt.lerp(target, clampf(grip * dt, 0.0, 1.0))
		linear_velocity = vt + vn
		# If something blocks us, don't keep building phantom speed.
		var actual := linear_velocity.dot(fwd_g)
		if speed > 0.0 and actual < speed - 10.0:
			speed = maxf(actual, 0.0) + 10.0
	else:
		# A touch of air control so jumps feel steerable.
		var v := linear_velocity
		var flat := Vector3(v.x, 0.0, v.z)
		flat = flat.lerp(fwd * flat.length(), clampf(1.5 * dt, 0.0, 1.0))
		linear_velocity = Vector3(flat.x, v.y, flat.z)


func _update_progress() -> void:
	var off := track.closest_offset(global_position)
	var d := off - last_offset
	if d < -track.length * 0.5:
		if halfway:
			lap += 1
			halfway = false
			if race != null:
				race.on_kart_lap(self)
	elif d > track.length * 0.5:
		lap -= 1
		halfway = true
	if off > track.length * 0.4 and off < track.length * 0.6:
		halfway = true
	last_offset = off


func _update_timers(dt: float) -> void:
	boost_time = maxf(boost_time - dt, 0.0)
	hop_time = maxf(hop_time - dt, 0.0)
	invuln_time = maxf(invuln_time - dt, 0.0)
	if spin_time > 0.0:
		spin_time = maxf(spin_time - dt, 0.0)
		spin_angle += 14.0 * dt
	else:
		spin_angle = lerp_angle(spin_angle, 0.0, clampf(10.0 * dt, 0.0, 1.0))
	item_roll = maxf(item_roll - dt, 0.0)
	shield_time = maxf(shield_time - dt, 0.0)
	star_time = maxf(star_time - dt, 0.0)
	rocket_time = maxf(rocket_time - dt, 0.0)
	shrink_time = maxf(shrink_time - dt, 0.0)
	flame.emitting = is_boosting() or rocket_time > 0.0
	_update_aura(dt)
	if not is_player or autopilot:
		if input_enabled and absf(speed) < 2.0 and spin_time <= 0.0:
			stuck_time += dt
			if stuck_time > 2.5:
				stuck_time = 0.0
				respawn()
		else:
			stuck_time = 0.0


func _update_model(dt: float) -> void:
	var w := clampf(10.0 * dt, 0.0, 1.0) if dt > 0.0 else 1.0
	smooth_normal = smooth_normal.lerp(ground_normal, w).normalized()
	var target_drift := drift_dir * 0.45 if drifting else 0.0
	drift_visual = lerpf(drift_visual, target_drift, w)

	var n := smooth_normal
	var fwd := Basis(Vector3.UP, heading + drift_visual) * Vector3.FORWARD
	fwd = (fwd - n * fwd.dot(n)).normalized()
	var right := fwd.cross(n).normalized()
	var b := Basis(right, n, -fwd)
	model.global_transform = Transform3D(b, global_position - n * (BALL_RADIUS - 0.05))

	var hop := 0.0
	if hop_time > 0.0:
		hop = sin(PI * (1.0 - hop_time / 0.25)) * 0.35
	body_pivot.position = Vector3(0, hop, 0)
	body_pivot.rotation = Vector3(0, spin_angle, 0)
	for i in wheels.size():
		wheel_spinners[i].rotation.x -= speed * dt / 0.35
		if i < 2:
			wheels[i].rotation.y = lerpf(wheels[i].rotation.y, -_last_steer * 0.4, w)


func _update_aura(dt: float) -> void:
	_fx_t += dt
	var target_scale := 0.55 if shrink_time > 0.0 else 1.0
	body_pivot.scale = body_pivot.scale.lerp(Vector3.ONE * target_scale, clampf(6.0 * dt, 0.0, 1.0))
	if star_time > 0.0:
		aura.visible = true
		var c := Color.from_hsv(fmod(_fx_t * 1.5, 1.0), 0.8, 1.0)
		c.a = 0.35 if star_time > 1.5 or fmod(_fx_t, 0.2) < 0.1 else 0.05
		aura_mat.albedo_color = c
	elif rocket_time > 0.0:
		aura.visible = true
		aura_mat.albedo_color = Color(0.75, 0.35, 1.0, 0.3)
	elif shield_time > 0.0:
		aura.visible = true
		var a := 0.22 if shield_time > 2.0 or fmod(_fx_t, 0.25) < 0.125 else 0.05
		aura_mat.albedo_color = Color(0.3, 0.85, 1.0, a)
	else:
		aura.visible = false


## Star and Rocket knock over any kart they touch.
func _ram_check() -> void:
	if (star_time <= 0.0 and rocket_time <= 0.0) or race == null:
		return
	for k in race.karts:
		if k != self and k.global_position.distance_to(global_position) < 2.4:
			k.hit()


func is_invincible() -> bool:
	return star_time > 0.0 or rocket_time > 0.0


func _check_out_of_bounds() -> void:
	var p := global_position
	if absf(p.x) > 505.0 or absf(p.z) > 505.0 or p.y < track.height_at(p.x, p.z) - 6.0:
		respawn()


# ------------------------------------------------------------------ Boost / hits

func start_boost(seconds: float) -> void:
	boost_time = maxf(boost_time, seconds)


func hit() -> bool:
	if is_invincible() or invuln_time > 0.0 or spin_time > 0.0:
		return false
	if shield_time > 0.0:
		shield_time = 0.0       # the shield pops instead
		invuln_time = 0.6
		return false
	spin_time = 1.3
	invuln_time = 2.2
	drifting = false
	drift_charge = 0.0
	boost_time = 0.0
	speed *= 0.3
	return true


## Lightning: spin out and shrink for a few seconds.
func zap() -> void:
	if is_invincible():
		return
	shield_time = 0.0
	invuln_time = 0.0
	hit()
	shrink_time = SHRINK_TIME


# ------------------------------------------------------------------ Items

func give_item(new_item: Item) -> bool:
	if item != Item.NONE:
		return false
	item = new_item
	item_uses = 3 if new_item in [Item.TRIPLE_BOOST, Item.TRIPLE_BANANA] else 1
	item_roll = ROLL_TIME
	ai_item_timer = ROLL_TIME + randf_range(0.5, 3.0)
	item_changed.emit(self)
	return true


func _use_item() -> void:
	if item == Item.NONE or race == null or item_roll > 0.0:
		return
	match item:
		Item.BOOST, Item.TRIPLE_BOOST:
			start_boost(1.2)
			speed = maxf(speed, MAX_SPEED)
		Item.BANANA, Item.TRIPLE_BANANA:
			race.spawn_banana(self)
		Item.SHELL:
			race.spawn_shell(self)
		Item.BOMB:
			race.spawn_bomb(self)
		Item.LIGHTNING:
			race.cast_lightning(self)
		Item.SHIELD:
			shield_time = SHIELD_TIME
		Item.STAR:
			star_time = STAR_TIME
			spin_time = 0.0
			shrink_time = 0.0
		Item.ROCKET:
			rocket_time = ROCKET_TIME
			drifting = false
			spin_time = 0.0
			shrink_time = 0.0
	item_uses -= 1
	if item_uses <= 0:
		item = Item.NONE
	item_changed.emit(self)


func item_label() -> String:
	if item == Item.TRIPLE_BOOST:
		return "BOOST x%d" % item_uses
	if item == Item.TRIPLE_BANANA:
		return "BANANA x%d" % item_uses
	return ITEM_NAMES[item]


# ------------------------------------------------------------------ CPU driver

## Returns Vector3(throttle, steer, drift_held).
func _ai_input(_dt: float, lane: float) -> Vector3:
	var look := last_offset + 10.0 + absf(speed) * 0.55
	var target := track.point_at(look) + track.right_at(look) * lane
	var to := target - global_position
	to.y = 0.0
	var fwd := forward_flat()
	var angle := fwd.signed_angle_to(to, Vector3.UP)   # positive = target is to the left
	var steer := clampf(-angle * 2.6, -1.0, 1.0)
	var throttle := 1.0 if absf(angle) < 0.7 else 0.5

	# Drift through sustained corners: compare the road direction further ahead.
	var t_now := track.tangent_at(last_offset)
	var t_ahead := track.tangent_at(last_offset + 35.0)
	var bend := t_now.signed_angle_to(t_ahead, Vector3.UP)
	var drift := 0.0
	if absf(bend) > 0.45 and speed > DRIFT_MIN_SPEED + 4.0:
		drift = 1.0
	if drifting and absf(bend) < 0.15:
		drift = 0.0
	if drifting:
		steer = clampf(steer * 1.2, -1.0, 1.0)
	return Vector3(throttle, steer, drift)


func _ai_wants_item(dt: float) -> bool:
	if item == Item.NONE or item_roll > 0.0:
		return false
	ai_item_timer -= dt
	if ai_item_timer > 0.0:
		return false
	ai_item_timer = randf_range(0.6, 2.0)
	return true
