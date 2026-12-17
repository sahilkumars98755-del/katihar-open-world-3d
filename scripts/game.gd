extends Node3D
## KATIHAR: SEEMANCHAL 3D
## A gritty open-world thriller across Katihar, Manihari, Kursela, Korha,
## Pranpur, Barsoi and Purnia. Everything is generated from the baked
## OpenStreetMap + SRTM dataset; the story runs as five scripted chapters.

const GEO_PATH := "res://data/katihar_geo.json"

var geo: GeoData
var world: WorldBuilder
var player: Player
var rig: CameraRig
var hud: HUD
var cine: Cutscene
var sun: DirectionalLight3D
var we: WorldEnvironment
var env: Environment
var rain: CPUParticles3D
var horn: AudioStreamPlayer

var vehicles: Array = []
var driving: Vehicle = null
var chase: Vehicle = null
var marker: Node3D = null
var lamp_lights: Array = []

var mode := "golden"
var clock := 0.0
var lamp_timer := 0.0

var story: Array = []
var chapter := 0
var step_idx := 0
var state := "boot"          # boot | intro | play | midcut | outro | free
var hold := 0.0
var end_shown := false
var cam_dist_idx := 0
var speed_hint_t := 0.0


func _ready() -> void:
	Engine.max_fps = 60
	randomize()
	geo = GeoData.load_from(GEO_PATH)
	_setup_environment()
	world = WorldBuilder.new()
	world.name = "World"
	add_child(world)
	world.build(geo)
	_setup_player()
	_setup_vehicles()
	_setup_lamp_pool()
	_setup_hud()
	_setup_cutscene()
	_setup_audio()
	apply_mode("golden")
	story = _story()
	hud.show_title("KATIHAR", "SEEMANCHAL 3D  ·  an undercover thriller")
	state = "intro"
	_start_chapter(0)


# ------------------------------------------------------------------ setup
func _h(x: float, z: float) -> float:
	return geo.height_at(x, z)


func _setup_environment() -> void:
	we = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_curve = 0.18
	sm.ground_curve = 0.05
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.85
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.glow_enabled = false
	env.ssao_enabled = false
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.0022
	env.fog_light_color = Color(0.82, 0.68, 0.50)
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.4
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.06
	env.adjustment_saturation = 1.10
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 240.0
	sun.directional_shadow_split_1 = 0.25
	sun.shadow_bias = 0.05
	sun.shadow_normal_bias = 1.4
	add_child(sun)

	rain = CPUParticles3D.new()
	rain.name = "MonsoonRain"
	rain.amount = 420
	rain.lifetime = 1.4
	rain.emitting = false
	rain.local_coords = false
	var pm := BoxMesh.new()
	pm.size = Vector3(0.05, 0.9, 0.05)
	rain.mesh = pm
	rain.direction = Vector3(0, -1, 0)
	rain.spread = 8.0
	rain.gravity = Vector3(0, -38, 0)
	rain.initial_velocity_min = 22.0
	rain.initial_velocity_max = 30.0
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(90, 6, 90)
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.70, 0.78, 0.88, 0.55)
	rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain.material_override = rm
	add_child(rain)


func _setup_player() -> void:
	var start: Vector3 = world.anchors["jct"] + Vector3(15.7, 0, 114.2)
	player = Player.new()
	player.name = "Rathi"
	player.position = Vector3(start.x, _h(start.x, start.z) + 1.2, start.z)
	add_child(player)


func _setup_vehicles() -> void:
	var jct: Vector3 = world.anchors["jct"]
	_spawn_vehicle("suv", jct + Vector3(8.0, 0, 107.0), 0.5)
	_spawn_vehicle("bike", jct + Vector3(22.0, 0, 118.0), 1.2)
	_spawn_vehicle("auto", world.anchors["bazar_samiti"] + Vector3(12, 0, 6), 2.4)
	_spawn_vehicle("suv", world.anchors["manihari_ghat"] + Vector3(-10, 0, 8), 3.0)
	_spawn_vehicle("bike", world.anchors["kursela"] + Vector3(6, 0, -10), 0.2)


