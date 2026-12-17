extends CanvasLayer
## Pre-race kart select: rotating 3D preview, stat bars and paint colours.
## Keyboard: A/D or Left/Right change kart, W/S or Up/Down change colour,
## Enter or Space to race. Gamepad: stick/d-pad and A. Mouse works too.

signal chosen(kart_type: String, color: Color)

const KART_ORDER := ["classic", "speedster", "bruiser"]
const KART_INFO := {
	"classic": {"title": "CLASSIC", "blurb": "Balanced all-rounder. Easy to drive, no weak spots."},
	"speedster": {"title": "SPEEDSTER", "blurb": "Highest top speed and sharpest steering. Slow off the line and hates grass."},
	"bruiser": {"title": "BRUISER", "blurb": "Heavy and tough. Shoves other karts around and keeps its pace on grass."},
}
const PAINTS := [
	Color(0.9, 0.15, 0.15), Color(0.15, 0.45, 0.95), Color(0.2, 0.8, 0.3), Color(0.95, 0.75, 0.1),
	Color(0.7, 0.3, 0.9), Color(1.0, 0.5, 0.1), Color(0.1, 0.8, 0.8), Color(0.95, 0.95, 0.95),
]
# For the stat bars: [stat key, label, min, max] over the three karts' values.
const BARS := [
	["speed", "Speed", 0.9, 1.08],
	["accel", "Acceleration", 0.8, 1.02],
	["handling", "Handling", 0.82, 1.1],
	["offroad", "Off-road", 0.8, 1.25],
	["mass", "Weight", 35.0, 95.0],
]

# Remembered between races (the scene reloads on restart).
static var last_kart := 0
static var last_paint := 0

var kart_index := 0
var paint_index := 0
var _turntable: Node3D
var _current_model: Node3D
var _title: Label
var _blurb: Label
var _bars: Array[ProgressBar] = []
var _swatches: Array[Button] = []
var _done := false
var _stick_latched := false


func _ready() -> void:
	layer = 10
	kart_index = last_kart
	paint_index = last_paint

	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.05, 0.1, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var root := HBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 40)
	root.offset_left = 80
	root.offset_right = -80
	root.offset_top = 40
	root.offset_bottom = -40
	add_child(root)

	root.add_child(_build_preview())
	root.add_child(_build_panel())
	_refresh()


# ------------------------------------------------------------------ Layout

func _build_preview() -> Control:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_stretch_ratio = 1.3

	var heading := _label("CHOOSE YOUR KART", 40, Color(1, 0.9, 0.2))
	col.add_child(heading)

	var svc := SubViewportContainer.new()
	svc.stretch = true
	svc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(svc)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	svc.add_child(vp)

	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.6, 0.7)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	vp.add_child(sun)
	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-20, 200, 0)
	rim.light_energy = 0.6
	vp.add_child(rim)

	var cam := Camera3D.new()
	cam.fov = 35.0
	cam.transform = Transform3D.IDENTITY.looking_at(Vector3(0, -1.7, -6.2), Vector3.UP)
	cam.position = Vector3(0, 2.3, 6.2)
	vp.add_child(cam)

	var pad := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 2.0
	cyl.bottom_radius = 2.1
	cyl.height = 0.12
	pad.mesh = cyl
	var pad_mat := StandardMaterial3D.new()
	pad_mat.albedo_color = Color(0.16, 0.17, 0.2)
	pad_mat.metallic = 0.5
	pad_mat.roughness = 0.3
	pad.material_override = pad_mat
	pad.position.y = -0.06
	vp.add_child(pad)

	_turntable = Node3D.new()
	vp.add_child(_turntable)

	var arrows := HBoxContainer.new()
	arrows.alignment = BoxContainer.ALIGNMENT_CENTER
	arrows.add_theme_constant_override("separation", 30)
	col.add_child(arrows)
	arrows.add_child(_button("<", func(): _change_kart(-1)))
	var hint := _label("A / D  or  Left / Right", 20, Color(1, 1, 1, 0.6))
	arrows.add_child(hint)
	arrows.add_child(_button(">", func(): _change_kart(1)))
	col.add_child(_build_controls())
	return col


# Action, keyboard keys, gamepad buttons
const CONTROLS := [
	["Drive", ["W", "Up"], "RT / A"],
	["Brake / reverse", ["S", "Down"], "LT / B"],
	["Steer", ["A", "D", "Left", "Right"], "Left stick"],
	["Drift (hold while turning)", ["Space", "Shift"], "RB"],
	["Use item", ["E", "Ctrl"], "LB / X"],
	["Back on track", ["R"], "Y"],
	["Restart race", ["Enter"], "Start"],
]


func _build_controls() -> Control:
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(14)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 14
	sb.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", sb)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_label("CONTROLS", 22, Color(1, 0.9, 0.2)))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 6)
	box.add_child(grid)
	grid.add_child(_label("", 15, Color.WHITE))
	grid.add_child(_label("Keyboard", 15, Color(1, 1, 1, 0.55)))
	grid.add_child(_label("Gamepad", 15, Color(1, 1, 1, 0.55)))
	for row in CONTROLS:
		var action := _label(row[0], 18, Color.WHITE)
		action.custom_minimum_size = Vector2(250, 0)
		grid.add_child(action)
		var keys := HBoxContainer.new()
		keys.add_theme_constant_override("separation", 6)
		for k in row[1]:
			keys.add_child(_keycap(k))
		grid.add_child(keys)
		grid.add_child(_label(row[2], 17, Color(1, 1, 1, 0.8)))

	var tip := _label("Drive through ? boxes, wait for the slot to stop spinning, then press E. Hold drift through a corner until the sparks turn orange or purple, then let go for a boost.", 16, Color(1, 1, 1, 0.75))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(tip)
	return panel


