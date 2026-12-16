extends RefCounted
## Road ribbon with curbs and lane markings, the start gate, and scenery.

const SECTION := 2.0   # metres between road cross-sections


static func build_road(parent: Node3D, track: TrackData) -> void:
	var hw := TrackData.ROAD_HALF_WIDTH
	var count := int(track.length / SECTION)
	var step := track.length / count

	var road := SurfaceTool.new()
	road.begin(Mesh.PRIMITIVE_TRIANGLES)
	var curbs := SurfaceTool.new()
	curbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lines := SurfaceTool.new()
	lines.begin(Mesh.PRIMITIVE_TRIANGLES)

	var red := Color(0.85, 0.1, 0.1)
	var white := Color(0.95, 0.95, 0.95)

	for i in count:
		var o0 := i * step
		var o1 := (i + 1) * step
		var p0 := track.point_at(o0) + Vector3.UP * 0.05
		var p1 := track.point_at(o1) + Vector3.UP * 0.05
		var r0 := track.right_at(o0)
		var r1 := track.right_at(o1)
		var v0 := o0 / (hw * 2.0)
		var v1 := o1 / (hw * 2.0)

		# Asphalt
		_quad(road,
			p0 - r0 * hw, p0 + r0 * hw, p1 + r1 * hw, p1 - r1 * hw,
			Vector2(0, v0), Vector2(1, v0), Vector2(1, v1), Vector2(0, v1), Color.WHITE)

		# Curbs: raised lip at the edge, sloping down onto the terrain
		var stripe := red if (i / 2) % 2 == 0 else white
		var down := Vector3.DOWN * (TrackData.ROAD_SINK + 0.1)
		for s: float in [-1.0, 1.0]:
			var e0 := p0 + r0 * hw * s
			var e1 := p1 + r1 * hw * s
			var l0 := p0 + r0 * (hw + 0.9) * s + Vector3.UP * 0.08
			var l1 := p1 + r1 * (hw + 0.9) * s + Vector3.UP * 0.08
			var o0v := p0 + r0 * (hw + 1.8) * s + down
			var o1v := p1 + r1 * (hw + 1.8) * s + down
			_quad(curbs, e0, l0, l1, e1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, stripe)
			_quad(curbs, l0, o0v, o1v, l1, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, stripe.darkened(0.25))

		# Dashed centre line
		if i % 3 == 0:
			var up := Vector3.UP * 0.02
			_quad(lines,
				p0 - r0 * 0.15 + up, p0 + r0 * 0.15 + up, p1 + r1 * 0.15 + up, p1 - r1 * 0.15 + up,
				Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, white)

	var asphalt := StandardMaterial3D.new()
	var tex := NoiseTexture2D.new()
	tex.seamless = true
	tex.width = 256
	tex.height = 256
	var nz := FastNoiseLite.new()
	nz.frequency = 0.08
	tex.noise = nz
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.16, 0.16, 0.18))
	ramp.set_color(1, Color(0.30, 0.30, 0.32))
	tex.color_ramp = ramp
	asphalt.albedo_texture = tex
	asphalt.roughness = 0.9
	asphalt.cull_mode = BaseMaterial3D.CULL_DISABLED

	var vc := StandardMaterial3D.new()
	vc.vertex_color_use_as_albedo = true
	vc.roughness = 0.7
	vc.cull_mode = BaseMaterial3D.CULL_DISABLED

	var road_mesh := road.commit()
	var curb_mesh := curbs.commit()
	var line_mesh := lines.commit()

	var body := StaticBody3D.new()
	body.name = "Road"
	body.add_to_group("road")
	parent.add_child(body)
	for pair in [[road_mesh, asphalt], [curb_mesh, vc], [line_mesh, vc]]:
		var mi := MeshInstance3D.new()
		mi.mesh = pair[0]
		mi.material_override = pair[1]
		body.add_child(mi)

	for m in [road_mesh, curb_mesh]:
		var shape: ConcavePolygonShape3D = m.create_trimesh_shape()
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, col: Color) -> void:
	var n := (b - a).cross(d - a).normalized()
	if n.y < 0.0:
		n = -n
	st.set_normal(n)
	st.set_color(col)
	for pair in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		st.set_uv(pair[1])
		st.add_vertex(pair[0])