func _spawn_vehicle(kind: String, at: Vector3, head: float) -> Vehicle:
	var v := Vehicle.new()
	v.name = kind + "_" + str(vehicles.size())
	v.setup(kind, Callable(self, "_h"))
	v.position = Vector3(at.x, _h(at.x, at.z), at.z)
	v.heading = head
	v.rotation.y = head
	add_child(v)
	vehicles.append(v)
	return v


func _setup_lamp_pool() -> void:
	for i in 6:
		var l := OmniLight3D.new()
		l.name = "StreetLamp" + str(i)
		l.omni_range = 34.0
		l.light_energy = 0.0
		l.light_color = Color(1.0, 0.80, 0.50)
		l.shadow_enabled = false
		add_child(l)
		lamp_lights.append(l)


func _setup_hud() -> void:
	hud = HUD.new()
	hud.name = "HUD"
	add_child(hud)
	hud.move.connect(_on_move)
	hud.sprint_changed.connect(_on_sprint)
	hud.action.connect(_on_action)
	hud.look.connect(_on_look)
	hud.zoom.connect(_on_zoom)
	rig = CameraRig.new()
	rig.name = "CameraRig"
	rig.height_fn = Callable(self, "_h")
	add_child(rig)
	rig.target = player
	rig.cam.current = true


func _setup_cutscene() -> void:
	cine = Cutscene.new()
	cine.name = "Cutscene"
	cine.hud = hud
	add_child(cine)
	cine.done.connect(_on_cutscene_done)
	cine.shot_started.connect(_on_shot)


func _setup_audio() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = 22050.0
	gen.buffer_length = 0.35
	horn = AudioStreamPlayer.new()
	horn.name = "Horn"
	horn.stream = gen
	horn.volume_db = -10.0
	add_child(horn)


# ------------------------------------------------------------------- input
func _on_move(v: Vector2) -> void:
	if player != null and driving == null:
		var fwd := Vector3(-sin(rig.yaw), 0.0, -cos(rig.yaw))
		var right := Vector3(cos(rig.yaw), 0.0, -sin(rig.yaw))
		var wish := fwd * (-v.y) + right * v.x
		if wish.length() > 1.0:
			wish = wish.normalized()
		player.wish = wish


func _on_sprint(on: bool) -> void:
	if player != null:
		player.sprinting = on


func _on_look(rel: Vector2) -> void:
	if rig != null and not cine.playing:
		rig.orbit(rel.x, rel.y)


func _on_zoom(amount: float) -> void:
	if rig != null:
		rig.zoom(amount)


func _on_action(id: String) -> void:
	match id:
		"enter":
			_toggle_vehicle()
		"horn":
			_honk()
			hud.show_toast("HORN")
		"cam":
			cam_dist_idx = (cam_dist_idx + 1) % 3
			rig.target_dist = [8.5, 14.0, 20.0][cam_dist_idx]
		"skip":
			cine.stop()
		_:
			if id.begins_with("mode:"):
				apply_mode(id.substr(5))


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.keycode:
		KEY_E:
			_toggle_vehicle()
		KEY_H:
			_honk()
		KEY_C:
			cam_dist_idx = (cam_dist_idx + 1) % 3
			rig.target_dist = [8.5, 14.0, 20.0][cam_dist_idx]
		KEY_SPACE:
			cine.stop()
		KEY_1:
			apply_mode("golden")
		KEY_2:
			apply_mode("monsoon")
		KEY_3:
			apply_mode("night")


func _honk() -> void:
	if horn == null:
		return
	horn.play()
	var pb := horn.get_stream_playback()
	if pb == null:
		return
	var gen_pb := pb as AudioStreamGeneratorPlayback
	if gen_pb == null:
		return
	var frames := 6000
	var rate := 22050.0
	for i in frames:
		var tt := float(i) / rate
		var env_a := clampf(1.0 - tt / 0.27, 0.0, 1.0)
		var s := 0.0
		s += 0.35 * signf(sin(TAU * 392.0 * tt))
		s += 0.30 * signf(sin(TAU * 494.0 * tt))
		var v := s * env_a * 0.55
		gen_pb.push_frame(Vector2(v, v))


