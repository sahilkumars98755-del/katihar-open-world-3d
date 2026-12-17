class_name Vehicle
extends Node3D
## Arcade-grade drivable vehicle (SUV / motorcycle / EV auto).
## Ray-free: it rides the SRTM height field, so it is stable and cheap on phones.

var kind := "suv"
var max_speed := 30.0
var accel := 15.0
var brake_power := 34.0
var turn_rate := 1.55
var speed := 0.0
var heading := 0.0
var steer := 0.0
var driver: Player = null
var height_fn: Callable
var wheels: Array = []
var headlights: Array = []
var body: Node3D
var lights_on := false
var wheel_radius := 0.45
var lean := 0.0
var ai_mode := false
var ai_path: Array = []
var ai_idx := 0
var ai_speed := 22.0


func setup(p_kind: String, p_height: Callable) -> void:
	kind = p_kind
	height_fn = p_height
	match kind:
		"bike":
			max_speed = 34.0
			accel = 20.0
			turn_rate = 2.0
			wheel_radius = 0.34
		"auto":
			max_speed = 22.0
			accel = 11.0
			turn_rate = 1.7
			wheel_radius = 0.30
		_:
			max_speed = 31.0
			accel = 15.0
			turn_rate = 1.5
			wheel_radius = 0.45
	_build()


func _build() -> void:
	body = Node3D.new()
	body.name = "Body"
	add_child(body)
	match kind:
		"bike":
			_box(Vector3(0.42, 0.42, 1.90), Vector3(0, 0.78, 0), Color(0.14, 0.15, 0.18))
			_box(Vector3(0.34, 0.30, 0.80), Vector3(0, 1.06, -0.10), Color(0.55, 0.10, 0.10))
			_box(Vector3(0.16, 0.30, 0.16), Vector3(0, 1.22, 0.55), Color(0.16, 0.17, 0.20))
			_wheel(Vector3(0, 0.34, 0.78))
			_wheel(Vector3(0, 0.34, -0.78))
		"auto":
			_box(Vector3(1.55, 1.10, 2.40), Vector3(0, 0.85, 0), Color(0.10, 0.36, 0.20))
			_box(Vector3(1.50, 0.90, 1.10), Vector3(0, 1.75, -0.35), Color(0.12, 0.40, 0.22))
			_box(Vector3(1.30, 0.55, 0.10), Vector3(0, 1.80, 0.25), Color(0.55, 0.62, 0.70))
			_box(Vector3(0.16, 0.60, 0.16), Vector3(0, 1.55, 1.05), Color(0.16, 0.17, 0.20))
			_wheel(Vector3(-0.75, 0.30, 0.85))
			_wheel(Vector3(0.75, 0.30, 0.85))
			_wheel(Vector3(0, 0.30, -0.95))
		_:
			_box(Vector3(2.10, 0.85, 4.50), Vector3(0, 0.85, 0), Color(0.20, 0.21, 0.24))
			_box(Vector3(1.95, 0.80, 2.50), Vector3(0, 1.65, -0.20), Color(0.16, 0.17, 0.20))
			_box(Vector3(1.85, 0.55, 0.10), Vector3(0, 1.70, 1.05), Color(0.42, 0.50, 0.58))
			_box(Vector3(2.12, 0.30, 4.52), Vector3(0, 0.42, 0), Color(0.12, 0.13, 0.15))
			_box(Vector3(0.55, 0.22, 0.14), Vector3(-0.62, 0.95, 2.28), Color(1.0, 0.95, 0.80), true)
			_box(Vector3(0.55, 0.22, 0.14), Vector3(0.62, 0.95, 2.28), Color(1.0, 0.95, 0.80), true)
			_wheel(Vector3(-1.02, 0.45, 1.45))
			_wheel(Vector3(1.02, 0.45, 1.45))
			_wheel(Vector3(-1.02, 0.45, -1.45))
			_wheel(Vector3(1.02, 0.45, -1.45))
	_add_headlights()


func _box(size: Vector3, pos: Vector3, col: Color, emissive := false) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.42
	m.metallic = 0.25
	if emissive:
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 3.0
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	body.add_child(mi)


