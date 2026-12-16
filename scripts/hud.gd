extends CanvasLayer
## Race HUD: position, laps, timer, item slot, speed, drift charge,
## countdown, minimap and results.

var race
var loading: Label
var pos_label: Label
var lap_label: Label
var time_label: Label
var speed_label: Label
var item_panel: PanelContainer
var item_label: Label
var center_label: Label
var drift_bar: ProgressBar
var results: Label
var hint: Label
var minimap   # minimap.gd (Control)
var _flash_time := 0.0


func _ready() -> void:
	loading = _label(40, Color.WHITE)
	loading.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


func show_loading(text: String) -> void:
	loading.text = text
	loading.visible = true


func hide_loading() -> void:
	loading.visible = false


func setup(main: Node) -> void:
	race = main

	pos_label = _label(72, Color(1, 0.9, 0.2))
	pos_label.position = Vector2(30, 20)

	lap_label = _label(34, Color.WHITE)
	lap_label.position = Vector2(34, 115)

	time_label = _label(30, Color.WHITE)
	time_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	time_label.position = Vector2(-280, 24)
	time_label.custom_minimum_size = Vector2(250, 0)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	speed_label = _label(30, Color.WHITE)
	speed_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	speed_label.position = Vector2(-280, -70)
	speed_label.custom_minimum_size = Vector2(250, 0)
	speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	item_panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.5)
	sb.border_color = Color(1, 1, 1, 0.8)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(14)
	item_panel.add_theme_stylebox_override("panel", sb)
	item_panel.custom_minimum_size = Vector2(200, 90)
	item_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	item_panel.position = Vector2(-100, 20)
	add_child(item_panel)
	item_label = _label(30, Color.WHITE, item_panel)
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	drift_bar = ProgressBar.new()
	drift_bar.min_value = 0.0
	drift_bar.max_value = 3.0
	drift_bar.show_percentage = false
	drift_bar.custom_minimum_size = Vector2(240, 16)
	drift_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	drift_bar.position = Vector2(-120, -60)
	add_child(drift_bar)

	center_label = _label(120, Color.WHITE)
	center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center_label.position = Vector2(-300, -120)
	center_label.custom_minimum_size = Vector2(600, 0)
	center_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	results = _label(30, Color.WHITE)
	results.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	results.position = Vector2(-260, -40)
	results.custom_minimum_size = Vector2(520, 0)
	results.visible = false

	hint = _label(18, Color(1, 1, 1, 0.7))
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	hint.position = Vector2(24, -40)
	hint.text = "W/S drive   A/D steer   SPACE drift   E item   R respawn   ENTER restart"

	minimap = preload("res://scripts/minimap.gd").new()
	minimap.race = main
	minimap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	minimap.position = Vector2(24, -300)
	minimap.size = Vector2(240, 240)
	add_child(minimap)


func _label(size: int, color: Color, parent: Node = null) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", maxi(4, size / 8))
	(parent if parent != null else self).add_child(l)
	return l


func flash(text: String, seconds: float = 1.0) -> void:
	center_label.text = text
	center_label.visible = true
	_flash_time = seconds


func set_center(text: String) -> void:
	center_label.text = text
	center_label.visible = text != ""
	_flash_time = 0.0


func _process(dt: float) -> void:
	if race == null or race.player == null:
		return
	var p: Kart = race.player
	var n: int = race.karts.size()
	pos_label.text = _ordinal(p.race_pos) + " / %d" % n
	lap_label.text = "LAP %d / %d" % [clampi(p.lap, 1, race.laps), race.laps]
	time_label.text = _fmt_time(race.race_time)
	speed_label.text = "%d km/h" % int(absf(p.speed) * 3.6)
	item_label.text = p.item_label() if p.item != Kart.Item.NONE else "-"
	drift_bar.value = p.drift_charge if p.drifting else 0.0
	drift_bar.modulate = Kart.TIER_COLORS[p.drift_tier()] if p.drifting else Color(1, 1, 1, 0.3)
	if _flash_time > 0.0:
		_flash_time -= dt
		if _flash_time <= 0.0:
			center_label.visible = false
	minimap.queue_redraw()


func show_results(lines: Array) -> void:
	results.text = "\n".join(lines)
	results.visible = true


static func _ordinal(i: int) -> String:
	match i:
		1: return "1st"
		2: return "2nd"
		3: return "3rd"
	return "%dth" % i


static func _fmt_time(t: float) -> String:
	var m := int(t / 60.0)
	var s := fmod(t, 60.0)
	return "%d:%06.3f" % [m, s]