# ------------------------------------------------------------------ camera
func _focus_pos() -> Vector3:
	if driving != null:
		return driving.global_position
	return player.global_position


func _toggle_vehicle() -> void:
	if cine.playing:
		return
	if driving != null:
		var exit_pos := driving.global_position + driving.forward().rotated(Vector3.UP, 1.6) * 3.2
		driving.driver = null
		driving.set_lights(mode == "night" or mode == "monsoon")
		player.global_position = Vector3(exit_pos.x, _h(exit_pos.x, exit_pos.z) + 1.0, exit_pos.z)
		player.active = true
		player.visible = true
		driving = null
		rig.target = player
		rig.follow_height = 1.5
		rig.target_dist = 8.5
		hud.set_enter_label("ENTER")
		hud.set_speed(0.0, false)
		hud.show_toast("ON FOOT")
		return
	var best: Vehicle = null
	var best_d := 7.0
	for v in vehicles:
		var d: float = v.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = v
	if best == null:
		hud.show_toast("NO VEHICLE NEARBY")
		return
	driving = best
	driving.driver = player
	driving.set_lights(true)
	player.active = false
	player.visible = false
	player.wish = Vector3.ZERO
	rig.target = driving
	rig.follow_height = 2.4
	rig.target_dist = 12.0
	rig.yaw = driving.heading
	hud.set_enter_label("EXIT")
	hud.show_toast("DRIVING · " + best.kind.to_upper())


# ------------------------------------------------------------------- modes
func apply_mode(name: String) -> void:
	mode = name
	if hud != null:
		hud.current_mode = name
	var sm := env.sky.sky_material as ProceduralSkyMaterial
	match name:
		"monsoon":
			sun.rotation_degrees = Vector3(-52, 62, 0)
			sun.light_color = Color(0.74, 0.80, 0.90)
			sun.light_energy = 0.95
			sm.sky_top_color = Color(0.28, 0.33, 0.40)
			sm.sky_horizon_color = Color(0.52, 0.56, 0.60)
			sm.ground_horizon_color = Color(0.40, 0.42, 0.44)
			sm.ground_bottom_color = Color(0.16, 0.18, 0.19)
			env.fog_light_color = Color(0.54, 0.58, 0.62)
			env.fog_density = 0.0052
			env.ambient_light_energy = 0.95
			rain.emitting = true
		"night":
			sun.rotation_degrees = Vector3(-46, 205, 0)
			sun.light_color = Color(0.42, 0.52, 0.92)
			sun.light_energy = 0.30
			sm.sky_top_color = Color(0.015, 0.025, 0.06)
			sm.sky_horizon_color = Color(0.05, 0.07, 0.13)
			sm.ground_horizon_color = Color(0.04, 0.05, 0.08)
			sm.ground_bottom_color = Color(0.02, 0.02, 0.03)
			env.fog_light_color = Color(0.05, 0.07, 0.12)
			env.fog_density = 0.0038
			env.ambient_light_energy = 0.55
			rain.emitting = false
		_:
			sun.rotation_degrees = Vector3(-24, 118, 0)
			sun.light_color = Color(1.0, 0.74, 0.46)
			sun.light_energy = 1.75
			sm.sky_top_color = Color(0.20, 0.32, 0.56)
			sm.sky_horizon_color = Color(0.98, 0.64, 0.36)
			sm.ground_horizon_color = Color(0.72, 0.52, 0.34)
			sm.ground_bottom_color = Color(0.20, 0.17, 0.14)
			env.fog_light_color = Color(0.86, 0.66, 0.44)
			env.fog_density = 0.0022
			env.ambient_light_energy = 1.0
			rain.emitting = false
	var lamps_on: bool = name != "golden"
	for v in vehicles:
		if v != driving:
			v.set_lights(lamps_on)
	if driving != null:
		driving.set_lights(true)


# ------------------------------------------------------------------- story
func _shots_for(anchor_name: String) -> Array:
	var p: Vector3 = world.anchors[anchor_name]
	return [
		{"from": p + Vector3(-70, 46, -95), "to": p + Vector3(-28, 22, -42),
			"look": p + Vector3(0, 6, 0), "dur": 4.2, "fov": 62},
		{"from": p + Vector3(24, 9, 30), "to": p + Vector3(10, 5, 14),
			"look": p + Vector3(0, 3, 0), "dur": 3.4, "fov": 48},
	]


