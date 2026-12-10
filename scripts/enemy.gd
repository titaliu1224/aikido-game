extends TatamiCharacter

enum State { APPROACH, SHOMEN_UCHI_TELEGRAPH, SHOMEN_UCHI_CUT, RECOVER }

# Target and Shomen-uchi 4-frame sequence textures
@export var player: TatamiCharacter
@export var shomen_uchi_raise_texture: Texture2D    # Frame 1: Raising hands
@export var shomen_uchi_charge_texture: Texture2D   # Frame 2: Holding / charging at the top
@export var shomen_uchi_cut_texture: Texture2D      # Frame 3: Downward cut landing at shoulder level
@export var shomen_uchi_retract_texture: Texture2D  # Frame 4: Stepping forward and retracting hands

# Shomen-uchi timing and spacing settings (calibrated at middle lane scale = 0.5)
@export var min_maai_distance: float = 180.0          # Minimum spacing (maai) so enemy doesn't overlap player
@export var shomen_uchi_range: float = 320.0          # Effective horizontal reach of Shomen-uchi
@export var shomen_uchi_step_distance: float = 130.0  # Forward step distance between Frame 3 and Frame 4
@export var shomen_uchi_raise_duration: float = 0.35  # Frame 1 duration (raising hands)
@export var shomen_uchi_charge_duration: float = 0.75 # Frame 2 duration (holding before cut)
@export var shomen_uchi_cut_duration: float = 0.25    # Frame 3 duration (main downward cut)
@export var shomen_uchi_retract_duration: float = 0.25# Frame 4 duration (retracting pose)
@export var recover_duration: float = 0.90            # Total cooldown before next action

var state: State = State.APPROACH
var state_timer: float = 0.0

# Dynamic floor telegraph visuals
var warning_bg: Polygon2D
var warning_fill: Polygon2D

func _ready() -> void:
	# Override defaults so enemy always renders 1px behind the player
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

	_clamp_dojo_x()

func _get_depth_ratio() -> float:
	# Normalize current lane scale against the middle lane (index 1 = 0.5)
	var base_scale := lane_scales[1] if lane_scales.size() > 1 else 0.5
	return scale.x / base_scale

func _get_scaled_maai() -> float:
	return min_maai_distance * _get_depth_ratio()

func _get_scaled_shomen_uchi_range() -> float:
	return shomen_uchi_range * _get_depth_ratio()

func _get_scaled_step_distance() -> float:
	return shomen_uchi_step_distance * _get_depth_ratio()

func _facing_sign() -> float:
	return -1.0 if flip_h else 1.0

func _face_player() -> void:
	if player:
		flip_h = (player.position.x < position.x)

func _process_approach(delta: float) -> void:
	if not player:
		_play_idle_breath(delta)
		return

	_face_player()

	# Align with player's lane first if on a different track
	if player.current_lane != current_lane and not is_switching_lane():
		var dir := 1 if player.current_lane > current_lane else -1
		change_lane(dir)

	var dist_x := position.x - player.position.x
	var abs_dist := absf(dist_x)
	var scaled_range := _get_scaled_shomen_uchi_range()
	var scaled_maai := _get_scaled_maai()

	if abs_dist > scaled_range * 0.85:
		var move_dir := -1.0 if dist_x > 0.0 else 1.0
		position.x += move_dir * move_speed * delta
		_play_walk(delta)
	elif abs_dist < scaled_maai:
		var back_dir := 1.0 if dist_x >= 0.0 else -1.0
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
	# Cancel Shomen-uchi if the player crossed behind the enemy during wind-up
	if player:
		var rel_x := (player.position.x - position.x) * _facing_sign()
		var back_margin := 20.0 * _get_depth_ratio()
		if rel_x < -back_margin:
			_hide_warning_visuals()
			state = State.APPROACH
			return

	state_timer += delta

	if state_timer >= shomen_uchi_raise_duration and shomen_uchi_charge_texture:
		texture = shomen_uchi_charge_texture

	var total_telegraph := shomen_uchi_raise_duration + shomen_uchi_charge_duration
	var progress := clampf(state_timer / total_telegraph, 0.0, 1.0)
	_update_warning_polygons(progress)

	if state_timer >= total_telegraph:
		_enter_shomen_uchi_cut()

func _enter_shomen_uchi_cut() -> void:
	state = State.SHOMEN_UCHI_CUT
	state_timer = 0.0
	_hide_warning_visuals()

	if shomen_uchi_cut_texture:
		texture = shomen_uchi_cut_texture

	if player:
		var ratio := _get_depth_ratio()
		var rel_x := (player.position.x - position.x) * _facing_sign()
		var scaled_range := shomen_uchi_range * ratio
		var back_margin := 20.0 * ratio
		if player.current_lane == current_lane and rel_x >= -back_margin and rel_x <= scaled_range:
			print("HIT! Player caught by Shomen-uchi.")
		else:
			print("DODGED! Player stepped off the Shomen-uchi line.")

func _process_shomen_uchi_cut(delta: float) -> void:
	state_timer += delta
	if state_timer >= shomen_uchi_cut_duration:
		state = State.RECOVER
		state_timer = 0.0

		if shomen_uchi_retract_texture:
			texture = shomen_uchi_retract_texture
		elif idle_texture:
			texture = idle_texture

		# Step forward along facing direction between Frame 3 and Frame 4
		# Only clamp distance to avoid overlapping if the player is still on the same lane
		var ratio := _get_depth_ratio()
		var sign_dir := _facing_sign()
		var step_dist := shomen_uchi_step_distance * ratio
		if player and player.current_lane == current_lane:
			var dist_to_player := (player.position.x - position.x) * sign_dir
			var min_overlap_gap := 120.0 * ratio
			if dist_to_player > 0.0:
				step_dist = minf(step_dist, maxf(0.0, dist_to_player - min_overlap_gap))

		var target_x := clampf(position.x + sign_dir * step_dist, min_x, max_x)
		var tween := create_tween()
		tween.tween_property(self, "position:x", target_x, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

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
	var ratio := _get_depth_ratio()
	var scaled_range := shomen_uchi_range * ratio
	var local_len := (scaled_range * _facing_sign()) / scale.x
	var local_half_h := (42.0 * ratio) / scale.y
	var slant_x := (-local_half_h * perspective_slope)

	warning_bg.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(local_len + slant_x, -local_half_h),
		Vector2(local_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])

	var fill_len := local_len * progress
	warning_fill.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(fill_len + slant_x, -local_half_h),
		Vector2(fill_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])
