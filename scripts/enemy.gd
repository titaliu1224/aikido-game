class_name Enemy
extends TatamiCharacter

signal shomen_uchi_impacted(attack_range: float, back_margin: float)

enum State {
	APPROACH,
	SHOMEN_UCHI_TELEGRAPH,
	SHOMEN_UCHI_CUT,
	RECOVER,
	IRIMI_NAGE_THROWN,
	UKEMI_ROLL,
	UKEMI_RECOVER
}

# Target and Shomen-uchi 4-frame sequence textures
@export var player: TatamiCharacter
@export var shomen_uchi_raise_texture: Texture2D    # Frame 1: Raising hands
@export var shomen_uchi_charge_texture: Texture2D   # Frame 2: Holding / charging at the top
@export var shomen_uchi_cut_texture: Texture2D      # Frame 3: Downward cut landing at shoulder level
@export var shomen_uchi_retract_texture: Texture2D  # Frame 4: Stepping forward and retracting hands

# Ukemi roll (2 frames) and hanmi stand-up alignment settings
@export var ukemi_roll_textures: Array[Texture2D] = []
@export var ukemi_roll_distance: float = 280.0
@export var ukemi_roll_duration: float = 0.5
@export var ukemi_stand_offset_x: float = 220.0      # Shift X when switching to centered hanmi so body center matches final roll frame
@export var ukemi_stand_duration: float = 0.35      # Stationary hanmi pause before approaching again

# Shomen-uchi timing and spacing settings (calibrated at middle lane scale = 0.5)
@export var min_maai_distance: float = 280.0
@export var shomen_uchi_range: float = 350.0
@export var shomen_uchi_step_distance: float = 130.0
@export var shomen_uchi_raise_duration: float = 0.35
@export var shomen_uchi_charge_duration: float = 0.75
@export var shomen_uchi_cut_duration: float = 0.25
@export var shomen_uchi_retract_duration: float = 0.25
@export var recover_duration: float = 0.90

var state: State = State.APPROACH
var state_timer: float = 0.0

# Ukemi roll tracking & active cut tween
var _roll_dir: float = 1.0
var _roll_speed_x: float = 0.0
var _cut_step_tween: Tween

# Dynamic floor telegraph visuals
var warning_bg: Polygon2D
var warning_fill: Polygon2D

func _ready() -> void:
	if is_zero_approx(y_offset):
		y_offset = -1.0
	super._ready()
	_setup_warning_visuals()

func _setup_warning_visuals() -> void:
	warning_bg = Polygon2D.new()
	warning_bg.color = Color(0.95, 0.18, 0.18, 0.22)
	warning_bg.show_behind_parent = true
	warning_bg.visible = false
	add_child(warning_bg)

	warning_fill = Polygon2D.new()
	warning_fill.color = Color(0.95, 0.15, 0.15, 0.45)
	warning_fill.show_behind_parent = true
	warning_fill.visible = false
	add_child(warning_fill)

func _process(delta: float) -> void:
	super._process(delta)

	match state:
		State.APPROACH:
			_process_approach(delta)
		State.SHOMEN_UCHI_TELEGRAPH:
			_process_shomen_uchi_telegraph(delta)
		State.SHOMEN_UCHI_CUT:
			_process_shomen_uchi_cut(delta)
		State.RECOVER:
			_process_recover(delta)
		State.IRIMI_NAGE_THROWN:
			pass  # Visuals and duration are driven by CombatManager's TechniqueSprite
		State.UKEMI_ROLL:
			_process_ukemi_roll(delta)
		State.UKEMI_RECOVER:
			_process_ukemi_recover(delta)

	_clamp_dojo_x()

func is_charging() -> bool:
	return state == State.SHOMEN_UCHI_TELEGRAPH

func get_charge_ratio() -> float:
	if not is_charging():
		return 0.0
	var total_telegraph: float = maxf(shomen_uchi_raise_duration + shomen_uchi_charge_duration, 0.01)
	return clampf(state_timer / total_telegraph, 0.0, 1.0)

