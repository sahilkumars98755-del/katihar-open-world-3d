class_name GeoData
extends RefCounted
## Loads the baked OpenStreetMap + SRTM dataset (data/katihar_geo.json) and
## exposes it as a metric local world: x = east, z = south, y = up (metres).
## Geography is compressed 1:40 horizontally (1 world unit = 40 m of real
## ground) while everything you stand next to keeps human scale, so the whole
## Seemanchal region fits in a ~2.5 km playable world.

const ORIGIN_LAT := 25.5394
const ORIGIN_LON := 87.5718          # Katihar Junction
const METERS_TO_UNITS := 0.025       # metres -> world units
const EARTH_R := 6378137.0

var ok := false
var south := 25.15
var west := 87.05
var north := 25.95
var east := 88.05

var x_min := 0.0
var x_max := 0.0
var z_min := 0.0
var z_max := 0.0

var gw := 0
var gh := 0
var elev := PackedFloat32Array()
var e_min := 0.0
var e_max := 0.0

var roads: Array = []      # {cls, name, ref, pts: PackedVector2Array}
var railways: Array = []
var rivers: Array = []
var water: Array = []
var places: Array = []     # {name, kind, pos: Vector2}
var landmarks: Array = []  # {name, kind, pos: Vector2}
var bridges: Array = []


static func project(lat: float, lon: float) -> Vector2:
	var mx := deg_to_rad(lon - ORIGIN_LON) * EARTH_R * cos(deg_to_rad(ORIGIN_LAT))
	var my := -deg_to_rad(lat - ORIGIN_LAT) * EARTH_R
	return Vector2(mx, my) * METERS_TO_UNITS


static func load_from(path: String) -> GeoData:
	var g := GeoData.new()
	g._init_bounds()
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("GeoData: cannot open " + path)
		g._fallback_elev()
		return g
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("GeoData: invalid json in " + path)
		g._fallback_elev()
		return g
	var d: Dictionary = parsed
	var meta: Dictionary = d.get("meta", {})
	var bb: Array = meta.get("bbox", [])
	if bb.size() == 4:
		g.south = float(bb[0])
		g.west = float(bb[1])
		g.north = float(bb[2])
		g.east = float(bb[3])
	g._init_bounds()

	for r in d.get("roads", []):
		var pts := g._poly(r)
		if pts.size() >= 2:
			g.roads.append({
				"cls": str(r.get("c", "road")),
				"name": str(r.get("n", "")),
				"ref": str(r.get("ref", "")),
				"pts": pts,
			})
	for r in d.get("railways", []):
		var pts := g._poly(r)
		if pts.size() >= 2:
			g.railways.append({"name": str(r.get("n", "")), "pts": pts})
	for r in d.get("rivers", []):
		var pts := g._poly(r)
		if pts.size() >= 2:
			g.rivers.append({"name": str(r.get("n", "")), "pts": pts})
	for r in d.get("water", []):
		var pts := g._poly(r)
		if pts.size() >= 2:
			g.water.append({"name": str(r.get("n", "")), "pts": pts})

	for p in d.get("places", []):
		if p.has("x") and p.has("y"):
			g.places.append({
				"name": str(p.get("name", "?")),
				"kind": str(p.get("kind", "town")),
				"pos": Vector2(float(p["x"]), float(p["y"])) * METERS_TO_UNITS * 10.0,
			})
	for p in d.get("landmarks", []):
		if p.has("x") and p.has("y"):
			g.landmarks.append({
				"name": str(p.get("name", "?")),
				"kind": str(p.get("kind", "poi")),
				"pos": Vector2(float(p["x"]), float(p["y"])) * METERS_TO_UNITS * 10.0,
			})
	for p in d.get("bridges", []):
		if p.has("x") and p.has("y"):
			g.bridges.append({
				"name": str(p.get("name", "bridge")),
				"pos": Vector2(float(p["x"]), float(p["y"])) * METERS_TO_UNITS * 10.0,
			})

	var e: Dictionary = d.get("elevation", {})
	if e.has("data"):
		var w := int(e.get("w", 0))
		var h := int(e.get("h", 0))
		var arr: Array = e["data"]
		if w >= 2 and h >= 2 and arr.size() >= w * h:
			g.gw = w
			g.gh = h
			g.elev.resize(w * h)
			for i in range(w * h):
				g.elev[i] = float(arr[i])
			g.e_min = float(e.get("min", 0))
			g.e_max = float(e.get("max", 0))
	if g.gw < 2:
		g._fallback_elev()

	g.ok = true
	return g


