extends Node3D
## Builds the world at startup and runs the race: countdown, laps,
## positions, items and results.

const KartScript := preload("res://scripts/kart.gd")
const ChaseCam := preload("res://scripts/chase_camera.gd")
const ItemBox := preload("res://scripts/item_box.gd")
const BoostPad := preload("res://scripts/boost_pad.gd")
const Banana := preload("res://scripts/banana.gd")
const Shell := preload("res://scripts/shell.gd")
const Bomb := preload("res://scripts/bomb.gd")
const Hud := preload("res://scripts/hud.gd")
const TerrainFactory := preload("res://scripts/terrain_factory.gd")
const TrackMeshes := preload("res://scripts/track_meshes.gd")
const InputSetup := preload("res://scripts/input_setup.gd")
const KartSelect := preload("res://scripts/kart_select.gd")

enum State { LOADING, SELECT, COUNTDOWN, RACING, FINISHED }

@export var laps := 3
@export var cpu_count := 5
@export var track_seed := 7
@export var show_kart_select := true
## Testing: every item box gives this item (NONE = normal random odds).
@export_enum("NONE", "BOOST", "TRIPLE_BOOST", "BANANA", "SHELL", "TRIPLE_BANANA", "BOMB", "LIGHTNING", "SHIELD", "STAR", "ROCKET") var debug_force_item := 0
@export_enum("classic", "speedster", "bruiser") var player_kart := "classic"
@export var player_color := Color(0.9, 0.15, 0.15)

var state := State.LOADING
var track: TrackData
var karts: Array = []
var player: Kart
var camera: ChaseCam
var hud: Hud
var countdown := 4.0
var race_time := 0.0
var finish_order: Array = []
var bananas: Array = []
var _last_count := -1


func _ready() -> void:
	InputSetup.setup()
	hud = Hud.new()
	add_child(hud)
	hud.show_loading("Building track...")
	# Let the loading text draw before the heavy generation work.
	await get_tree().process_frame
	await get_tree().process_frame
	_build_world()
	hud.hide_loading()
	if show_kart_select:
		state = State.SELECT
		var sel := KartSelect.new()
		add_child(sel)
		var picked: Array = await sel.chosen
		player_kart = picked[0]
		player_color = picked[1]
	_start_race()


## Spawns the field once the player's kart is known and starts the countdown.
func _start_race() -> void:
	_spawn_karts()
	camera.target = player
	camera.snap()
	hud.setup(self)
	state = State.COUNTDOWN


func _build_world() -> void:
	_setup_environment()
	track = TrackData.new(track_seed)
	TerrainFactory.build(self, track)
	print("Terrain: ", "Terrain3D" if TerrainFactory.used_terrain3d else "fallback mesh (install Terrain3D for the full look)")
	TrackMeshes.build_road(self, track)
	TrackMeshes.build_start_gate(self, track)
	TrackMeshes.build_scenery(self, track)
	_spawn_item_boxes()
	_spawn_boost_pads()

	camera = ChaseCam.new()
	camera.track = track
	add_child(camera)
	camera.current = true
	# Backdrop shot of the start gate while the player picks a kart.
	var gate := track.point_at(0.0)
	var fwd := track.tangent_at(0.0)
	var right := track.right_at(0.0)
	camera.global_position = gate + fwd * 22.0 + right * 10.0 + Vector3.UP * 7.0
	camera.look_at(gate + Vector3.UP * 4.0, Vector3.UP)


func _setup_environment() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.48, 0.85)
	sky_mat.sky_horizon_color = Color(0.68, 0.8, 0.95)
	sky_mat.ground_horizon_color = Color(0.68, 0.8, 0.95)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.8, 0.95)
	env.fog_density = 0.0015
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	sun.light_energy = 1.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 180.0
	add_child(sun)


func _spawn_karts() -> void:
	var colors := [Color(0.9, 0.15, 0.15), Color(0.15, 0.45, 0.95), Color(0.2, 0.8, 0.3),
		Color(0.95, 0.75, 0.1), Color(0.7, 0.3, 0.9), Color(1.0, 0.5, 0.1), Color(0.1, 0.8, 0.8), Color(0.9, 0.4, 0.7)]
	var names := ["YOU", "Bolt", "Mango", "Pixel", "Nova", "Rusty", "Zippy", "Comet"]
	# CPUs never share the player's paint.
	var cpu_colors: Array = colors.filter(func(c): return not c.is_equal_approx(player_color))
	var total := mini(cpu_count + 1, cpu_colors.size() + 1)
	var player_slot := total - 1      # start at the back, Mario Kart style
	var cpu_index := 1
	for slot in total:
		var k: Kart = KartScript.new()
		k.track = track
		k.race = self
		if slot == player_slot:
			k.is_player = true
			k.kart_name = names[0]
			k.body_color = player_color
			k.kart_type = player_kart
			player = k
		else:
			k.kart_name = names[cpu_index]
			k.body_color = cpu_colors[cpu_index - 1]
			k.ai_speed_mult = randf_range(0.9, 0.97)
			k.ai_lane = randf_range(-4.0, 4.0)
			k.kart_type = ["classic", "speedster", "bruiser"][cpu_index % 3]
			cpu_index += 1
		k.name = "Kart_" + k.kart_name
		add_child(k)
		var off := track.length - 12.0 - slot * 6.0
		var lane := -3.5 if slot % 2 == 0 else 3.5
		k.place_at_offset(off, lane)
		karts.append(k)


func _spawn_item_boxes() -> void:
	for frac in [0.1, 0.34, 0.6, 0.8]:
		var off: float = track.length * frac
		for lane in [-6.0, -2.0, 2.0, 6.0]:
			var box := ItemBox.new()
			box.race = self
			add_child(box)
			box.global_position = track.point_at(off) + track.right_at(off) * lane + Vector3.UP * 1.2


