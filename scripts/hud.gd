class_name HUD
extends CanvasLayer
## Touch-first HUD: dynamic virtual joystick (left), drag-orbit look area
## (right), sprint / enter-vehicle / horn / camera buttons, weather modes,
## cinematic letterbox + subtitles, objective banner and a radar.

signal move(vec: Vector2)
signal sprint_changed(on: bool)
signal action(id: String)
signal look(rel: Vector2)
signal zoom(amount: float)

const FONT_SIZE_BTN := 19
const JOY_RADIUS := 78.0

var overlay: Control
var root_ctl: Control
var lbl_chapter: Label
var lbl_objective: Label
var lbl_speed: Label
var lbl_sub: Label
var lbl_sub_name: Label
var lbl_title: Label
var lbl_title_sub: Label
var lbl_toast: Label
var lbl_prompt: Label

var joy_value := Vector2.ZERO
var joy_center := Vector2(170, 560)
var joy_default := Vector2(170, 560)
var joy_touch := -1
var look_touch := -1
var look_last := Vector2.ZERO
var look_second := -1
var pinch_dist := 0.0

var btn_rects: Dictionary = {}      # id -> Rect2
var btn_round: Dictionary = {}      # id -> bool
var roles: Dictionary = {}          # touch index -> role id
var pressed: Dictionary = {}        # id -> true while held
var btn_labels: Dictionary = {}     # id -> text
var mode_rects: Dictionary = {}     # mode name -> Rect2
var current_mode := "golden"
var letterbox := 0.0
var lb_target := 0.0
var cutscene := false
var radar_pos := Vector2.ZERO
var radar_heading := 0.0
var radar_blips: Array = []          # {pos: Vector2, color: Color}
var radar_on := false
var prompt_text := ""
var title_t := 0.0
var toast_t := 0.0
var fade_alpha := 0.0
var fps_text := ""


func _ready() -> void:
	layer = 5
	overlay = Control.new()
	overlay.name = "Overlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	overlay.draw.connect(_on_draw)

	lbl_chapter = _label(26, Color(1.0, 0.86, 0.55))
	lbl_objective = _label(20, Color(0.95, 0.96, 1.0))
	lbl_speed = _label(30, Color(1.0, 0.93, 0.72))
	lbl_sub = _label(25, Color(1, 1, 1))
	lbl_sub_name = _label(17, Color(1.0, 0.78, 0.42))
	lbl_title = _label(52, Color(1.0, 0.88, 0.60))
	lbl_title_sub = _label(20, Color(0.90, 0.92, 0.98))
	lbl_toast = _label(20, Color(0.98, 0.95, 0.85))
	lbl_prompt = _label(19, Color(0.92, 0.95, 1.0))

	for l in [lbl_chapter, lbl_objective, lbl_speed, lbl_sub, lbl_sub_name, lbl_title,
			lbl_title_sub, lbl_toast, lbl_prompt]:
		overlay.add_child(l)
		l.modulate.a = 0.0
	lbl_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_sub_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_title_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_speed.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_layout()
	get_viewport().size_changed.connect(_layout)


func _label(size: int, col: Color) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 6)
	return l


func _layout() -> void:
	if overlay == null:
		return
	var s := overlay.size
	if s.x < 10.0:
		s = get_viewport().get_visible_rect().size
	joy_default = Vector2(180.0, s.y - 160.0)
	if joy_touch < 0:
		joy_center = joy_default

	btn_rects.clear()
	btn_round.clear()
	btn_labels.clear()
	mode_rects.clear()

	_add_btn("sprint", Vector2(s.x - 118.0, s.y - 112.0), 56.0, "SPRINT", true)
	_add_btn("enter", Vector2(s.x - 118.0, s.y - 250.0), 47.0, "ENTER", true)
	_add_btn("horn", Vector2(s.x - 246.0, s.y - 96.0), 41.0, "HORN", true)
	_add_btn("cam", Vector2(s.x - 250.0, s.y - 208.0), 39.0, "CAM", true)
	_add_btn("skip", Vector2(s.x - 82.0, 62.0), 36.0, "SKIP", true)

	var mx := s.x - 320.0
	for i in 3:
		var nm: String = ["golden", "monsoon", "night"][i]
		mode_rects[nm] = Rect2(mx + float(i) * 104.0, 18.0, 98.0, 36.0)

	lbl_chapter.position = Vector2(28, 20)
	lbl_objective.position = Vector2(28, 56)
	lbl_objective.size = Vector2(minf(640.0, s.x - 400.0), 90)
	lbl_objective.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl_speed.position = Vector2(s.x - 330.0, s.y - 300.0)
	lbl_speed.size = Vector2(200, 40)
	lbl_sub.position = Vector2(60, s.y - 148.0)
	lbl_sub.size = Vector2(s.x - 120.0, 40)
	lbl_sub_name.position = Vector2(60, s.y - 180.0)
	lbl_sub_name.size = Vector2(s.x - 120.0, 30)
	lbl_title.position = Vector2(0, s.y * 0.34)
	lbl_title.size = Vector2(s.x, 70)
	lbl_title_sub.position = Vector2(0, s.y * 0.34 + 74.0)
	lbl_title_sub.size = Vector2(s.x, 34)
	lbl_toast.position = Vector2(0, 96.0)
	lbl_toast.size = Vector2(s.x, 30)
	lbl_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_prompt.position = Vector2(0, s.y - 330.0)
	lbl_prompt.size = Vector2(s.x, 30)
	lbl_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay.queue_redraw()