func _story() -> Array:
	var jct: Vector3 = world.anchors["jct"]
	var mir: Vector3 = world.anchors["mirchaibari"]
	var ghat: Vector3 = world.anchors["manihari_ghat"]
	var kur: Vector3 = world.anchors["kursela"]
	var bar: Vector3 = world.anchors["barsoi"]
	var pur: Vector3 = world.anchors["purnia"]

	return [
	{
		"title": "CH 1 · MIDNIGHT CARGO",
		"place": "Katihar Junction",
		"mode": "golden",
		"intro": [
			{"from": jct + Vector3(-110, 78, -130), "to": jct + Vector3(-46, 34, -58),
				"look": jct + Vector3(0, 8, 0), "dur": 5.0, "fov": 64,
				"sp": "NARRATOR",
				"sub": "Katihar Junction, 01:40. The last rake of the night is not on the timetable."},
			{"from": jct + Vector3(34, 11, 28), "to": jct + Vector3(12, 5, 12),
				"look": jct + Vector3(0, 3.5, 0), "dur": 3.8, "fov": 46,
				"sp": "RATHI (undercover)",
				"sub": "Eleven containers sealed at Bhagalpur. Nine on the manifest."},
			{"from": jct + Vector3(7, 3.2, -16), "to": jct + Vector3(3, 2.4, -9),
				"look": jct + Vector3(0, 2.2, 0), "dur": 3.6, "fov": 40,
				"sp": "YARD HANDLER",
				"sub": "This rake leaves at two, sahab. With you or without you."},
			{"from": jct + Vector3(0, 60, 74), "to": jct + Vector3(0, 26, 40),
				"look": jct + Vector3(0, 4, 0), "dur": 3.4, "fov": 70,
				"sp": "",
				"sub": "Find the goods yard. Do not let it roll."},
		],
		"steps": [
			{"kind": "reach", "at": "jct", "r": 34.0,
				"text": "Reach the goods yard at Katihar Junction"},
			{"kind": "cutscene", "shots": [
				{"from": jct + Vector3(-9, 3.4, -13), "to": jct + Vector3(-4, 2.8, -7),
					"look": jct + Vector3(0, 2.4, 0), "dur": 2.8, "fov": 42,
					"sp": "COURIER",
					"sub": "Kaun ho tum? — Get him off the rake! Go, go, go!"},
				{"from": jct + Vector3(14, 8, 22), "to": jct + Vector3(30, 5, 40),
					"look": jct + Vector3(30, 2, 46), "dur": 2.4, "fov": 52,
					"sp": "RATHI",
					"sub": "Control, cargo is running east on a bike. I'm on it."},
			]},
			{"kind": "chase", "from": "jct", "path": ["mirchaibari"], "speed": 21.0, "r": 19.0,
				"text": "Run down the fleeing courier before Mirchaibari"},
			{"kind": "toast", "text": "LEAD RECOVERED — MIRCHAIBARI SUBSTATION"},
		],
		"outro": [
			{"from": mir + Vector3(-40, 26, -52), "to": mir + Vector3(-18, 12, -26),
				"look": mir + Vector3(0, 8, 0), "dur": 3.6, "fov": 56,
				"sp": "RATHI",
				"sub": "A substation receipt in a cargo manifest. Somebody is buying darkness."},
			{"from": mir + Vector3(0, 40, 46), "to": mir + Vector3(0, 16, 22),
				"look": mir + Vector3(0, 9, 0), "dur": 2.8, "fov": 66,
				"sp": "NARRATOR",
				"sub": "Chapter 2 — Manihari Ghat."},
		],
	},
	{
		"title": "CH 2 · GHAT AT FIRST LIGHT",
		"place": "Manihari Ghat",
		"mode": "golden",
		"intro": [
			{"from": ghat + Vector3(-80, 42, 90), "to": ghat + Vector3(-30, 16, 40),
				"look": ghat + Vector3(0, 4, 12), "dur": 4.4, "fov": 62,
				"sp": "NARRATOR",
				"sub": "Manihari Ghat. The Ganga carries more than sand at four in the morning."},
			{"from": ghat + Vector3(16, 5, 24), "to": ghat + Vector3(6, 3, 12),
				"look": ghat + Vector3(0, 2.4, 6), "dur": 3.2, "fov": 44,
				"sp": "RATHI",
				"sub": "Six boats moored, three with their lights killed. Those three."},
		],
		"steps": [
			{"kind": "reach", "at": "manihari_ghat", "r": 40.0,
				"text": "Drive to Manihari Ghat and reach the jetty"},
			{"kind": "cutscene", "shots": [
				{"from": ghat + Vector3(10, 4, 20), "to": ghat + Vector3(2, 3, 8),
					"look": ghat + Vector3(-2, 2, 4), "dur": 3.0, "fov": 40,
					"sp": "BOATMAN",
					"sub": "Sahab, we only carry cement. — Cement that floats?"},
				{"from": ghat + Vector3(-16, 12, 26), "to": ghat + Vector3(-6, 7, 14),
					"look": ghat + Vector3(0, 3, 8), "dur": 2.6, "fov": 50,
					"sp": "RATHI",
					"sub": "The truck is moving. Take the embankment road, cut it off."},
			]},
			{"kind": "chase", "from": "manihari_ghat", "path": ["pranpur"], "speed": 24.0, "r": 20.0,
				"text": "Intercept the smuggling truck on the embankment road"},
			{"kind": "toast", "text": "CARGO SEIZED — 40 CRATE TRACKER FOUND"},
		],
		"outro": [
			{"from": ghat + Vector3(30, 30, -40), "to": ghat + Vector3(12, 12, -18),
				"look": ghat + Vector3(0, 4, 0), "dur": 3.2, "fov": 58,
				"sp": "RATHI",
				"sub": "Every crate is stamped for the same cold storage. Barsoi."},
		],
	},
	{
		"title": "CH 3 · BLACKOUT",
		"place": "Mirchaibari",
		"mode": "night",
		"intro": [
			{"from": mir + Vector3(-60, 34, 70), "to": mir + Vector3(-24, 14, 30),
				"look": mir + Vector3(0, 9, 0), "dur": 4.0, "fov": 60,
				"sp": "NARRATOR",
				"sub": "Mirchaibari, 22:10. The grid will fail in eleven minutes. On purpose."},
			{"from": mir + Vector3(6, 2.6, -12), "to": mir + Vector3(2, 2.2, -6),
				"look": mir + Vector3(0, 8, 0), "dur": 3.0, "fov": 40,
				"sp": "RATHI",
				"sub": "Two breakers pulled, one relay swapped. This is not a fault, it is a schedule."},
		],
		"steps": [
			{"kind": "reach", "at": "mirchaibari", "r": 32.0,
				"text": "Reach the Mirchaibari substation before the blackout"},
			{"kind": "cutscene", "shots": [
				{"from": mir + Vector3(-12, 3, -18), "to": mir + Vector3(-5, 2.4, -9),
					"look": mir + Vector3(0, 6, 0), "dur": 2.8, "fov": 42,
					"sp": "SABOTEUR",
					"sub": "Cut it. Every camera in the district goes blind in thirty seconds."},
			]},
			{"kind": "chase", "from": "mirchaibari", "path": ["bazar_samiti"], "speed": 25.0, "r": 18.0,
				"text": "Chase the saboteur before the district goes dark"},
			{"kind": "toast", "text": "GRID SAVED — 9 MINUTES TO SPARE"},
		],
		"outro": [
			{"from": mir + Vector3(0, 26, 40), "to": mir + Vector3(0, 12, 20),
				"look": mir + Vector3(0, 8, 0), "dur": 2.8, "fov": 62,
				"sp": "NARRATOR",
				"sub": "Chapter 4 — the Kosi bridge."},
		],
	},
	{
		"title": "CH 4 · KOSI BRIDGE RUN",
		"place": "Kursela",
		"mode": "monsoon",
		"intro": [
			{"from": kur + Vector3(-90, 46, 60), "to": kur + Vector3(-40, 20, 28),
				"look": kur + Vector3(0, 7, 0), "dur": 4.2, "fov": 64,
				"sp": "NARRATOR",
				"sub": "Kursela bridge, NH-31. Rain, one lane open, and a convoy that cannot stop."},
			{"from": kur + Vector3(14, 9, 26), "to": kur + Vector3(6, 6, 12),
				"look": kur + Vector3(0, 6, 0), "dur": 3.2, "fov": 50,
				"sp": "RATHI",
				"sub": "Three trucks, no plates. If one clears the bridge I lose the case."},
		],
		"steps": [
			{"kind": "reach", "at": "kursela", "r": 45.0,
				"text": "Get to the Kursela bridge on NH-31"},
			{"kind": "cutscene", "shots": [
				{"from": kur + Vector3(-10, 4, -20), "to": kur + Vector3(-4, 3, -10),
					"look": kur + Vector3(0, 7, 0), "dur": 2.4, "fov": 44,
					"sp": "CONVOY DRIVER",
					"sub": "Move! Move! The bridge is clear, take it now!"},
			]},
			{"kind": "chase", "from": "kursela", "path": ["korha"], "speed": 30.0, "r": 22.0,
				"text": "Run the convoy down before Korha"},
			{"kind": "toast", "text": "CONVOY STOPPED — LEDGER RECOVERED"},
		],
		"outro": [
			{"from": kur + Vector3(0, 30, 50), "to": kur + Vector3(0, 14, 24),
				"look": kur + Vector3(0, 8, 0), "dur": 3.0, "fov": 64,
				"sp": "RATHI",
				"sub": "Every route ends in one building. Barsoi cold storage."},
		],
	},
	{
		"title": "CH 5 · SEEMANCHAL SHOWDOWN",
		"place": "Barsoi",
		"mode": "night",
		"intro": [
			{"from": bar + Vector3(-70, 40, 70), "to": bar + Vector3(-26, 16, 28),
				"look": bar + Vector3(0, 7, 0), "dur": 4.4, "fov": 62,
				"sp": "NARRATOR",
				"sub": "Barsoi. The cold storage has been running at minus eighteen for four years."},
			{"from": bar + Vector3(12, 3.4, 22), "to": bar + Vector3(4, 2.6, 12),
				"look": bar + Vector3(0, 3, 4), "dur": 3.4, "fov": 44,
				"sp": "THE SYNDICATE",
				"sub": "You are one man, one bike and a bad radio. Sit down."},
			{"from": bar + Vector3(0, 24, 34), "to": bar + Vector3(0, 11, 18),
				"look": bar + Vector3(0, 6, 0), "dur": 2.8, "fov": 58,
				"sp": "RATHI",
				"sub": "One man is enough when the whole district is listening."},
		],
		"steps": [
			{"kind": "reach", "at": "barsoi", "r": 36.0,
				"text": "Reach the Barsoi cold storage for the final raid"},
			{"kind": "cutscene", "shots": [
				{"from": bar + Vector3(-6, 2.6, -14), "to": bar + Vector3(-2, 2.2, -6),
					"look": bar + Vector3(0, 2.6, 0), "dur": 3.0, "fov": 40,
					"sp": "RATHI",
					"sub": "Arjun Rathi, Bihar Police. This building is sealed."},
			]},
			{"kind": "toast", "text": "SYNDICATE BROKEN — CASE CLOSED"},
		],
		"outro": [
			{"from": bar + Vector3(40, 30, -50), "to": bar + Vector3(16, 12, -22),
				"look": bar + Vector3(0, 6, 0), "dur": 3.6, "fov": 60,
				"sp": "NARRATOR",
				"sub": "Five chapters. One district. The Seemanchal sleeps a little lighter."},
			{"from": pur + Vector3(-40, 40, 60), "to": pur + Vector3(-14, 16, 24),
				"look": pur + Vector3(0, 5, 0), "dur": 3.4, "fov": 64,
				"sp": "NARRATOR",
				"sub": "Katihar · Manihari · Kursela · Korha · Pranpur · Barsoi · Purnia"},
		],
	},
	]


