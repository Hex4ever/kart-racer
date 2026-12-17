extends RefCounted
## Builds the landscape. Uses Terrain3D when the addon is installed, and a
## plain mesh + HeightMapShape3D otherwise, so the game always runs.
## Terrain3D classes are created through ClassDB so this script still parses
## when the addon is missing.

static var used_terrain3d := false


static func build(parent: Node3D, track: TrackData) -> Node3D:
	# Terrain3D's shader is larger than WebGL's 16 KB uniform limit on many
	# browsers (Safari, most laptops), so web builds use the mesh terrain.
	if ClassDB.class_exists("Terrain3D") and not OS.has_feature("web"):
		var t := _build_terrain3d(parent, track)
		if t != null:
			used_terrain3d = true
			return t
		push_warning("Terrain3D setup failed, using the fallback terrain.")
	used_terrain3d = false
	return _build_fallback(parent, track)


# ---------------------------------------------------------------- Terrain3D

static func _build_terrain3d(parent: Node3D, track: TrackData) -> Node3D:
	var terrain = ClassDB.instantiate("Terrain3D")
	if terrain == null:
		return null
	terrain.name = "Terrain3D"
	parent.add_child(terrain)

	if terrain.material == null:
		terrain.material = ClassDB.instantiate("Terrain3DMaterial")
	# We only use 16 regions. The default cap (1024) makes the shader's uniform
	# block too big for WebGL, so the terrain wouldn't draw in browsers.
	if "max_regions" in terrain.material:
		terrain.material.max_regions = 64
	terrain.material.world_background = 0          # NONE: nothing outside regions
	terrain.material.auto_shader_enabled = true    # grass on flats, rock on slopes
	terrain.material.set_shader_param("auto_slope", 2.5)
	terrain.material.set_shader_param("blend_sharpness", 0.9)

	var assets = ClassDB.instantiate("Terrain3DAssets")
	var grass = _make_texture_asset("Grass", Color(0.17, 0.33, 0.10), Color(0.38, 0.58, 0.20), 0.05, 11, 0.85)
	var rock = _make_texture_asset("Rock", Color(0.30, 0.28, 0.26), Color(0.60, 0.56, 0.50), 0.03, 23, 0.7)
	if assets.has_method("set_texture_asset"):
		assets.set_texture_asset(0, grass)
		assets.set_texture_asset(1, rock)
	else:
		assets.set_texture(0, grass)
		assets.set_texture(1, rock)
	terrain.assets = assets

	# Full collision so CPU karts far from the camera still have ground.
	var col = terrain.get("collision")
	if col != null:
		col.mode = 3   # Terrain3DCollision.FULL_GAME
	else:
		terrain.set("collision_mode", 3)

	var img := track.make_height_image()
	terrain.data.import_images([img, null, null], Vector3(-512.0, 0.0, -512.0), 0.0, 1.0)
	return terrain


static func _make_texture_asset(asset_name: String, dark: Color, light: Color, freq: float, seed_value: int, rough: float):
	var size := 256
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.frequency = freq
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	var h_img: Image = noise.get_seamless_image(size, size)
	h_img.convert(Image.FORMAT_RGBA8)

	var alb := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var v := h_img.get_pixel(x, y).r
			var c := dark.lerp(light, v)
			c.a = v    # height for blending lives in alpha
			alb.set_pixel(x, y, c)

	var nrm: Image = h_img.duplicate()
	nrm.bump_map_to_normal_map(3.0)
	nrm.convert(Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var c := nrm.get_pixel(x, y)
			c.a = rough   # roughness lives in alpha
			nrm.set_pixel(x, y, c)

	alb.generate_mipmaps()
	nrm.generate_mipmaps()

	var ta = ClassDB.instantiate("Terrain3DTextureAsset")
	ta.name = asset_name
	ta.albedo_texture = ImageTexture.create_from_image(alb)
	ta.normal_texture = ImageTexture.create_from_image(nrm)
	ta.uv_scale = 0.15
	return ta


# ---------------------------------------------------------------- Fallback

static func _build_fallback(parent: Node3D, track: TrackData) -> Node3D:
	var root := Node3D.new()
	root.name = "FallbackTerrain"
	parent.add_child(root)

	# Visual mesh on a 4 m grid, coloured by slope.
	var step := 2                       # every 2nd heightfield sample
	var n := TrackData.GRID / step + 1
	var spacing := TrackData.CELL * step
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	verts.resize(n * n)
	cols.resize(n * n)
	norms.resize(n * n)
	var grass := Color(0.26, 0.45, 0.16)
	var rock := Color(0.45, 0.42, 0.38)
	for j in n:
		for i in n:
			var x := -TrackData.WORLD_HALF + i * spacing
			var z := -TrackData.WORLD_HALF + j * spacing
			var h := track.height_at(x, z)
			var hx := track.height_at(x + 1.0, z) - track.height_at(x - 1.0, z)
			var hz := track.height_at(x, z + 1.0) - track.height_at(x, z - 1.0)
			var nn := Vector3(-hx, 2.0, -hz).normalized()
			verts[j * n + i] = Vector3(x, h, z)
			norms[j * n + i] = nn
			cols[j * n + i] = grass.lerp(rock, smoothstep(0.85, 0.7, nn.y))
	var idx := PackedInt32Array()
	idx.resize((n - 1) * (n - 1) * 6)
	var k := 0
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			idx[k] = a
			idx[k + 1] = a + 1
			idx[k + 2] = a + n
			idx[k + 3] = a + 1
			idx[k + 4] = a + n + 1
			idx[k + 5] = a + n
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	root.add_child(mi)

	# Collision at 1 m resolution from the same heightmap Terrain3D would use.
	var img := track.make_height_image()
	var shape := HeightMapShape3D.new()
	shape.map_width = img.get_width()
	shape.map_depth = img.get_height()
	shape.map_data = img.get_data().to_float32_array()
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var cs := CollisionShape3D.new()
	cs.shape = shape
	# HeightMapShape3D is centred; shift so sample 0 sits at -512.
	cs.position = Vector3(-0.5, 0.0, -0.5)
	body.add_child(cs)
	root.add_child(body)
	return root