func enter_paired_technique() -> void:
	_hide_warning_visuals()
	cancel_lane_switch()
	if _cut_step_tween and _cut_step_tween.is_valid():
		_cut_step_tween.kill()

	state = State.IRIMI_NAGE_THROWN
	state_timer = 0.0
	visible = false

func cancel_paired_technique() -> void:
	_hide_warning_visuals()
	visible = true
	state = State.RECOVER
	state_timer = 0.0
	anim_timer = 0.0
	anim_toggle = false
	if idle_texture:
		texture = idle_texture

func start_ukemi_roll(roll_dir: float, roll_flip_h: bool, throw_offset_x: float = 0.0) -> void:
	visible = true
	state = State.UKEMI_ROLL
	state_timer = 0.0

	_roll_dir = roll_dir
	flip_h = roll_flip_h

	var ratio: float = get_depth_ratio()
	position.x += _roll_dir * throw_offset_x * ratio

	var safe_duration: float = maxf(ukemi_roll_duration, 0.01)
	_roll_speed_x = (_roll_dir * ukemi_roll_distance * ratio) / safe_duration

	if not ukemi_roll_textures.is_empty() and ukemi_roll_textures[0]:
		texture = ukemi_roll_textures[0]

func _face_player() -> void:
	if player:
		flip_h = (player.position.x < position.x)

func _process_ukemi_roll(delta: float) -> void:
	state_timer += delta
	position.x += _roll_speed_x * delta

	var safe_duration: float = maxf(ukemi_roll_duration, 0.01)
	if not ukemi_roll_textures.is_empty():
		var frame_duration: float = safe_duration / float(ukemi_roll_textures.size())
		var frame_idx: int = mini(int(state_timer / frame_duration), ukemi_roll_textures.size() - 1)
		if frame_idx >= 0 and ukemi_roll_textures[frame_idx]:
			texture = ukemi_roll_textures[frame_idx]

	if state_timer >= safe_duration:
		# Snap position.x to align centered hanmi with the off-center body in the final roll frame
		position.x += _roll_dir * ukemi_stand_offset_x * get_depth_ratio()
		state = State.UKEMI_RECOVER
		state_timer = 0.0
		anim_timer = 0.0
		anim_toggle = false
		if idle_texture:
			texture = idle_texture

func _process_ukemi_recover(delta: float) -> void:
	state_timer += delta
	_play_idle_breath(delta)

	if state_timer >= ukemi_stand_duration:
		state = State.APPROACH
		state_timer = 0.0

func _process_approach(delta: float) -> void:
	if not player:
		_play_idle_breath(delta)
		return

	_face_player()

	if player.current_lane != current_lane and not is_switching_lane():
		var dir: int = 1 if player.current_lane > current_lane else -1
		change_lane(dir)

	var dist_x: float = position.x - player.position.x
	var abs_dist: float = absf(dist_x)
	var ratio: float = get_depth_ratio()
	var scaled_range: float = shomen_uchi_range * ratio
	var scaled_maai: float = min_maai_distance * ratio

	if abs_dist > scaled_range * 0.85:
		var move_dir: float = -1.0 if dist_x > 0.0 else 1.0
		position.x += move_dir * move_speed * delta
		_play_walk(delta)
	elif abs_dist < scaled_maai:
		var back_dir: float = 1.0 if dist_x >= 0.0 else -1.0
		position.x += back_dir * (move_speed * 0.85) * delta
		_play_walk(delta)
	elif player.current_lane == current_lane and not is_switching_lane():
		_enter_shomen_uchi_telegraph()
	else:
		_play_idle_breath(delta)

func _enter_shomen_uchi_telegraph() -> void:
	_face_player()
	state = State.SHOMEN_UCHI_TELEGRAPH
	state_timer = 0.0

	if shomen_uchi_raise_texture:
		texture = shomen_uchi_raise_texture

	warning_bg.visible = true
	warning_fill.visible = true
	_update_warning_polygons(0.0)