func _start_chapter(i: int) -> void:
	chapter = i
	step_idx = 0
	if i >= story.size():
		_end_game()
		return
	var c: Dictionary = story[i]
	apply_mode(str(c.get("mode", "golden")))
	hud.set_chapter(str(c.get("title", "")), str(c.get("place", "")))
	hud.show_title(str(c.get("title", "")), str(c.get("place", "")))
	hud.set_prompt("")
	_clear_chase()
	state = "intro"
	player.active = false
	rig.cam.current = false
	cine.play(c["intro"])


func _on_shot(shot: Dictionary) -> void:
	var m := str(shot.get("mode", ""))
	if m != "":
		apply_mode(m)


func _on_cutscene_done() -> void:
	if state == "intro":
		state = "play"
		player.active = true
		rig.cam.current = true
		rig.snap()
		_step_begin()
	elif state == "midcut":
		state = "play"
		player.active = true
		rig.cam.current = true
		rig.snap()
		step_idx += 1
		_step_begin()
	elif state == "outro":
		player.active = true
		rig.cam.current = true
		rig.snap()
		_start_chapter(chapter + 1)


func _step_begin() -> void:
	var c: Dictionary = story[chapter]
	var steps: Array = c["steps"]
	if step_idx >= steps.size():
		_end_chapter()
		return
	var s: Dictionary = steps[step_idx]
	match str(s["kind"]):
		"reach":
			var p: Vector3 = world.anchors[str(s["at"])]
			_make_marker(p)
			hud.set_objective(str(s["text"]))
		"chase":
			_spawn_chase(str(s["from"]), s["path"], float(s.get("speed", 22.0)))
			hud.set_objective(str(s["text"]))
		"cutscene":
			state = "midcut"
			player.active = false
			rig.cam.current = false
			cine.play(s["shots"])
		"mode":
			apply_mode(str(s["mode"]))
			step_idx += 1
			_step_begin()
		"toast":
			hud.show_toast(str(s["text"]))
			step_idx += 1
			_step_begin()