func _keycap(text: String) -> Control:
	var cap := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.92, 0.92, 0.95)
	sb.set_corner_radius_all(6)
	sb.border_width_bottom = 3
	sb.border_color = Color(0.55, 0.55, 0.6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", Color(0.08, 0.08, 0.1))
	cap.add_child(l)
	return cap


func _build_panel() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.45)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 34
	sb.content_margin_right = 34
	sb.content_margin_top = 30
	sb.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", sb)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	panel.add_child(col)

	_title = _label("", 56, Color.WHITE)
	col.add_child(_title)
	_blurb = _label("", 22, Color(1, 1, 1, 0.85))
	_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_blurb.custom_minimum_size = Vector2(380, 0)
	col.add_child(_blurb)
	col.add_child(HSeparator.new())

	for b in BARS:
		var row := HBoxContainer.new()
		var name_l := _label(b[1], 22, Color.WHITE)
		name_l.custom_minimum_size = Vector2(170, 0)
		row.add_child(name_l)
		var bar := ProgressBar.new()
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.show_percentage = false
		bar.custom_minimum_size = Vector2(0, 22)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(1, 0.75, 0.15)
		fill.set_corner_radius_all(6)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(1, 1, 1, 0.12)
		bg.set_corner_radius_all(6)
		bar.add_theme_stylebox_override("fill", fill)
		bar.add_theme_stylebox_override("background", bg)
		row.add_child(bar)
		col.add_child(row)
		_bars.append(bar)

	col.add_child(HSeparator.new())
	col.add_child(_label("Paint   (W / S  or  Up / Down)", 22, Color.WHITE))
	var grid := GridContainer.new()
	grid.columns = 8
	grid.add_theme_constant_override("h_separation", 10)
	col.add_child(grid)
	for i in PAINTS.size():
		var sw := Button.new()
		sw.custom_minimum_size = Vector2(44, 44)
		sw.focus_mode = Control.FOCUS_NONE
		var idx := i
		sw.pressed.connect(func(): _set_paint(idx))
		grid.add_child(sw)
		_swatches.append(sw)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(spacer)

	var go := _button("RACE!", _confirm)
	go.custom_minimum_size = Vector2(0, 70)
	go.add_theme_font_size_override("font_size", 36)
	col.add_child(go)
	col.add_child(_label("ENTER / SPACE / gamepad A", 18, Color(1, 1, 1, 0.6)))
	return panel


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	return l


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 30)
	b.custom_minimum_size = Vector2(70, 56)
	b.pressed.connect(cb)
	return b


# ------------------------------------------------------------------ State

func _change_kart(dir: int) -> void:
	kart_index = wrapi(kart_index + dir, 0, KART_ORDER.size())
	_refresh()


func _set_paint(i: int) -> void:
	paint_index = wrapi(i, 0, PAINTS.size())
	_refresh()


func _refresh() -> void:
	var type: String = KART_ORDER[kart_index]
	var color: Color = PAINTS[paint_index]
	_title.text = KART_INFO[type]["title"]
	_blurb.text = KART_INFO[type]["blurb"]
	var stats: Dictionary = Kart.KART_STATS[type]
	for i in BARS.size():
		var b: Array = BARS[i]
		var v := float(stats[b[0]])
		_bars[i].value = clampf(remap(v, b[2], b[3], 0.15, 1.0), 0.05, 1.0)

	for i in _swatches.size():
		var sb := StyleBoxFlat.new()
		sb.bg_color = PAINTS[i]
		sb.set_corner_radius_all(22)
		sb.set_border_width_all(4 if i == paint_index else 0)
		sb.border_color = Color.WHITE
		for state in ["normal", "hover", "pressed"]:
			_swatches[i].add_theme_stylebox_override(state, sb)

	var rot := 0.0
	if _current_model != null:
		rot = _turntable.rotation.y
		_current_model.queue_free()
	_current_model = Kart.instantiate_model(type, color)
	if _current_model != null:
		_turntable.add_child(_current_model)
	_turntable.rotation.y = rot


func _process(dt: float) -> void:
	if _turntable != null:
		_turntable.rotate_y(0.7 * dt)


func _input(event: InputEvent) -> void:
	if _done or event.is_echo():
		return
	# Analog stick: one step per push, not one per motion event.
	if event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if m.axis != JOY_AXIS_LEFT_X and m.axis != JOY_AXIS_LEFT_Y:
			return
		if absf(m.axis_value) < 0.3:
			_stick_latched = false
		elif absf(m.axis_value) > 0.6 and not _stick_latched:
			_stick_latched = true
			var d := 1 if m.axis_value > 0.0 else -1
			if m.axis == JOY_AXIS_LEFT_X:
				_change_kart(d)
			else:
				_set_paint(paint_index + d)
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed():
		return
	var handled := true
	if event.is_action("steer_left") or event.is_action("ui_left"):
		_change_kart(-1)
	elif event.is_action("steer_right") or event.is_action("ui_right"):
		_change_kart(1)
	elif (event is InputEventKey and event.is_action("accelerate")) or event.is_action("ui_up"):
		_set_paint(paint_index - 1)
	elif (event is InputEventKey and event.is_action("brake")) or event.is_action("ui_down"):
		_set_paint(paint_index + 1)
	elif event.is_action("ui_accept") or event.is_action("restart"):
		_confirm()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _confirm() -> void:
	if _done:
		return
	_done = true
	last_kart = kart_index
	last_paint = paint_index
	chosen.emit(KART_ORDER[kart_index], PAINTS[paint_index])
	queue_free()
