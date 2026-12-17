class_name CameraRig
extends Node3D
## Drag-orbit third-person camera with terrain clamping and speed FOV.

var cam: Camera3D
var target: Node3D
var yaw := 0.0
var elev := 0.30
var dist := 8.5
var target_dist := 8.5
var height_fn: Callable
var follow_height := 1.5
var smoothing := 7.0
var shake := 0.0
var cur_pos := Vector3.ZERO
var base_fov := 70.0
var want_fov := 70.0
var started := false


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "FollowCam"
	cam.fov = base_fov
	cam.near = 0.12
	cam.far = 6500.0
	add_child(cam)


func snap() -> void:
	started = false


func orbit(dx: float, dy: float) -> void:
	yaw -= dx * 0.006
	elev = clampf(elev + dy * 0.0045, 0.02, 1.30)


func zoom(amount: float) -> void:
	target_dist = clampf(target_dist + amount, 4.0, 30.0)


func _process(delta: float) -> void:
	if target == null:
		return
	dist = lerpf(dist, target_dist, minf(1.0, 5.0 * delta))
	var focus := target.global_position + Vector3(0, follow_height, 0)
	var off := Vector3(sin(yaw) * cos(elev), sin(elev), cos(yaw) * cos(elev)) * dist
	var want := focus + off
	if height_fn.is_valid():
		var ground := float(height_fn.call(want.x, want.z)) + 1.4
		if want.y < ground:
			want.y = ground
	if not started:
		cur_pos = want
		started = true
	cur_pos = cur_pos.lerp(want, minf(1.0, smoothing * delta))
	if shake > 0.001:
		cur_pos += Vector3(randf_range(-shake, shake), randf_range(-shake, shake),
				randf_range(-shake, shake)) * 0.35
		shake = maxf(0.0, shake - delta * 2.2)
	cam.global_position = cur_pos
	cam.look_at(focus, Vector3.UP)
	want_fov = base_fov + clampf((dist - 8.5) * 0.9, -6.0, 12.0)
	cam.fov = lerpf(cam.fov, want_fov, minf(1.0, 4.0 * delta))