func _end_chapter() -> void:
	var c: Dictionary = story[chapter]
	_remove_marker()
	_clear_chase()
	state = "outro"
	player.active = false
	rig.cam.current = false
	cine.play(c["outro"])


func _end_game() -> void:
	state = "free"
	end_shown = true
	_remove_marker()
	_clear_chase()
	hud.set_chapter("CASE CLOSED", "Free roam the Seemanchal")
	hud.show_title("CASE CLOSED", "Free roam · switch weather, drive anywhere")
	hud.set_objective("Free roam: explore Katihar, Manihari, Kursela, Korha, Pranpur, Barsoi, Purnia.")


# ---------------------------------------------------------------- mission fx
func _make_marker(pos: Vector3) -> void:
	_remove_marker()
	marker = Node3D.new()
	marker.name = "ObjectiveMarker"
	marker.position = Vector3(pos.x, _h(pos.x, pos.z), pos.z)
	var torus := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 6.0
	tm.outer_radius = 7.4
	torus.mesh = tm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.58, 0.14)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = Color(1.0, 0.55, 0.12)
	m.emission_energy_multiplier = 3.0
	torus.material_override = m
	torus.position.y = 0.6
	marker.add_child(torus)
	var beam := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.6
	cyl.bottom_radius = 3.4
	cyl.height = 70.0
	beam.mesh = cyl
	beam.position.y = 35.0
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.62, 0.20, 0.22)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam.material_override = bm
	marker.add_child(beam)
	add_child(marker)


