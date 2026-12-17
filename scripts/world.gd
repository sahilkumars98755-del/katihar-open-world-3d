class_name WorldBuilder
extends Node3D
## Builds the whole Seemanchal open world from the baked OSM + SRTM dataset:
## SRTM terrain, OSM road ribbons, railway, Ganga/Kosi river ribbons, town
## clusters, farmland trees, streetlights and story landmarks.
## Everything is merged into a handful of draw calls so a phone can hold 60 fps.

var geo: GeoData
var lamps: Array = []                 # Vector3 pole base positions
var anchors: Dictionary = {}          # story location name -> Vector3
var mask_w := 200
var mask_h := 200
var road_mask := PackedByteArray()

const KEY_POINTS := {
	"jct": [25.5394, 87.5718],
	"mirchaibari": [25.5480, 87.5820],
	"bazar_samiti": [25.5330, 87.5760],
	"manihari_ghat": [25.3383, 87.6208],
	"kursela": [25.4053, 87.2448],
	"korha": [25.4875, 87.4562],
	"pranpur": [25.5731, 87.6588],
	"barsoi": [25.6447, 87.9236],
	"purnia": [25.7771, 87.4753],
}

const PALETTE := [
	Color(0.60, 0.56, 0.48), Color(0.68, 0.60, 0.46), Color(0.53, 0.41, 0.33),
	Color(0.64, 0.64, 0.62), Color(0.46, 0.50, 0.48), Color(0.72, 0.66, 0.52),
]


func build(g: GeoData) -> void:
	geo = g
	for k in KEY_POINTS:
		var c: Array = KEY_POINTS[k]
		var v := GeoData.project(float(c[0]), float(c[1]))
		anchors[k] = Vector3(v.x, g.height_at(v.x, v.y), v.y)
	_build_mask()
	_build_terrain()
	_build_roads()
	_build_rails()
	_build_rivers()
	_build_water()
	_build_towns()
	_build_trees()
	_build_lamps()
	_build_landmarks()
	_build_labels()


