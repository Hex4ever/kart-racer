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
var item_style: StyleBoxFlat
var effect_label: Label
var zap_rect: ColorRect
var _roll_tick := 0.0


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
	item_style = sb
	item_panel.add_theme_stylebox_override("panel", sb)
	item_panel.custom_minimum_size = Vector2(240, 90)
	item_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	item_panel.position = Vector2(-120, 20)
	add_child(item_panel)
	item_label = _label(30, Color.WHITE, item_panel)
	item_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER

	# Active power-up timer under the item slot (shield / star / rocket / shrunk)
	effect_label = _label(22, Color.WHITE)
	effect_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	effect_label.position = Vector2(-150, 118)
	effect_label.custom_minimum_size = Vector2(300, 0)
	effect_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	zap_rect = ColorRect.new()
	zap_rect.color = Color(1, 1, 0.85, 0.0)
	zap_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	zap_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(zap_rect)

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
	_update_item_slot(p, dt)
	drift_bar.value = p.drift_charge if p.drifting else 0.0
	drift_bar.modulate = Kart.TIER_COLORS[p.drift_tier()] if p.drifting else Color(1, 1, 1, 0.3)
	if _flash_time > 0.0:
		_flash_time -= dt
		if _flash_time <= 0.0:
			center_label.visible = false
	minimap.queue_redraw()


func _update_item_slot(p: Kart, dt: float) -> void:
	var col := Color(1, 1, 1, 0.8)
	if p.item == Kart.Item.NONE:
		item_label.text = "-"
	elif p.item_roll > 0.0:
		# Roulette: flick through random item names until it lands.
		_roll_tick -= dt
		if _roll_tick <= 0.0:
			_roll_tick = 0.07
			var i := randi_range(1, Kart.ITEM_NAMES.size() - 1)
			item_label.text = Kart.ITEM_NAMES[i]
			col = Kart.ITEM_COLORS[i]
			item_style.border_color = col
	else:
		item_label.text = p.item_label()
		col = Kart.ITEM_COLORS[p.item]
	if p.item == Kart.Item.NONE or p.item_roll <= 0.0:
		item_style.border_color = col

	var fx: Array[String] = []
	if p.star_time > 0.0:
		fx.append("STAR %.1f" % p.star_time)
	if p.rocket_time > 0.0:
		fx.append("ROCKET %.1f" % p.rocket_time)
	if p.shield_time > 0.0:
		fx.append("SHIELD %.1f" % p.shield_time)
	if p.shrink_time > 0.0:
		fx.append("SHRUNK %.1f" % p.shrink_time)
	effect_label.text = "   ".join(fx)


func lightning_flash(by_player: bool) -> void:
	zap_rect.color.a = 0.75
	var tw := create_tween()
	tw.tween_property(zap_rect, "color:a", 0.0, 0.6)
	flash("LIGHTNING!" if by_player else "ZAPPED!", 1.0)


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