func _remove_marker() -> void:
	if marker != null:
		marker.queue_free()
		marker = null


func _spawn_chase(from_name: String, path: Array, spd: float) -> void:
	_clear_chase()
	var start: Vector3 = world.anchors[from_name]
	var waypoints: Array = []
	for nm in path:
		waypoints.append(world.anchors[str(nm)])
	chase = _spawn_vehicle("suv", start + Vector3(18, 0, 26), 0.0)
	chase.ai_mode = true
	chase.ai_speed = spd
	chase.ai_path = waypoints
	chase.ai_idx = 0
	chase.set_lights(true)
	hold = 0.0


func _clear_chase() -> void:
	if chase != null:
		vehicles.erase(chase)
		chase.queue_free()
		chase = null


# ------------------------------------------------------------------- frame
func _process(delta: float) -> void:
	clock += delta
	if driving != null:
		var throttle := -hud.joy_value.y
		var steer_in := hud.joy_value.x
		var braking: bool = hud.pressed.get("sprint", false)
		driving.tick(delta, throttle, steer_in, braking)
		hud.set_speed(driving.speed_kmh(), true)
		if driving.speed > 18.0:
			rig.yaw = lerp_angle(rig.yaw, driving.heading, minf(1.0, 0.9 * delta))
	if chase != null:
		chase.ai_tick(delta)
	if marker != null:
		marker.rotate_y(delta * 0.8)
	_update_lamps(delta)
	_update_radar()
	_update_prompt()
	_check_step(delta)


