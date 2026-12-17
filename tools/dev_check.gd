extends SceneTree
## Dev-only: prints the baked geodata the game will load.
func _initialize() -> void:
	var g := GeoData.load_from("res://data/katihar_geo.json")
	print("ok=", g.ok, " grid=", g.gw, "x", g.gh, " elev=", g.e_min, "..", g.e_max)
	print("roads=", g.roads.size(), " rail=", g.railways.size(), " rivers=", g.rivers.size(),
			" water=", g.water.size(), " places=", g.places.size(), " landmarks=", g.landmarks.size())
	print("bounds x=", g.x_min, "..", g.x_max, " z=", g.z_min, "..", g.z_max)
	print("jct=", g.anchor("jct"), " ghat=", g.anchor("manihari_ghat"), " barsoi=", g.anchor("barsoi"))
	print("height@0,0=", g.height_at(0.0, 0.0))
	quit()