# ------------------------------------------------------------------ helpers
func _mat(color: Color, rough: float, metal: float, vertex_color: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if vertex_color:
		m.vertex_color_use_as_albedo = true
	return m


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-9:
		return
	if n.y < 0.0:
		n = -n
	n = n.normalized()
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(a)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(c)


func _ribbon(st: SurfaceTool, pts: PackedVector2Array, width: float, col: Color,
		y_off: float, shade: bool) -> void:
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var d := b - a
		if d.length() < 0.05:
			continue
		var n := Vector2(-d.y, d.x).normalized() * (width * 0.5)
		var a1 := Vector3(a.x - n.x, 0.0, a.y - n.y)
		var a2 := Vector3(a.x + n.x, 0.0, a.y + n.y)
		var b1 := Vector3(b.x - n.x, 0.0, b.y - n.y)
		var b2 := Vector3(b.x + n.x, 0.0, b.y + n.y)
		a1.y = geo.height_at(a1.x, a1.z) + y_off
		a2.y = geo.height_at(a2.x, a2.z) + y_off
		b1.y = geo.height_at(b1.x, b1.z) + y_off
		b2.y = geo.height_at(b2.x, b2.z) + y_off
		var c1 := col
		var c2 := col
		if shade:
			var k := 0.94 + 0.06 * sin(a.x * 0.11 + a.y * 0.07)
			c1 = Color(col.r * k, col.g * k, col.b * k, col.a)
			c2 = Color(col.r * k * 0.98, col.g * k * 0.98, col.b * k * 0.98, col.a)
		_tri(st, a1, a2, b2, c1)
		_tri(st, a1, b2, b1, c2)


func _add_mesh(st: SurfaceTool, mat: Material, name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# -------------------------------------------------------------- road mask
func _build_mask() -> void:
	road_mask.resize(mask_w * mask_h)
	road_mask.fill(0)
	for r in geo.roads:
		var pts: PackedVector2Array = r["pts"]
		var w := GeoData.road_width(str(r["cls"])) * 2.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var steps := int(a.distance_to(b) / 5.0) + 1
			for s in steps:
				_mark(a.lerp(b, float(s) / float(steps)), w)


func _mark(p: Vector2, radius: float) -> void:
	var c := _cell(p)
	var span := int(radius / ((geo.x_max - geo.x_min) / float(mask_w))) + 1
	for dz in range(-span, span + 1):
		for dx in range(-span, span + 1):
			var x := c.x + dx
			var y := c.y + dz
			if x >= 0 and y >= 0 and x < mask_w and y < mask_h:
				road_mask[y * mask_w + x] = 1


func _cell(p: Vector2) -> Vector2i:
	var u := (p.x - geo.x_min) / maxf(0.001, geo.x_max - geo.x_min)
	var v := (p.y - geo.z_min) / maxf(0.001, geo.z_max - geo.z_min)
	return Vector2i(clampi(int(u * float(mask_w)), 0, mask_w - 1),
			clampi(int(v * float(mask_h)), 0, mask_h - 1))


func near_road(p: Vector2) -> bool:
	var c := _cell(p)
	return road_mask[c.y * mask_w + c.x] == 1


# ------------------------------------------------------------------ terrain
func _build_terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := geo.gw
	var rows := geo.gh
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	for j in rows:
		for i in cols:
			var x := geo.grid_x(i)
			var z := geo.grid_z(j)
			var y := geo.height_at(x, z)
			verts.append(Vector3(x, y, z))
			colors.append(_ground_color(x, z, y))
	for j in range(rows - 1):
		for i in range(cols - 1):
			var i0 := j * cols + i
			var i1 := i0 + 1
			var i2 := i0 + cols
			var i3 := i2 + 1
			_tri(st, verts[i0], verts[i1], verts[i3], colors[i0])
			_tri(st, verts[i0], verts[i3], verts[i2], colors[i0])
	var mat := _mat(Color.WHITE, 0.96, 0.0, true)
	var mi := _add_mesh(st, mat, "Terrain")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	var cs := CollisionShape3D.new()
	cs.shape = mi.mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)


func _ground_color(x: float, z: float, y: float) -> Color:
	var n := sin(x * 0.061) * cos(z * 0.073) + 0.5 * sin(x * 0.017 + 2.1) * sin(z * 0.021)
	var t := clampf(n * 0.5 + 0.5, 0.0, 1.0)
	var green := Color(0.20, 0.30, 0.15)
	var dry := Color(0.44, 0.40, 0.23)
	var c := green.lerp(dry, t * 0.6)
	# higher ground reads a little drier and lighter
	var hk := clampf((y - geo.e_min) / maxf(1.0, geo.e_max - geo.e_min), 0.0, 1.0)
	c = c.lerp(Color(0.50, 0.47, 0.34), hk * 0.45)
	return c


# -------------------------------------------------------------------- roads
func _build_roads() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in geo.roads:
		var cls := str(r["cls"])
		_ribbon(st, r["pts"], GeoData.road_width(cls), GeoData.road_color(cls), 0.35, true)
	_add_mesh(st, _mat(Color.WHITE, 0.62, 0.05, true), "Roads")

	var st2 := SurfaceTool.new()
	st2.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in geo.roads:
		var cls := str(r["cls"])
		if cls == "trunk" or cls == "primary" or cls == "motorway":
			_ribbon(st2, r["pts"], 0.5, Color(0.85, 0.80, 0.55, 1.0), 0.42, false)
	_add_mesh(st2, _mat(Color(0.85, 0.80, 0.55), 0.5, 0.0, false), "RoadLines")


func _build_rails() -> void:
	if geo.railways.is_empty():
		return
	var bed := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail := SurfaceTool.new()
	rail.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in geo.railways:
		var pts: PackedVector2Array = r["pts"]
		_ribbon(bed, pts, 7.0, Color(0.32, 0.29, 0.25), 0.30, true)
		_ribbon(rail, _offset(pts, 1.6), 0.7, Color(0.62, 0.62, 0.66), 0.55, false)
		_ribbon(rail, _offset(pts, -1.6), 0.7, Color(0.62, 0.62, 0.66), 0.55, false)
	_add_mesh(bed, _mat(Color.WHITE, 0.9, 0.0, true), "RailBed")
	_add_mesh(rail, _mat(Color(0.62, 0.62, 0.66), 0.35, 0.7, false), "RailSteel")


func _offset(pts: PackedVector2Array, d: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var a := pts[maxi(0, i - 1)]
		var b := pts[mini(pts.size() - 1, i + 1)]
		var dir := (b - a)
		if dir.length() < 0.001:
			dir = Vector2(1, 0)
		dir = dir.normalized()
		out.append(pts[i] + Vector2(-dir.y, dir.x) * d)
	return out


func _river_width(n: String) -> float:
	var l := n.to_lower()
	if l.find("ganga") >= 0 or l.find("ganges") >= 0:
		return 46.0
	if l.find("kosi") >= 0 or l.find("koshi") >= 0:
		if l.find("river") >= 0 or l.length() <= 8:
			return 30.0
		return 8.0
	if l.find("mahananda") >= 0 or l.find("sona") >= 0:
		return 18.0
	return 12.0


func _build_rivers() -> void:
	if geo.rivers.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in geo.rivers:
		var w := _river_width(str(r["name"]))
		_ribbon(st, r["pts"], w, Color(0.13, 0.32, 0.42, 0.92), 0.22, false)
	var mat := _mat(Color(0.13, 0.32, 0.42, 0.92), 0.06, 0.45, true)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_add_mesh(st, mat, "Rivers")


func _build_water() -> void:
	if geo.water.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for w in geo.water:
		var pts: PackedVector2Array = w["pts"]
		if pts.size() < 3 or pts.size() > 60:
			continue
		var bmin := Vector2(1e9, 1e9)
		var bmax := Vector2(-1e9, -1e9)
		for p in pts:
			bmin = Vector2(minf(bmin.x, p.x), minf(bmin.y, p.y))
			bmax = Vector2(maxf(bmax.x, p.x), maxf(bmax.y, p.y))
		if bmax.x - bmin.x > 150.0 or bmax.y - bmin.y > 150.0:
			continue
		var c := Vector2.ZERO
		for p in pts:
			c += p
		c /= float(pts.size())
		var cy := geo.height_at(c.x, c.y) + 0.22
		var center := Vector3(c.x, cy, c.y)
		for i in pts.size():
			var p1 := pts[i]
			var p2 := pts[(i + 1) % pts.size()]
			var v1 := Vector3(p1.x, geo.height_at(p1.x, p1.y) + 0.22, p1.y)
			var v2 := Vector3(p2.x, geo.height_at(p2.x, p2.y) + 0.22, p2.y)
			_tri(st, center, v1, v2, Color(0.14, 0.34, 0.44, 0.9))
	var mat := _mat(Color(0.14, 0.34, 0.44, 0.9), 0.08, 0.4, true)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_add_mesh(st, mat, "Water")


# -------------------------------------------------------------------- towns
func _build_towns() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	var xf: Array = []
	var cl: Array = []
	for p in geo.places:
		var kind := str(p["kind"])
		var cnt := 0
		var rad := 0.0
		match kind:
			"city":
				cnt = 130
				rad = 58.0
			"town":
				cnt = 48
				rad = 34.0
			"suburb", "neighbourhood":
				cnt = 30
				rad = 26.0
			"village":
				cnt = 16
				rad = 19.0
			_:
				cnt = 0
		if cnt == 0:
			continue
		var pos: Vector2 = p["pos"]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(str(p["name"]))
		for k in cnt:
			var ang := rng.randf() * TAU
			var rr := sqrt(rng.randf()) * rad
			var px := pos.x + cos(ang) * rr
			var pz := pos.y + sin(ang) * rr
			if near_road(Vector2(px, pz)):
				continue
			var w := rng.randf_range(4.5, 11.0)
			var d := rng.randf_range(4.5, 10.0)
			var h := rng.randf_range(3.0, 11.0)
			if kind == "city" and rng.randf() < 0.08:
				h = rng.randf_range(14.0, 26.0)
			var y := geo.height_at(px, pz)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(w, h, d))
			xf.append(Transform3D(b, Vector3(px, y + h * 0.5, pz)))
			cl.append(PALETTE[rng.randi_range(0, PALETTE.size() - 1)])
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cl[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Buildings"
	mmi.multimesh = mm
	mmi.material_override = _mat(Color.WHITE, 0.82, 0.0, true)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)


func _build_trees() -> void:
	var trunk := CylinderMesh.new()
	trunk.top_radius = 0.35
	trunk.bottom_radius = 0.5
	trunk.height = 5.0
	trunk.radial_segments = 5
	var leaf := SphereMesh.new()
	leaf.radius = 3.2
	leaf.height = 6.4
	leaf.radial_segments = 6
	leaf.rings = 3

	var mm1 := MultiMesh.new()
	mm1.transform_format = MultiMesh.TRANSFORM_3D
	mm1.mesh = trunk
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	mm2.use_colors = true
	mm2.mesh = leaf

	var t1: Array = []
	var t2: Array = []
	var c2: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260417
	var tries := 0
	while t1.size() < 1400 and tries < 9000:
		tries += 1
		var x := rng.randf_range(geo.x_min, geo.x_max)
		var z := rng.randf_range(geo.z_min, geo.z_max)
		var p := Vector2(x, z)
		if near_road(p):
			continue
		var y := geo.height_at(x, z)
		var s := rng.randf_range(0.7, 1.5)
		t1.append(Transform3D(Basis().scaled(Vector3(s, s, s)), Vector3(x, y + 2.5 * s, z)))
		t2.append(Transform3D(Basis().scaled(Vector3(s * 1.1, s, s * 1.1)),
				Vector3(x, y + 6.0 * s, z)))
		c2.append(Color(0.16, 0.30, 0.13).lerp(Color(0.28, 0.38, 0.16), rng.randf()))
	mm1.instance_count = t1.size()
	mm2.instance_count = t2.size()
	for i in t1.size():
		mm1.set_instance_transform(i, t1[i])
	for i in t2.size():
		mm2.set_instance_transform(i, t2[i])
		mm2.set_instance_color(i, c2[i])
	var n1 := MultiMeshInstance3D.new()
	n1.name = "Trunks"
	n1.multimesh = mm1
	n1.material_override = _mat(Color(0.26, 0.19, 0.13), 0.9, 0.0, false)
	n1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n1)
	var n2 := MultiMeshInstance3D.new()
	n2.name = "Canopy"
	n2.multimesh = mm2
	n2.material_override = _mat(Color.WHITE, 0.85, 0.0, true)
	n2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n2)