func _update_prompt() -> void:
	if cine.playing or state == "free" and driving != null:
		pass
	if driving == null:
		var near: Vehicle = null
		var best := 7.0
		for v in vehicles:
			var d: float = v.global_position.distance_to(player.global_position)
			if d < best:
				best = d
				near = v
		if near != null and not cine.playing:
			hud.set_prompt("Tap ENTER to drive the " + near.kind)
		else:
			hud.set_prompt("")
	else:
		hud.set_prompt("")


func _check_step(delta: float) -> void:
	if state != "play":
		return
	var c: Dictionary = story[chapter]
	var steps: Array = c["steps"]
	if step_idx >= steps.size():
		return
	var s: Dictionary = steps[step_idx]
	match str(s["kind"]):
		"reach":
			var p: Vector3 = world.anchors[str(s["at"])]
			var d := Vector2(_focus_pos().x - p.x, _focus_pos().z - p.z).length()
			if d < float(s["r"]):
				step_idx += 1
				_remove_marker()
				_step_begin()
		"chase":
			if chase == null:
				return
			var d2 := chase.global_position.distance_to(_focus_pos())
			if d2 < float(s["r"]):
				hold += delta
				hud.set_objective(str(s["text"]) + "  [" + str(int(d2)) + " m]")
				if hold > 0.5:
					_clear_chase()
					hold = 0.0
					step_idx += 1
					_step_begin()
			else:
				hold = 0.0
				hud.set_objective(str(s["text"]) + "  [" + str(int(d2)) + " m]")


func _update_lamps(delta: float) -> void:
	lamp_timer -= delta
	if lamp_timer > 0.0:
		return
	lamp_timer = 0.35
	var want_on := mode != "golden"
	if not want_on or world.lamps.is_empty():
		for l in lamp_lights:
			l.light_energy = 0.0
		return
	var fp := _focus_pos()
	var best: Array = []
	for p in world.lamps:
		var d2: float = (p.x - fp.x) * (p.x - fp.x) + (p.z - fp.z) * (p.z - fp.z)
		if d2 > 90000.0:
			continue
		best.append([d2, p])
		if best.size() > 64:
			break
	best.sort_custom(func(a, b): return a[0] < b[0])
	for i in lamp_lights.size():
		var l: OmniLight3D = lamp_lights[i]
		if i < best.size():
			var p: Vector3 = best[i][1]
			l.global_position = Vector3(p.x, p.y + 8.6, p.z)
			l.light_energy = 1.9
		else:
			l.light_energy = 0.0


func _update_radar() -> void:
	var blips: Array = []
	if marker != null:
		blips.append({"pos": Vector2(marker.position.x, marker.position.z),
				"color": Color(1.0, 0.62, 0.15)})
	if chase != null:
		blips.append({"pos": Vector2(chase.position.x, chase.position.z),
				"color": Color(1.0, 0.25, 0.22)})
	for v in vehicles:
		if v != driving:
			blips.append({"pos": Vector2(v.position.x, v.position.z),
					"color": Color(0.55, 0.80, 1.0)})
	var fp := _focus_pos()
	var heading := rig.yaw
	if driving != null:
		heading = driving.heading
	hud.set_radar(fp, heading, blips, true)
	if rain != null:
		rain.global_position = fp + Vector3(0, 26, 0)