func _add_btn(id: String, center: Vector2, radius: float, text: String, round: bool) -> void:
	btn_rects[id] = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	btn_round[id] = round
	btn_labels[id] = text


# ------------------------------------------------------------------- input
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_press(t.index, t.position)
		else:
			_release(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_drag(d.index, d.position, d.relative)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(900, mb.position)
			else:
				_release(900)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom.emit(-2.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom.emit(2.0)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if roles.get(900, "") == "look":
			look.emit(mm.relative)


func _press(idx: int, pos: Vector2) -> void:
	# 1) weather mode chips
	for nm in mode_rects:
		var r: Rect2 = mode_rects[nm]
		if r.has_point(pos):
			current_mode = nm
			action.emit("mode:" + nm)
			return
	# 2) round action buttons
	for id in btn_rects:
		var r: Rect2 = btn_rects[id]
		if r.has_point(pos):
			if id == "skip" and not cutscene:
				continue
			roles[idx] = "btn:" + id
			pressed[id] = true
			if id == "sprint":
				sprint_changed.emit(true)
			else:
				action.emit(id)
			return
	# 3) left half drives the joystick, right half orbits the camera
	var s := overlay.size
	if pos.x < s.x * 0.46 and pos.y > s.y * 0.30:
		joy_touch = idx
		joy_center = pos
		roles[idx] = "joy"
		joy_value = Vector2.ZERO
	elif not cutscene:
		if look_touch < 0:
			look_touch = idx
			look_last = pos
			roles[idx] = "look"
		elif look_second < 0:
			look_second = idx
			roles[idx] = "look2"
			pinch_dist = look_last.distance_to(pos)


func _release(idx: int) -> void:
	var role := str(roles.get(idx, ""))
	roles.erase(idx)
	if role == "joy":
		joy_touch = -1
		joy_value = Vector2.ZERO
		joy_center = joy_default
		move.emit(Vector2.ZERO)
	elif role == "look":
		look_touch = -1
	elif role == "look2":
		look_second = -1
	elif role.begins_with("btn:"):
		var id := role.substr(4)
		pressed.erase(id)
		if id == "sprint":
			sprint_changed.emit(false)
	overlay.queue_redraw()


func _drag(idx: int, pos: Vector2, rel: Vector2) -> void:
	var role := str(roles.get(idx, ""))
	if role == "joy":
		var v := (pos - joy_center) / JOY_RADIUS
		if v.length() > 1.0:
			v = v.normalized()
		joy_value = v
		move.emit(joy_value)
	elif role == "look":
		look.emit(rel)
	elif role == "look2":
		var d := look_last.distance_to(pos)
		zoom.emit((pinch_dist - d) * 0.06)
		pinch_dist = d


# ---------------------------------------------------------------- api
func set_chapter(title: String, sub: String) -> void:
	lbl_chapter.text = title
	lbl_objective.text = sub
	lbl_chapter.modulate.a = 1.0
	lbl_objective.modulate.a = 1.0


func set_objective(text: String) -> void:
	lbl_objective.text = text


func set_speed(kmh: float, on: bool) -> void:
	if on:
		lbl_speed.text = "%d km/h" % int(kmh)
		lbl_speed.modulate.a = 1.0
	else:
		lbl_speed.modulate.a = 0.0


func set_subtitle(speaker: String, text: String) -> void:
	lbl_sub.text = text
	lbl_sub_name.text = speaker
	var a := 1.0 if text != "" else 0.0
	lbl_sub.modulate.a = a
	lbl_sub_name.modulate.a = a


func show_title(text: String, sub: String) -> void:
	lbl_title.text = text
	lbl_title_sub.text = sub
	title_t = 3.4


func show_toast(text: String) -> void:
	lbl_toast.text = text
	toast_t = 3.0


func set_prompt(text: String) -> void:
	prompt_text = text
	lbl_prompt.text = text
	lbl_prompt.modulate.a = 1.0 if text != "" else 0.0


func set_enter_label(text: String) -> void:
	btn_labels["enter"] = text
	overlay.queue_redraw()


func set_letterbox(on: bool) -> void:
	lb_target = 1.0 if on else 0.0


func set_cutscene(on: bool) -> void:
	cutscene = on
	overlay.queue_redraw()


func set_radar(player: Vector3, heading: float, blips: Array, on: bool) -> void:
	radar_pos = Vector2(player.x, player.z)
	radar_heading = heading
	radar_blips = blips
	radar_on = on


func flash_fade(alpha: float) -> void:
	fade_alpha = alpha


func _process(delta: float) -> void:
	letterbox = move_toward(letterbox, lb_target, delta * 4.0)
	if title_t > 0.0:
		title_t -= delta
		var a := clampf(title_t, 0.0, 1.0)
		lbl_title.modulate.a = a
		lbl_title_sub.modulate.a = a
	if toast_t > 0.0:
		toast_t -= delta
		lbl_toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	overlay.queue_redraw()


# ---------------------------------------------------------------- drawing
func _on_draw() -> void:
	var ci := overlay
	var s := ci.size
	if s.x < 10.0:
		return
	# letterbox bars
	if letterbox > 0.01:
		var h := s.y * 0.11 * letterbox
		ci.draw_rect(Rect2(0, 0, s.x, h), Color(0, 0, 0, 0.96))
		ci.draw_rect(Rect2(0, s.y - h, s.x, h), Color(0, 0, 0, 0.96))
	# joystick
	if not cutscene:
		ci.draw_circle(joy_center, JOY_RADIUS, Color(1, 1, 1, 0.10))
		ci.draw_arc(joy_center, JOY_RADIUS, 0.0, TAU, 48, Color(1, 1, 1, 0.34), 2.5, true)
		var knob := joy_center + joy_value * JOY_RADIUS * 0.62
		ci.draw_circle(knob, 32.0, Color(1.0, 0.84, 0.42, 0.72))
		ci.draw_arc(knob, 32.0, 0.0, TAU, 32, Color(1, 1, 1, 0.55), 2.0, true)
	# buttons
	var font := ThemeDB.fallback_font
	for id in btn_rects:
		var r: Rect2 = btn_rects[id]
		var on: bool = pressed.get(id, false)
		var alpha := 0.16
		if id == "sprint":
			alpha = 0.34 if on else 0.18
		elif on:
			alpha = 0.42
		var col := Color(0.06, 0.08, 0.12, 0.55 + alpha)
		ci.draw_circle(r.get_center(), r.size.x * 0.5, col)
		ci.draw_arc(r.get_center(), r.size.x * 0.5, 0.0, TAU, 40,
				Color(1.0, 0.86, 0.50, 0.75 if on else 0.42), 2.2, true)
		var txt := str(btn_labels.get(id, ""))
		var w := r.size.x
		ci.draw_string(font, r.position + Vector2(0, r.size.y * 0.5 + 6.0), txt,
				HORIZONTAL_ALIGNMENT_CENTER, w, FONT_SIZE_BTN, Color(1, 0.96, 0.88, 0.95))
	# weather chips
	for nm in mode_rects:
		var mr: Rect2 = mode_rects[nm]
		var active: bool = nm == current_mode
		ci.draw_rect(mr, Color(0.06, 0.08, 0.12, 0.72 if active else 0.42))
		ci.draw_rect(mr, Color(1.0, 0.84, 0.45, 0.9 if active else 0.30), false, 2.0)
		ci.draw_string(font, mr.position + Vector2(0, 25), nm.to_upper(),
				HORIZONTAL_ALIGNMENT_CENTER, mr.size.x, 15,
				Color(1, 0.95, 0.85, 0.95 if active else 0.55))
	# radar
	if radar_on:
		var c := Vector2(s.x - 118.0, s.y - 400.0)
		ci.draw_circle(c, 62.0, Color(0.03, 0.05, 0.08, 0.55))
		ci.draw_arc(c, 62.0, 0.0, TAU, 48, Color(1.0, 0.86, 0.5, 0.45), 2.0, true)
		ci.draw_arc(c, 31.0, 0.0, TAU, 32, Color(1.0, 0.86, 0.5, 0.18), 1.0, true)
		for b in radar_blips:
			var p: Vector2 = b["pos"]
			var d := (p - radar_pos) * 0.55
			if d.length() > 58.0:
				d = d.normalized() * 58.0
			ci.draw_circle(c + d, 4.0, b["color"])
		ci.draw_circle(c, 3.5, Color(1, 1, 1, 0.9))
	if fade_alpha > 0.01:
		ci.draw_rect(Rect2(0, 0, s.x, s.y), Color(0, 0, 0, fade_alpha))