func _spawn_boost_pads() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = track_seed
	for frac in [0.25, 0.55, 0.86]:
		var off: float = track.length * frac
		var lane := rng.randf_range(-4.0, 4.0)
		var pad := BoostPad.new()
		add_child(pad)
		pad.global_transform = Transform3D(TrackMeshes.basis_at(track, off),
			track.point_at(off) + track.right_at(off) * lane + Vector3.UP * 0.05)


# ---------------------------------------------------------------- Race loop

func _physics_process(dt: float) -> void:
	match state:
		State.COUNTDOWN:
			countdown -= dt
			var c := ceili(countdown - 1.0)
			if c != _last_count:
				_last_count = c
				if c >= 1 and c <= 3:
					hud.set_center(str(c))
			if countdown <= 1.0:
				state = State.RACING
				hud.flash("GO!", 1.0)
				for k in karts:
					k.input_enabled = true
		State.RACING, State.FINISHED:
			race_time += dt
			_update_positions()
			if state == State.FINISHED:
				_refresh_results()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and state != State.LOADING and state != State.SELECT:
		get_tree().reload_current_scene()


func _update_positions() -> void:
	var sorted := karts.duplicate()
	sorted.sort_custom(func(a, b):
		if a.finished != b.finished:
			return a.finished
		if a.finished:
			return a.finish_time < b.finish_time
		return a.race_progress() > b.race_progress())
	for i in sorted.size():
		sorted[i].race_pos = i + 1


func on_kart_lap(k: Kart) -> void:
	if k.finished:
		return
	if k.lap > laps:
		k.finished = true
		k.finish_time = race_time
		finish_order.append(k)
		if k.is_player:
			k.autopilot = true
			state = State.FINISHED
			hud.flash("FINISH!", 2.0)
			_refresh_results()
	elif k.is_player and k.lap == laps:
		hud.flash("FINAL LAP", 1.5)
	elif k.is_player and k.lap > 1:
		hud.flash("LAP %d" % k.lap, 1.0)


func _refresh_results() -> void:
	var lines := ["RESULTS", ""]
	var place := 1
	for k in finish_order:
		lines.append("%d.  %-8s  %s" % [place, k.kart_name, hud._fmt_time(k.finish_time)])
		place += 1
	for k in karts:
		if not k.finished:
			lines.append("%d.  %-8s  racing..." % [place, k.kart_name])
			place += 1
	lines.append("")
	lines.append("Press ENTER to race again")
	hud.show_results(lines)


# ---------------------------------------------------------------- Items

# Item odds by race position. Weights per item; the leader gets defensive
# items, the back of the pack gets the big catch-up ones.
const ODDS_FRONT := {
	Kart.Item.BANANA: 26, Kart.Item.TRIPLE_BANANA: 14, Kart.Item.SHELL: 18, Kart.Item.BOMB: 14,
	Kart.Item.SHIELD: 18, Kart.Item.BOOST: 10,
}
const ODDS_MID := {
	Kart.Item.BANANA: 10, Kart.Item.TRIPLE_BANANA: 10, Kart.Item.SHELL: 18, Kart.Item.BOMB: 14,
	Kart.Item.SHIELD: 10, Kart.Item.BOOST: 16, Kart.Item.TRIPLE_BOOST: 10, Kart.Item.STAR: 8,
	Kart.Item.LIGHTNING: 2,
}
const ODDS_BACK := {
	Kart.Item.SHELL: 12, Kart.Item.BOMB: 8, Kart.Item.SHIELD: 5, Kart.Item.BOOST: 14,
	Kart.Item.TRIPLE_BOOST: 18, Kart.Item.STAR: 16, Kart.Item.ROCKET: 14, Kart.Item.LIGHTNING: 8,
	Kart.Item.TRIPLE_BANANA: 5,
}


func roll_item(k: Kart) -> int:
	if debug_force_item != 0:
		return debug_force_item
	var n := karts.size()
	var frac := float(k.race_pos - 1) / maxf(float(n - 1), 1.0)   # 0 = leader, 1 = last
	var table: Dictionary = ODDS_FRONT
	if frac > 0.66:
		table = ODDS_BACK
	elif frac > 0.2:
		table = ODDS_MID
	var total := 0
	for w in table.values():
		total += int(w)
	var r := randi() % total
	for it in table:
		r -= int(table[it])
		if r < 0:
			return it
	return Kart.Item.BOOST


func spawn_bomb(k: Kart) -> void:
	var b := Bomb.new()
	b.owner_kart = k
	b.race = self
	add_child(b)
	b.throw(k.global_position + k.forward_flat() * 1.5 + Vector3.UP * 1.2, k.forward_flat(), k.speed)


## Lightning: everyone except the user spins out and shrinks.
func cast_lightning(user: Kart) -> void:
	for k in karts:
		if k != user:
			k.zap()
	hud.lightning_flash(user.is_player)


func spawn_banana(k: Kart) -> void:
	var b := Banana.new()
	b.owner_kart = k
	add_child(b)
	b.global_position = _ground_point(k.global_position - k.forward_flat() * 2.6)
	bananas.append(b)
	while bananas.size() > 16:
		var old = bananas.pop_front()
		if is_instance_valid(old):
			old.queue_free()


func spawn_shell(k: Kart) -> void:
	var s := Shell.new()
	s.owner_kart = k
	s.race = self
	add_child(s)
	s.launch(k.global_position + k.forward_flat() * 2.4, k.forward_flat())


func _ground_point(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 5.0, p + Vector3.DOWN * 20.0, 1)
	var hit := space.intersect_ray(q)
	return hit.position if not hit.is_empty() else p