func _build_lamps() -> void:
	var pole := CylinderMesh.new()
	pole.top_radius = 0.16
	pole.bottom_radius = 0.22
	pole.height = 9.0
	pole.radial_segments = 5
	var head := BoxMesh.new()
	head.size = Vector3(1.6, 0.4, 0.7)

	var mm1 := MultiMesh.new()
	mm1.transform_format = MultiMesh.TRANSFORM_3D
	mm1.mesh = pole
	var mm2 := MultiMesh.new()
	mm2.transform_format = MultiMesh.TRANSFORM_3D
	mm2.mesh = head

	var t1: Array = []
	var t2: Array = []
	for r in geo.roads:
		var cls := str(r["cls"])
		if cls != "trunk" and cls != "primary" and cls != "secondary":
			continue
		var pts: PackedVector2Array = r["pts"]
		var acc := 0.0
		for i in range(pts.size() - 1):
			var a := pts[i]
			var b := pts[i + 1]
			var seg := a.distance_to(b)
			if seg < 0.001:
				continue
			acc += seg
			if acc < 70.0:
				continue
			acc = 0.0
			var dir := (b - a).normalized()
			var side := Vector2(-dir.y, dir.x) * (GeoData.road_width(cls) * 0.5 + 1.6)
			var p := b + side
			var y := geo.height_at(p.x, p.y)
			lamps.append(Vector3(p.x, y, p.y))
			t1.append(Transform3D(Basis(), Vector3(p.x, y + 4.5, p.y)))
			t2.append(Transform3D(Basis(), Vector3(p.x, y + 8.9, p.y)))
	mm1.instance_count = t1.size()
	mm2.instance_count = t2.size()
	for i in t1.size():
		mm1.set_instance_transform(i, t1[i])
	for i in t2.size():
		mm2.set_instance_transform(i, t2[i])
	var n1 := MultiMeshInstance3D.new()
	n1.name = "LampPoles"
	n1.multimesh = mm1
	n1.material_override = _mat(Color(0.24, 0.25, 0.27), 0.7, 0.4, false)
	add_child(n1)
	var n2 := MultiMeshInstance3D.new()
	n2.name = "LampHeads"
	n2.multimesh = mm2
	var hm := _mat(Color(1.0, 0.86, 0.55), 0.4, 0.0, false)
	hm.emission_enabled = true
	hm.emission = Color(1.0, 0.78, 0.42)
	hm.emission_energy_multiplier = 2.4
	n2.material_override = hm
	add_child(n2)


