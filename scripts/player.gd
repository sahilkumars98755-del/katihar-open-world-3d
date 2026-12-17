class_name Player
extends CharacterBody3D
## Third-person on-foot agent: run, sprint, idle breathing, simple limb swing.

const WALK_SPEED := 6.5
const RUN_SPEED := 13.5
const GRAVITY := 26.0

var wish := Vector3.ZERO          # world-space direction from the HUD/keyboard
var sprinting := false
var active := true
var body_root: Node3D
var leg_l: Node3D
var leg_r: Node3D
var arm_l: Node3D
var arm_r: Node3D
var phase := 0.0
var cam_yaw := 0.0


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.42
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	_build_body()


func _build_body() -> void:
	body_root = Node3D.new()
	add_child(body_root)
	var jacket := Color(0.16, 0.18, 0.22)
	var jeans := Color(0.13, 0.15, 0.20)
	var skin := Color(0.55, 0.40, 0.30)

	var torso := _mesh(Vector3(0.62, 0.78, 0.38), Vector3(0, 1.20, 0), jacket)
	torso.name = "Torso"
	_mesh(Vector3(0.66, 0.22, 0.42), Vector3(0, 0.86, 0), Color(0.10, 0.11, 0.13))
	_mesh(Vector3(0.30, 0.32, 0.30), Vector3(0, 1.72, 0), skin)
	_mesh(Vector3(0.34, 0.10, 0.36), Vector3(0, 1.90, 0), Color(0.10, 0.11, 0.14))
	# shoulder rig / radio pack, reads as a plainclothes officer
	_mesh(Vector3(0.18, 0.24, 0.12), Vector3(-0.30, 1.36, -0.20), Color(0.09, 0.10, 0.12))

	leg_l = Node3D.new()
	leg_l.position = Vector3(-0.15, 0.86, 0)
	body_root.add_child(leg_l)
	_mesh_parent(leg_l, Vector3(0.22, 0.86, 0.24), Vector3(0, -0.43, 0), jeans)
	leg_r = Node3D.new()
	leg_r.position = Vector3(0.15, 0.86, 0)
	body_root.add_child(leg_r)
	_mesh_parent(leg_r, Vector3(0.22, 0.86, 0.24), Vector3(0, -0.43, 0), jeans)

	arm_l = Node3D.new()
	arm_l.position = Vector3(-0.40, 1.50, 0)
	body_root.add_child(arm_l)
	_mesh_parent(arm_l, Vector3(0.16, 0.62, 0.20), Vector3(0, -0.31, 0), jacket)
	arm_r = Node3D.new()
	arm_r.position = Vector3(0.40, 1.50, 0)
	body_root.add_child(arm_r)
	_mesh_parent(arm_r, Vector3(0.16, 0.62, 0.20), Vector3(0, -0.31, 0), jacket)


func _mesh(size: Vector3, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.7
	mi.material_override = m
	body_root.add_child(mi)
	return mi


func _mesh_parent(parent: Node3D, size: Vector3, pos: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.75
	mi.material_override = m
	parent.add_child(mi)


func _physics_process(delta: float) -> void:
	if not active:
		velocity = Vector3.ZERO
		return
	var speed := RUN_SPEED if sprinting else WALK_SPEED
	var target := wish * speed
	velocity.x = lerpf(velocity.x, target.x, minf(1.0, 12.0 * delta))
	velocity.z = lerpf(velocity.z, target.z, minf(1.0, 12.0 * delta))
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= GRAVITY * delta
	move_and_slide()
	var moving := Vector2(velocity.x, velocity.z).length()
	if moving > 0.4:
		var face := atan2(velocity.x, velocity.z)
		rotation.y = lerp_angle(rotation.y, face, minf(1.0, 10.0 * delta))
	_animate(delta, moving)


func _animate(delta: float, moving: float) -> void:
	var amp := clampf(moving / RUN_SPEED, 0.0, 1.0)
	phase += delta * (6.0 + 9.0 * amp)
	var sw := sin(phase) * 0.9 * amp
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	arm_l.rotation.x = -sw * 0.8
	arm_r.rotation.x = sw * 0.8
	body_root.position.y = absf(sin(phase)) * 0.06 * amp
	body_root.rotation.x = lerpf(body_root.rotation.x, 0.12 * amp, minf(1.0, 8.0 * delta))
