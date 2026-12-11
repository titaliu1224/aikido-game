class_name TatamiCharacter
extends Sprite2D

# Base stance and movement textures
@export var idle_texture: Texture2D
@export var idle_breath_texture: Texture2D
@export var walk_texture: Texture2D

# Movement and 3-lane tatami settings
@export var move_speed: float = 350.0
@export var step_interval: float = 0.3
@export var idle_interval: float = 0.60
@export var lane_switch_duration: float = 0.18
@export var perspective_slope: float = -1.0

# Shared tatami lane coordinates and dojo horizontal bounds
@export var lane_y_positions: Array[float] = [858.0, 987.0, 1145.0]
@export var lane_scales: Array[float] = [0.4, 0.5, 0.6]
@export var y_offset: float = 0.0  # Fine-tune depth sorting (e.g., -1.0 keeps enemy behind player)
@export var min_x: float = 200.0
@export var max_x: float = 3800.0

# Pre-switch snapshot for reverting lane switch on combo trigger
var _has_switch_snapshot: bool = false
var _pre_switch_lane: int = 1
var _pre_switch_pos: Vector2 = Vector2.ZERO
var _pre_switch_scale: Vector2 = Vector2.ONE
var _pre_switch_z_index: int = 0
var _last_switch_msec: int = 0

var current_lane: int = 1
var anim_timer: float = 0.0
var anim_toggle: bool = false

# Smooth horizontal perspective shift tracking
var pending_shift_x: float = 0.0
var shift_speed_x: float = 0.0
var _lane_tween: Tween

func _ready() -> void:
	if idle_texture:
		texture = idle_texture
	position.y = _get_lane_y(current_lane) + y_offset
	scale = Vector2.ONE * _get_lane_scale(current_lane)

func _process(delta: float) -> void:
	_apply_perspective_shift(delta)

func is_switching_lane() -> bool:
	return not is_zero_approx(pending_shift_x)

func get_depth_ratio() -> float:
	var base_scale: float = _get_lane_scale(1)
	return scale.x / maxf(base_scale, 0.01)

func facing_sign() -> float:
	return -1.0 if flip_h else 1.0

func cancel_lane_switch() -> void:
	pending_shift_x = 0.0
	shift_speed_x = 0.0
	if _lane_tween and _lane_tween.is_valid():
		_lane_tween.kill()
	position.y = _get_lane_y(current_lane) + y_offset
	scale = Vector2.ONE * _get_lane_scale(current_lane)

func revert_recent_lane_switch(max_age_sec: float = 0.30) -> void:
	if not _has_switch_snapshot:
		return
	var elapsed_sec: float = float(Time.get_ticks_msec() - _last_switch_msec) / 1000.0
	if not is_switching_lane() and elapsed_sec > max_age_sec:
		_has_switch_snapshot = false
		return

	cancel_lane_switch()
	current_lane = _pre_switch_lane
	position = _pre_switch_pos
	scale = _pre_switch_scale
	z_index = _pre_switch_z_index
	_has_switch_snapshot = false
	if idle_texture:
		texture = idle_texture

func _apply_perspective_shift(delta: float) -> void:
	if is_zero_approx(pending_shift_x):
		return

	var step_x: float = shift_speed_x * delta
	if absf(step_x) >= absf(pending_shift_x):
		position.x += pending_shift_x
		pending_shift_x = 0.0
		shift_speed_x = 0.0
	else:
		position.x += step_x
		pending_shift_x -= step_x

func change_lane(direction: int) -> void:
	var target_lane: int = clampi(current_lane + direction, 0, lane_y_positions.size() - 1)
	if target_lane == current_lane:
		return

	if not is_switching_lane():
		_pre_switch_lane = current_lane
		_pre_switch_pos = position
		_pre_switch_scale = scale
		_pre_switch_z_index = z_index
	_has_switch_snapshot = true
	_last_switch_msec = Time.get_ticks_msec()

	var delta_y: float = _get_lane_y(target_lane) - _get_lane_y(current_lane)
	pending_shift_x += delta_y * perspective_slope
	shift_speed_x = pending_shift_x / maxf(lane_switch_duration, 0.01)
	current_lane = target_lane

	if walk_texture:
		texture = walk_texture

	if _lane_tween and _lane_tween.is_valid():
		_lane_tween.kill()

	_lane_tween = create_tween().set_parallel(true)
	_lane_tween.tween_property(self, "position:y", _get_lane_y(current_lane) + y_offset, lane_switch_duration).set_trans(Tween.TRANS_SINE)
	_lane_tween.tween_property(self, "scale", Vector2.ONE * _get_lane_scale(current_lane), lane_switch_duration)

func _get_lane_y(lane: int) -> float:
	if lane_y_positions.is_empty():
		return position.y
	return lane_y_positions[clampi(lane, 0, lane_y_positions.size() - 1)]

func _get_lane_scale(lane: int) -> float:
	if lane_scales.is_empty():
		return 0.5
	return lane_scales[clampi(lane, 0, lane_scales.size() - 1)]

func _play_walk(delta: float) -> void:
	anim_timer += delta
	if anim_timer >= step_interval:
		anim_timer = 0.0
		anim_toggle = !anim_toggle
		texture = walk_texture if anim_toggle else idle_texture

func _play_idle_breath(delta: float) -> void:
	anim_timer += delta
	if anim_timer >= idle_interval:
		anim_timer = 0.0
		anim_toggle = !anim_toggle
		if anim_toggle and idle_breath_texture:
			texture = idle_breath_texture
		elif idle_texture:
			texture = idle_texture

func _clamp_dojo_x() -> void:
	position.x = clampf(position.x, min_x, max_x)