func _wheel(pos: Vector3) -> void:
	var pivot := Node3D.new()
	pivot.position = pos
	body.add_child(pivot)
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = wheel_radius
	cyl.bottom_radius = wheel_radius
	cyl.height = 0.28
	cyl.radial_segments = 10
	mi.mesh = cyl
	mi.rotation.z = PI * 0.5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.06, 0.07)
	m.roughness = 0.9
	mi.material_override = m
	pivot.add_child(mi)
	wheels.append(pivot)


func _add_headlights() -> void:
	for side in [-1.0, 1.0]:
		var holder := Node3D.new()
		holder.position = Vector3(side * (0.62 if kind != "bike" else 0.22), 0.95, 2.30)
		holder.rotation.y = PI
		add_child(holder)
		var sl := SpotLight3D.new()
		sl.spot_range = 62.0
		sl.spot_angle = 34.0
		sl.spot_attenuation = 0.8
		sl.light_energy = 6.0
		sl.light_color = Color(1.0, 0.94, 0.80)
		sl.shadow_enabled = false
		holder.add_child(sl)
		headlights.append(sl)


func set_lights(on: bool) -> void:
	lights_on = on
	for h in headlights:
		h.light_energy = 6.0 if on else 0.0


func tick(delta: float, throttle: float, steer_in: float, braking: bool) -> void:
	if braking:
		speed = move_toward(speed, 0.0, brake_power * delta)
	elif absf(throttle) > 0.06:
		speed = move_toward(speed, throttle * max_speed, accel * delta)
	else:
		speed = move_toward(speed, 0.0, 4.0 * delta)
	steer = lerpf(steer, steer_in, minf(1.0, 8.0 * delta))
	var grip := clampf(absf(speed) / maxf(1.0, max_speed), 0.0, 1.0)
	var dir_sign := 1.0 if speed >= 0.0 else -1.0
	heading += steer * turn_rate * delta * (0.35 + 0.65 * grip) * dir_sign
	position.x += sin(heading) * speed * delta
	position.z += cos(heading) * speed * delta
	if height_fn.is_valid():
		position.y = float(height_fn.call(position.x, position.z))
	rotation.y = heading
	lean = lerpf(lean, -steer * 0.07 * grip, minf(1.0, 6.0 * delta))
	body.rotation.z = lean
	body.rotation.x = lerpf(body.rotation.x, -clampf(speed / max_speed, -1.0, 1.0) * 0.02, 0.1)
	for w in wheels:
		w.rotation.x += speed * delta / maxf(0.1, wheel_radius)


func ai_tick(delta: float) -> void:
	if ai_path.is_empty():
		tick(delta, 0.0, 0.0, true)
		return
	var goal: Vector3 = ai_path[clampi(ai_idx, 0, ai_path.size() - 1)]
	var flat := Vector3(goal.x - position.x, 0, goal.z - position.z)
	if flat.length() < 12.0:
		ai_idx += 1
		if ai_idx >= ai_path.size():
			ai_idx = ai_path.size() - 1
		goal = ai_path[ai_idx]
		flat = Vector3(goal.x - position.x, 0, goal.z - position.z)
	var want := atan2(flat.x, flat.z)
	var diff := wrapf(want - heading, -PI, PI)
	var steer_in := clampf(diff * 1.6, -1.0, 1.0)
	var throttle := clampf(1.0 - absf(diff) * 0.9, 0.15, 1.0)
	speed = move_toward(speed, ai_speed * throttle, accel * delta)
	steer = lerpf(steer, steer_in, minf(1.0, 6.0 * delta))
	heading += steer * turn_rate * delta * 1.1
	position.x += sin(heading) * speed * delta
	position.z += cos(heading) * speed * delta
	if height_fn.is_valid():
		position.y = float(height_fn.call(position.x, position.z))
	rotation.y = heading
	for w in wheels:
		w.rotation.x += speed * delta / maxf(0.1, wheel_radius)


func forward() -> Vector3:
	return Vector3(sin(heading), 0, cos(heading))


func speed_kmh() -> float:
	return absf(speed) * 3.6