static func basis_at(track: TrackData, offset: float) -> Basis:
	var fwd := track.tangent_at(offset)
	var right := fwd.cross(Vector3.UP).normalized()
	return Basis(right, Vector3.UP, -fwd)


static func build_start_gate(parent: Node3D, track: TrackData) -> void:
	var gate := Node3D.new()
	gate.name = "StartGate"
	parent.add_child(gate)
	gate.global_transform = Transform3D(basis_at(track, 0.0), track.point_at(0.0))

	# Checkered start line
	var img := Image.create_empty(16, 2, false, Image.FORMAT_RGBA8)
	for x in 16:
		for y in 2:
			img.set_pixel(x, y, Color.WHITE if (x + y) % 2 == 0 else Color.BLACK)
	var check := StandardMaterial3D.new()
	check.albedo_texture = ImageTexture.create_from_image(img)
	check.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	var line := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(TrackData.ROAD_HALF_WIDTH * 2.0, 2.0)
	line.mesh = plane
	line.material_override = check
	line.position = Vector3(0, 0.08, 0)
	gate.add_child(line)

	var pillar_mat := StandardMaterial3D.new()
	pillar_mat.albedo_color = Color(0.15, 0.15, 0.2)
	pillar_mat.metallic = 0.6
	var sx := TrackData.ROAD_HALF_WIDTH + 2.5
	for s in [-1.0, 1.0]:
		var p := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 9.0, 1.2)
		p.mesh = bm
		p.material_override = pillar_mat
		p.position = Vector3(sx * s, 4.5, 0)
		gate.add_child(p)
	var beam := MeshInstance3D.new()
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(sx * 2.0 + 1.2, 2.0, 0.8)
	beam.mesh = beam_mesh
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(0.9, 0.2, 0.1)
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(0.6, 0.1, 0.05)
	beam.material_override = beam_mat
	beam.position = Vector3(0, 9.0, 0)
	gate.add_child(beam)
	for side in [1.0, -1.0]:
		var label := Label3D.new()
		label.text = "TURBO TRAILS"
		label.font_size = 160
		label.outline_size = 24
		label.pixel_size = 0.01
		label.position = Vector3(0, 9.0, 0.45 * side)
		if side < 0.0:
			label.rotation.y = PI
		gate.add_child(label)


static func build_scenery(parent: Node3D, track: TrackData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var trunk_xf: Array[Transform3D] = []
	var crown_xf: Array[Transform3D] = []
	var rock_xf: Array[Transform3D] = []
	var clear := TrackData.ROAD_HALF_WIDTH + 12.0
	for attempt in 2200:
		var x := rng.randf_range(-470.0, 470.0)
		var z := rng.randf_range(-470.0, 470.0)
		var h := track.height_at(x, z)
		var probe := Vector3(x, h, z)
		var cp := track.curve.get_closest_point(probe)
		if Vector2(cp.x - x, cp.z - z).length() < clear:
			continue
		var s := rng.randf_range(0.8, 1.6)
		var rot := Basis(Vector3.UP, rng.randf() * TAU)
		if rng.randf() < 0.8:
			if trunk_xf.size() >= 900:
				continue
			trunk_xf.append(Transform3D(rot.scaled(Vector3.ONE * s), Vector3(x, h + 1.5 * s, z)))
			crown_xf.append(Transform3D(rot.scaled(Vector3.ONE * s), Vector3(x, h + 5.0 * s, z)))
		else:
			var rs := Vector3(rng.randf_range(1.0, 3.0), rng.randf_range(0.6, 1.8), rng.randf_range(1.0, 3.0))
			rock_xf.append(Transform3D(rot.scaled(rs), Vector3(x, h, z)))

	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.25
	trunk.bottom_radius = 0.35
	trunk.height = 3.0
	var crown := CylinderMesh.new()
	crown.top_radius = 0.0
	crown.bottom_radius = 2.2
	crown.height = 6.0
	var rock := SphereMesh.new()
	rock.radial_segments = 8
	rock.rings = 5
	_multimesh(parent, trunk, Color(0.35, 0.22, 0.12), trunk_xf)
	_multimesh(parent, crown, Color(0.12, 0.36, 0.16), crown_xf)
	_multimesh(parent, rock, Color(0.5, 0.48, 0.45), rock_xf)


static func _multimesh(parent: Node3D, mesh: Mesh, color: Color, xforms: Array[Transform3D]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	parent.add_child(mmi)