func _poly(entry: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if typeof(entry) != TYPE_DICTIONARY:
		return out
	var raw: Array = entry.get("p", [])
	for pair in raw:
		if typeof(pair) == TYPE_ARRAY and pair.size() >= 2:
			out.append(Vector2(float(pair[0]), float(pair[1])) * METERS_TO_UNITS * 10.0)
	return out


func _init_bounds() -> void:
	var a := project(north, west)
	var b := project(south, east)
	x_min = minf(a.x, b.x)
	x_max = maxf(a.x, b.x)
	z_min = minf(a.y, b.y)
	z_max = maxf(a.y, b.y)


func _fallback_elev() -> void:
	gw = 4
	gh = 4
	elev.resize(16)
	for i in range(16):
		elev[i] = 32.0
	e_min = 32.0
	e_max = 32.0


func height_at(x: float, z: float) -> float:
	if gw < 2 or gh < 2:
		return 0.0
	var u := (x - x_min) / maxf(0.001, x_max - x_min)
	var v := (z - z_min) / maxf(0.001, z_max - z_min)
	u = clampf(u, 0.0, 0.999)
	v = clampf(v, 0.0, 0.999)
	var fx := u * float(gw - 1)
	var fz := v * float(gh - 1)
	var i := clampi(int(fx), 0, gw - 2)
	var j := clampi(int(fz), 0, gh - 2)
	var tx := fx - float(i)
	var tz := fz - float(j)
	var h00 := elev[j * gw + i]
	var h10 := elev[j * gw + i + 1]
	var h01 := elev[(j + 1) * gw + i]
	var h11 := elev[(j + 1) * gw + i + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func grid_x(i: int) -> float:
	return lerpf(x_min, x_max, float(i) / float(maxi(1, gw - 1)))


func grid_z(j: int) -> float:
	return lerpf(z_min, z_max, float(j) / float(maxi(1, gh - 1)))


func world_center() -> Vector3:
	return Vector3((x_min + x_max) * 0.5, height_at((x_min + x_max) * 0.5, (z_min + z_max) * 0.5),
			(z_min + z_max) * 0.5)


## Named anchor used by the story (falls back to real published coordinates).
func anchor(name: String) -> Vector3:
	var key := name.to_lower()
	for p in places:
		if str(p["name"]).to_lower().find(key) >= 0:
			var v: Vector2 = p["pos"]
			return Vector3(v.x, height_at(v.x, v.y), v.y)
	for l in landmarks:
		if str(l["name"]).to_lower().find(key) >= 0:
			var v: Vector2 = l["pos"]
			return Vector3(v.x, height_at(v.x, v.y), v.y)
	var c := project(_known_lat(key), _known_lon(key))
	return Vector3(c.x, height_at(c.x, c.y), c.y)


func _known_lat(k: String) -> float:
	if k.find("manihari") >= 0:
		return 25.3383
	if k.find("kursela") >= 0:
		return 25.4053
	if k.find("korha") >= 0:
		return 25.4875
	if k.find("pranpur") >= 0:
		return 25.5731
	if k.find("barsoi") >= 0:
		return 25.6447
	if k.find("purnia") >= 0:
		return 25.7771
	if k.find("mirchaibari") >= 0:
		return 25.5480
	if k.find("tingachiya") >= 0:
		return 25.5330
	return ORIGIN_LAT


func _known_lon(k: String) -> float:
	if k.find("manihari") >= 0:
		return 87.6208
	if k.find("kursela") >= 0:
		return 87.2448
	if k.find("korha") >= 0:
		return 87.4562
	if k.find("pranpur") >= 0:
		return 87.6588
	if k.find("barsoi") >= 0:
		return 87.9236
	if k.find("purnia") >= 0:
		return 87.4753
	if k.find("mirchaibari") >= 0:
		return 87.5820
	if k.find("tingachiya") >= 0:
		return 87.5760
	return ORIGIN_LON


func nearest_road_point(p: Vector2) -> Vector2:
	var best := p
	var best_d := 1e20
	var step := 1
	if roads.size() > 400:
		step = 3
	var i := 0
	while i < roads.size():
		var pts: PackedVector2Array = roads[i]["pts"]
		for q in pts:
			var d := q.distance_squared_to(p)
			if d < best_d:
				best_d = d
				best = q
		i += step
	return best


static func road_width(cls: String) -> float:
	match cls:
		"motorway", "trunk":
			return 9.0
		"primary":
			return 7.0
		"secondary":
			return 5.5
		"tertiary":
			return 4.0
		_:
			return 3.0


static func road_color(cls: String) -> Color:
	match cls:
		"motorway", "trunk":
			return Color(0.085, 0.085, 0.095)
		"primary":
			return Color(0.10, 0.10, 0.11)
		"secondary":
			return Color(0.13, 0.12, 0.115)
		_:
			return Color(0.17, 0.16, 0.14)
