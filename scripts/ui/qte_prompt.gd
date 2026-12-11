class_name QtePrompt
extends Control

@export var key_box_size: Vector2 = Vector2(52.0, 52.0)
@export var key_font_size: int = 22
@export var grade_font_size: int = 38
@export var ring_width: float = 5.0
@export var ring_padding: float = 4.0  # Gap between key circle and countdown ring

# Optional custom StyleBoxTexture for hand-drawn UI later
@export var style_pending: StyleBox
@export var style_active: StyleBox
@export var style_done: StyleBox

@onready var key_container: HBoxContainer = $KeyContainer

var _boxes: Array[PanelContainer] = []
var _labels: Array[Label] = []
var _rings: Array[RadialTimerRing] = []
var _active_step: int = 0
var _active_key_count: int = 0
var _grade_label: Label
var _pop_tween: Tween

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2.ZERO

	key_container.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	key_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	key_container.grow_vertical = Control.GROW_DIRECTION_BEGIN
	key_container.add_theme_constant_override("separation", 18)
	key_container.alignment = BoxContainer.ALIGNMENT_CENTER

	var bold_font := FontVariation.new()
	bold_font.base_font = ThemeDB.fallback_font
	bold_font.variation_embolden = 0.65

	_grade_label = Label.new()
	_grade_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grade_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_grade_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_grade_label.add_theme_font_override("font", bold_font)
	_grade_label.add_theme_font_size_override("font_size", grade_font_size)
	_grade_label.add_theme_constant_override("outline_size", 8)
	_grade_label.add_theme_color_override("font_outline_color", Color(0.06, 0.06, 0.08, 0.95))
	_grade_label.size = Vector2(360.0, 54.0)
	_grade_label.pivot_offset = _grade_label.size * 0.5
	add_child(_grade_label)

	_ensure_default_styles()
	visible = false

func setup(keys: Array[Key], current_step: int = 0, grade_text: String = "", grade_color: Color = Color.WHITE) -> void:
	_active_key_count = keys.size()
	_ensure_slot_count(_active_key_count)

	for i in range(_boxes.size()):
		if i < _active_key_count:
			_boxes[i].custom_minimum_size = key_box_size
			_boxes[i].visible = true
			_labels[i].text = OS.get_keycode_string(keys[i])
			_rings[i].ring_width = ring_width
			_rings[i].ring_padding = ring_padding
		else:
			_boxes[i].visible = false

	if _grade_label:
		_grade_label.position = Vector2(-180.0, -key_box_size.y - 68.0)
		_grade_label.text = grade_text
		_grade_label.modulate = grade_color
		_grade_label.visible = (grade_text != "")
		if _pop_tween and _pop_tween.is_valid():
			_pop_tween.kill()
		if _grade_label.visible:
			_grade_label.scale = Vector2(1.3, 1.3)
			_pop_tween = create_tween()
			_pop_tween.tween_property(_grade_label, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		else:
			_grade_label.scale = Vector2.ONE

	set_current_step(current_step)
	visible = true

func set_current_step(step: int) -> void:
	_active_step = step
	for i in range(_active_key_count):
		if i < step:
			_boxes[i].add_theme_stylebox_override("panel", style_done)
			_labels[i].modulate = Color(0.55, 0.95, 0.65)
			_rings[i].visible = false
		elif i == step:
			_boxes[i].add_theme_stylebox_override("panel", style_active)
			_labels[i].modulate = Color(1.0, 0.95, 0.75)
			_rings[i].visible = true
			_rings[i].set_progress(1.0)
		else:
			_boxes[i].add_theme_stylebox_override("panel", style_pending)
			_labels[i].modulate = Color(0.85, 0.85, 0.85, 0.75)
			_rings[i].visible = false

func update_progress(progress: float) -> void:
	if _active_step >= 0 and _active_step < _active_key_count:
		_rings[_active_step].set_progress(progress)

func hide_prompt() -> void:
	if _pop_tween and _pop_tween.is_valid():
		_pop_tween.kill()
	if _grade_label:
		_grade_label.scale = Vector2.ONE
	visible = false

func _ensure_slot_count(required: int) -> void:
	while _boxes.size() < required:
		var panel := PanelContainer.new()
		panel.custom_minimum_size = key_box_size
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", key_font_size)

		var ring := RadialTimerRing.new()
		ring.ring_width = ring_width
		ring.ring_padding = ring_padding
		ring.visible = false

		panel.add_child(lbl)
		panel.add_child(ring)
		key_container.add_child(panel)

		_boxes.append(panel)
		_labels.append(lbl)
		_rings.append(ring)

func _ensure_default_styles() -> void:
	var radius: int = int(minf(key_box_size.x, key_box_size.y) * 0.5)
	if not style_pending:
		style_pending = _make_circle_style(Color(0.14, 0.14, 0.16, 0.82), Color(0.7, 0.7, 0.7, 0.5), radius)
	if not style_active:
		style_active = _make_circle_style(Color(0.24, 0.20, 0.12, 0.92), Color(1.0, 0.82, 0.25, 0.4), radius)
	if not style_done:
		style_done = _make_circle_style(Color(0.18, 0.45, 0.25, 0.90), Color(0.45, 0.95, 0.55, 0.95), radius)

func _make_circle_style(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	return sb


class RadialTimerRing extends Control:
	var progress: float = 1.0
	var ring_width: float = 5.0
	var ring_padding: float = 4.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_preset(Control.PRESET_FULL_RECT)

	func set_progress(value: float) -> void:
		progress = clampf(value, 0.0, 1.0)
		queue_redraw()

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var radius: float = minf(size.x, size.y) * 0.5 + ring_padding

		# Subtle dark track ring
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.1, 0.1, 0.12, 0.55), ring_width, true)

		if progress <= 0.001:
			return

		# Countdown arc starting from 12 o'clock (-PI / 2)
		var start_angle: float = -PI * 0.5
		var end_angle: float = start_angle + TAU * progress
		var arc_color := Color(1.0, 0.82, 0.25) if progress > 0.35 else Color(0.95, 0.28, 0.22)
		draw_arc(center, radius, start_angle, end_angle, 48, arc_color, ring_width, true)
