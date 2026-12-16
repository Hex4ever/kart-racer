class_name TrackData
extends RefCounted
## Generates the race line (a closed Curve3D) and a heightfield for the
## landscape. The road corridor is carved flat into the heightfield so the
## Terrain3D surface (or the fallback mesh) meets the road mesh cleanly.

const WORLD_HALF := 512.0          # world spans -512..512 on X and Z
const CELL := 2.0                  # heightfield spacing in metres
const GRID := 512                  # cells across (GRID + 1 samples)
const ROAD_HALF_WIDTH := 9.0
const SHOULDER := 14.0             # blend distance from road edge to hills
const ROAD_SINK := 0.3             # terrain sits this far under the asphalt

var curve := Curve3D.new()
var length := 0.0
var heights := PackedFloat32Array()   # (GRID + 1)^2 samples, row major (z, x)
var noise := FastNoiseLite.new()


func _init(seed_value: int = 7) -> void:
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.0035
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 4
	_build_curve()
	_build_heights()


## Natural landscape height before the road is carved in.
func base_height(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 28.0 + 8.0
	var d := Vector2(x, z).length()
	h += smoothstep(340.0, 490.0, d) * 75.0   # mountain ring around the valley
	return h


func _build_curve() -> void:
	var n := 360
	var pts: Array[Vector3] = []
	for i in n:
		var t := TAU * float(i) / float(n)
		var r := 250.0 + 55.0 * sin(2.0 * t + 0.6) + 35.0 * cos(3.0 * t) + 15.0 * sin(5.0 * t)
		pts.append(Vector3(cos(t) * r, 0.0, sin(t) * r * 0.85))

	# Road elevation follows the land, smoothed so grades stay drivable.
	var hs := PackedFloat32Array()
	hs.resize(n)
	for i in n:
		hs[i] = base_height(pts[i].x, pts[i].z)
	for pass_i in 8:
		var tmp := hs.duplicate()
		for i in n:
			var s := 0.0
			for k in range(-5, 6):
				s += tmp[(i + k + n) % n]
			hs[i] = s / 11.0

	curve.bake_interval = 1.0
	for i in n:
		curve.add_point(Vector3(pts[i].x, hs[i], pts[i].z))
	curve.add_point(Vector3(pts[0].x, hs[0], pts[0].z))   # close the loop
	length = curve.get_baked_length()


func _build_heights() -> void:
	var n := GRID + 1
	heights.resize(n * n)
	var best_d := PackedFloat32Array()
	best_d.resize(n * n)
	best_d.fill(1.0e9)
	var road_h := PackedFloat32Array()
	road_h.resize(n * n)

	for j in n:
		var wz := -WORLD_HALF + j * CELL
		for i in n:
			heights[j * n + i] = base_height(-WORLD_HALF + i * CELL, wz)

	# Stamp the distance to the race line around every road sample.
	var reach := ROAD_HALF_WIDTH + SHOULDER
	var r_cells := ceili(reach / CELL) + 1
	var off := 0.0
	while off < length:
		var p := curve.sample_baked(off)
		var ci := roundi((p.x + WORLD_HALF) / CELL)
		var cj := roundi((p.z + WORLD_HALF) / CELL)
		for dj in range(-r_cells, r_cells + 1):
			var jj := cj + dj
			if jj < 0 or jj >= n:
				continue
			var wz := -WORLD_HALF + jj * CELL - p.z
			for di in range(-r_cells, r_cells + 1):
				var ii := ci + di
				if ii < 0 or ii >= n:
					continue
				var wx := -WORLD_HALF + ii * CELL - p.x
				var d := sqrt(wx * wx + wz * wz)
				var idx := jj * n + ii
				if d < best_d[idx]:
					best_d[idx] = d
					road_h[idx] = p.y
		off += CELL

	for idx in n * n:
		var d := best_d[idx]
		if d < reach:
			var w := 1.0 - smoothstep(ROAD_HALF_WIDTH + 1.5, reach, d)
			heights[idx] = lerpf(heights[idx], road_h[idx] - ROAD_SINK, w)


## Bilinear height lookup on the generated heightfield.
func height_at(x: float, z: float) -> float:
	var n := GRID + 1
	var fx := clampf((x + WORLD_HALF) / CELL, 0.0, GRID - 0.001)
	var fz := clampf((z + WORLD_HALF) / CELL, 0.0, GRID - 0.001)
	var i := int(fx)
	var j := int(fz)
	var tx := fx - i
	var tz := fz - j
	var h00 := heights[j * n + i]
	var h10 := heights[j * n + i + 1]
	var h01 := heights[(j + 1) * n + i]
	var h11 := heights[(j + 1) * n + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


## Heightmap image at 1 m per pixel covering -512..511, for Terrain3D.
func make_height_image() -> Image:
	var n := GRID + 1
	var img := Image.create_from_data(n, n, false, Image.FORMAT_RF, heights.to_byte_array())
	# 513 -> 1026 is an exact 0.5 ratio, so pixel k samples grid point k / 2.
	img.resize(n * 2, n * 2, Image.INTERPOLATE_BILINEAR)
	return img.get_region(Rect2i(0, 0, 1024, 1024))


## Position and orientation helpers along the race line.
func point_at(offset: float) -> Vector3:
	return curve.sample_baked(fposmod(offset, length))


func tangent_at(offset: float) -> Vector3:
	var a := point_at(offset - 1.0)
	var b := point_at(offset + 1.0)
	var t := b - a
	t.y = 0.0
	return t.normalized()


func right_at(offset: float) -> Vector3:
	return tangent_at(offset).cross(Vector3.UP).normalized()


func closest_offset(pos: Vector3) -> float:
	return curve.get_closest_offset(pos)