func _process_shomen_uchi_telegraph(delta: float) -> void:
	if player:
		var rel_x: float = (player.position.x - position.x) * facing_sign()
		var back_margin: float = 20.0 * get_depth_ratio()
		if rel_x < -back_margin:
			_hide_warning_visuals()
			state = State.APPROACH
			return

	state_timer += delta

	if state_timer >= shomen_uchi_raise_duration and shomen_uchi_charge_texture:
		texture = shomen_uchi_charge_texture

	var total_telegraph: float = maxf(shomen_uchi_raise_duration + shomen_uchi_charge_duration, 0.01)
	var progress: float = clampf(state_timer / total_telegraph, 0.0, 1.0)
	_update_warning_polygons(progress)

	if state_timer >= total_telegraph:
		_enter_shomen_uchi_cut()

func _enter_shomen_uchi_cut() -> void:
	state = State.SHOMEN_UCHI_CUT
	state_timer = 0.0
	_hide_warning_visuals()

	if shomen_uchi_cut_texture:
		texture = shomen_uchi_cut_texture

	var ratio: float = get_depth_ratio()
	shomen_uchi_impacted.emit(shomen_uchi_range * ratio, 20.0 * ratio)

func _process_shomen_uchi_cut(delta: float) -> void:
	state_timer += delta
	if state_timer >= shomen_uchi_cut_duration:
		state = State.RECOVER
		state_timer = 0.0

		if shomen_uchi_retract_texture:
			texture = shomen_uchi_retract_texture
		elif idle_texture:
			texture = idle_texture

		var ratio: float = get_depth_ratio()
		var sign_dir: float = facing_sign()
		var step_dist: float = shomen_uchi_step_distance * ratio
		if player and player.current_lane == current_lane:
			var dist_to_player: float = (player.position.x - position.x) * sign_dir
			var min_overlap_gap: float = 120.0 * ratio
			if dist_to_player > 0.0:
				step_dist = minf(step_dist, maxf(0.0, dist_to_player - min_overlap_gap))

		var target_x: float = clampf(position.x + sign_dir * step_dist, min_x, max_x)
		if _cut_step_tween and _cut_step_tween.is_valid():
			_cut_step_tween.kill()
		_cut_step_tween = create_tween()
		_cut_step_tween.tween_property(self, "position:x", target_x, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _process_recover(delta: float) -> void:
	state_timer += delta
	if state_timer >= shomen_uchi_retract_duration:
		_play_idle_breath(delta)

	if state_timer >= maxf(recover_duration, shomen_uchi_retract_duration):
		state = State.APPROACH

func _hide_warning_visuals() -> void:
	warning_bg.visible = false
	warning_fill.visible = false

func _update_warning_polygons(progress: float) -> void:
	var ratio: float = get_depth_ratio()
	var scaled_range: float = shomen_uchi_range * ratio
	var local_len: float = (scaled_range * facing_sign()) / scale.x
	var local_half_h: float = (42.0 * ratio) / scale.y
	var slant_x: float = -local_half_h * perspective_slope

	if progress >= CombatManager.CHARGE_PERFECT_THRESHOLD:
		warning_fill.color = Color(1.0, 0.85, 0.15, 0.72)  # Perfect zone
	elif progress >= CombatManager.CHARGE_GOOD_THRESHOLD:
		warning_fill.color = Color(1.0, 0.48, 0.15, 0.58)  # Good zone
	else:
		warning_fill.color = Color(0.95, 0.15, 0.15, 0.45)  # Default red

	warning_bg.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(local_len + slant_x, -local_half_h),
		Vector2(local_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])

	var fill_len: float = local_len * progress
	warning_fill.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(fill_len + slant_x, -local_half_h),
		Vector2(fill_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])
