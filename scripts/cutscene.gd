class_name Cutscene
extends Node3D
## In-engine cinematic camera: eased pans and tracks, letterbox, subtitles,
## and per-shot lighting cues. Skips instantly when the player taps SKIP.

signal done
signal shot_started(shot: Dictionary)

var cam: Camera3D
var hud: HUD
var playing := false
var shots: Array = []
var idx := 0
var t := 0.0
var skip_req := false


func _ready() -> void:
	cam = Camera3D.new()
	cam.name = "CineCam"
	cam.fov = 58.0
	cam.near = 0.1
	cam.far = 7000.0
	cam.current = false
	add_child(cam)


func play(list: Array) -> void:
	if list.is_empty():
		done.emit()
		return
	shots = list
	idx = 0
	t = 0.0
	skip_req = false
	playing = true
	cam.current = true
	if hud != null:
		hud.set_letterbox(true)
		hud.set_cutscene(true)
	_begin_shot()


func stop() -> void:
	skip_req = true


func _begin_shot() -> void:
	var s: Dictionary = shots[idx]
	var from: Vector3 = s.get("from", Vector3.ZERO)
	cam.global_position = from
	var look: Vector3 = s.get("look", from + Vector3(0, 0, -1))
	if (look - from).length() > 0.4:
		cam.look_at(look, Vector3.UP)
	if hud != null:
		hud.set_subtitle(str(s.get("sp", "")), str(s.get("sub", "")))
	shot_started.emit(s)


func _process(delta: float) -> void:
	if not playing:
		return
	if skip_req:
		_finish()
		return
	var s: Dictionary = shots[idx]
	var dur: float = maxf(0.6, float(s.get("dur", 3.0)))
	t += delta
	var k: float = clampf(t / dur, 0.0, 1.0)
	var e: float = _ease(k, str(s.get("ease", "inout")))
	var from: Vector3 = s.get("from", cam.global_position)
	var to: Vector3 = s.get("to", from)
	var look_a: Vector3 = s.get("look_from", s.get("look", to))
	var look_b: Vector3 = s.get("look_to", s.get("look", to))
	cam.global_position = from.lerp(to, e)
	var look := look_a.lerp(look_b, e)
	if (look - cam.global_position).length() > 0.4:
		cam.look_at(look, Vector3.UP)
	var fov: float = float(s.get("fov", 58.0))
	cam.fov = lerpf(cam.fov, fov, minf(1.0, 3.0 * delta))
	if t >= dur:
		idx += 1
		t = 0.0
		if idx >= shots.size():
			_finish()
		else:
			_begin_shot()


func _ease(k: float, kind: String) -> float:
	match kind:
		"in":
			return k * k
		"out":
			return 1.0 - (1.0 - k) * (1.0 - k)
		"linear":
			return k
		_:
			return k * k * (3.0 - 2.0 * k)


func _finish() -> void:
	playing = false
	skip_req = false
	cam.current = false
	if hud != null:
		hud.set_letterbox(false)
		hud.set_cutscene(false)
		hud.set_subtitle("", "")
	done.emit()