# ---------------------------------------------------------------- landmarks
func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, emissive := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := _mat(col, 0.75, 0.05, false)
	if emissive:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 2.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(mi)
	return mi


func _build_landmarks() -> void:
	# Katihar Junction goods yard + station block
	var jct: Vector3 = anchors["jct"]
	var station := Node3D.new()
	station.name = "KatiharJunction"
	add_child(station)
	_box(station, Vector3(26, 0.8, 13), Vector3(0, 0.4, 0), Color(0.55, 0.54, 0.50))
	_box(station, Vector3(20, 7.0, 9.0), Vector3(0, 3.9, -7.5), Color(0.72, 0.68, 0.58))
	_box(station, Vector3(22, 0.7, 11.0), Vector3(0, 7.6, -7.5), Color(0.38, 0.30, 0.26))
	_box(station, Vector3(7.0, 4.0, 0.5), Vector3(0, 2.4, -3.0), Color(0.20, 0.22, 0.24))
	_box(station, Vector3(3.0, 1.2, 0.4), Vector3(-8.0, 6.2, -3.0), Color(1.0, 0.85, 0.45), true)
	station.position = jct

	# Bazar Samiti / Tingachiya market sheds
	var bs: Vector3 = anchors["bazar_samiti"]
	var market := Node3D.new()
	market.name = "BazarSamiti"
	add_child(market)
	for i in 4:
		var x := -18.0 + float(i) * 12.0
		_box(market, Vector3(9, 0.5, 14), Vector3(x, 3.4, 0), Color(0.44, 0.36, 0.30))
		_box(market, Vector3(0.5, 3.4, 0.5), Vector3(x - 3.6, 1.7, -6.0), Color(0.35, 0.33, 0.30))
		_box(market, Vector3(0.5, 3.4, 0.5), Vector3(x + 3.6, 1.7, 6.0), Color(0.35, 0.33, 0.30))
	_box(market, Vector3(10, 6, 8), Vector3(28, 3, -10), Color(0.58, 0.50, 0.42))
	market.position = bs

	# Mirchaibari power substation
	var mir: Vector3 = anchors["mirchaibari"]
	var sub := Node3D.new()
	sub.name = "MirchaibariSubstation"
	add_child(sub)
	for i in 3:
		var x := -14.0 + float(i) * 14.0
		_box(sub, Vector3(1.0, 16.0, 1.0), Vector3(x, 8.0, 0), Color(0.30, 0.31, 0.33))
		_box(sub, Vector3(9.0, 0.8, 0.8), Vector3(x, 15.0, 0), Color(0.26, 0.27, 0.29))
	_box(sub, Vector3(6, 4, 4), Vector3(0, 2, 9), Color(0.42, 0.44, 0.40))
	_box(sub, Vector3(1.2, 1.2, 1.2), Vector3(0, 6.5, 9), Color(1.0, 0.35, 0.25), true)
	sub.position = mir

	# Manihari Ghat: river steps, jetty and moored boats
	var ghat: Vector3 = anchors["manihari_ghat"]
	var g := Node3D.new()
	g.name = "ManihariGhat"
	add_child(g)
	for i in 5:
		_box(g, Vector3(22, 0.6, 2.2), Vector3(0, -0.3 * float(i), 3.0 + float(i) * 2.2),
				Color(0.60, 0.58, 0.52))
	_box(g, Vector3(3.0, 1.0, 26.0), Vector3(0, 0.5, 18.0), Color(0.35, 0.28, 0.22))
	_box(g, Vector3(8, 3.2, 6), Vector3(-16, 1.6, -2), Color(0.55, 0.48, 0.38))
	for i in 3:
		_box(g, Vector3(3.0, 1.0, 9.0), Vector3(8.0 + float(i) * 5.0, 0.6, 22.0),
				Color(0.30, 0.34, 0.38))
	g.position = ghat

	# Kursela bridge over the Kosi on the NH-31 corridor
	var kur: Vector3 = anchors["kursela"]
	var bridge := Node3D.new()
	bridge.name = "KurselaBridge"
	add_child(bridge)
	_box(bridge, Vector3(9.0, 1.2, 190.0), Vector3(0, 7.0, 0), Color(0.44, 0.44, 0.46))
	for i in 7:
		var z := -85.0 + float(i) * 28.0
		_box(bridge, Vector3(6.0, 7.0, 3.0), Vector3(0, 3.5, z), Color(0.38, 0.38, 0.40))
	_box(bridge, Vector3(1.0, 2.4, 190.0), Vector3(-4.4, 8.6, 0), Color(0.55, 0.55, 0.58))
	_box(bridge, Vector3(1.0, 2.4, 190.0), Vector3(4.4, 8.6, 0), Color(0.55, 0.55, 0.58))
	bridge.position = kur

	# Barsoi cold-storage warehouse, the syndicate front
	var bar: Vector3 = anchors["barsoi"]
	var wh := Node3D.new()
	wh.name = "BarsoiWarehouse"
	add_child(wh)
	_box(wh, Vector3(40, 12, 26), Vector3(0, 6, 0), Color(0.52, 0.50, 0.47))
	_box(wh, Vector3(41, 0.8, 27), Vector3(0, 12.3, 0), Color(0.30, 0.30, 0.31))
	_box(wh, Vector3(9, 7, 0.6), Vector3(0, 3.5, 13.2), Color(0.22, 0.24, 0.26))
	_box(wh, Vector3(2.0, 0.8, 0.4), Vector3(-8, 10.0, 13.2), Color(1.0, 0.30, 0.22), true)
	wh.position = bar

	# Purnia ring-road checkpoint
	var pur: Vector3 = anchors["purnia"]
	var cp := Node3D.new()
	cp.name = "PurniaCheckpoint"
	add_child(cp)
	_box(cp, Vector3(4, 3, 4), Vector3(-7, 1.5, 0), Color(0.70, 0.66, 0.55))
	_box(cp, Vector3(12, 0.5, 0.4), Vector3(0, 4.4, 0), Color(0.25, 0.25, 0.26))
	_box(cp, Vector3(1.0, 4.4, 1.0), Vector3(-7, 2.2, 0), Color(0.30, 0.30, 0.32))
	cp.position = pur


func _build_labels() -> void:
	var named := [
		["Katihar Junction", anchors["jct"]],
		["Mirchaibari", anchors["mirchaibari"]],
		["Bazar Samiti", anchors["bazar_samiti"]],
		["Manihari Ghat", anchors["manihari_ghat"]],
		["Kursela", anchors["kursela"]],
		["Korha", anchors["korha"]],
		["Pranpur", anchors["pranpur"]],
		["Barsoi", anchors["barsoi"]],
		["Purnia", anchors["purnia"]],
	]
	for entry in named:
		var pos: Vector3 = entry[1]
		var l := Label3D.new()
		l.text = str(entry[0])
		l.font_size = 96
		l.pixel_size = 0.0022
		l.modulate = Color(1.0, 0.94, 0.80, 0.95)
		l.outline_size = 22
		l.outline_modulate = Color(0.05, 0.04, 0.04, 0.85)
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.no_depth_test = false
		l.position = pos + Vector3(0, 34.0, 0)
		add_child(l)
