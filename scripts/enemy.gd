extends Sprite2D

enum State { APPROACH, SHOMEN_UCHI_TELEGRAPH, SHOMEN_UCHI_CUT, RECOVER }

# 1. Target and base movement textures (assign in Inspector)
@export var player: Node2D
@export var idle_texture: Texture2D
@export var idle_breath_texture: Texture2D
@export var walk_texture: Texture2D

# 2. Shomen-uchi 4-frame sequence textures (assign in Inspector)
@export var shomen_uchi_raise_texture: Texture2D    # Frame 1: Raising hands
@export var shomen_uchi_charge_texture: Texture2D   # Frame 2: Holding / charging at the top
@export var shomen_uchi_cut_texture: Texture2D      # Frame 3: Downward cut landing at shoulder level
@export var shomen_uchi_retract_texture: Texture2D  # Frame 4: Stepping forward and retracting hands

# 3. Movement and 3-lane tatami settings (match player.gd)
@export var move_speed: float = 200.0
@export var step_interval: float = 0.22
@export var idle_interval: float = 0.60
@export var lane_switch_duration: float = 0.22
@export var perspective_slope: float = -0.35

# 4. Shomen-uchi timing and spacing settings
@export var min_maai_distance: float = 180.0          # Minimum spacing (maai) so enemy doesn't overlap player
@export var shomen_uchi_range: float = 320.0          # Effective horizontal reach of Shomen-uchi
@export var shomen_uchi_step_distance: float = 65.0   # Forward step distance between Frame 3 and Frame 4
@export var shomen_uchi_raise_duration: float = 0.35  # Frame 1 duration (raising hands)
@export var shomen_uchi_charge_duration: float = 0.75 # Frame 2 duration (holding before cut)
@export var shomen_uchi_cut_duration: float = 0.25    # Frame 3 duration (main downward cut)
@export var shomen_uchi_retract_duration: float = 0.25# Frame 4 duration (retracting pose)
@export var recover_duration: float = 0.90            # Total cooldown before next action

# Y-positions set 1px lower (higher up on screen) than player's [856, 987, 1145] so player always renders in front
var lane_y_positions: Array[float] = [855.0, 986.0, 1144.0]
var lane_scales: Array[float] = [0.4, 0.5, 0.6]
var current_lane: int = 1

var state: State = State.APPROACH
var state_timer: float = 0.0
var anim_timer: float = 0.0
var anim_toggle: bool = false

# Smooth horizontal perspective shift tracking
var pending_shift_x: float = 0.0
var shift_speed_x: float = 0.0

# Dynamic floor telegraph visuals
var warning_bg: Polygon2D
var warning_fill: Polygon2D

func _ready() -> void:
	if idle_texture:
		texture = idle_texture
	position.y = lane_y_positions[current_lane]
	scale = Vector2.ONE * lane_scales[current_lane]
	_setup_warning_visuals()

func _setup_warning_visuals() -> void:
	# Create translucent red danger zone on the tatami behind the enemy sprite
	warning_bg = Polygon2D.new()
	warning_bg.color = Color(0.95, 0.18, 0.18, 0.22)
	warning_bg.show_behind_parent = true
	warning_bg.visible = false
	add_child(warning_bg)

	# Create inner fill bar that expands as the cut approaches
	warning_fill = Polygon2D.new()
	warning_fill.color = Color(0.95, 0.15, 0.15, 0.45)
	warning_fill.show_behind_parent = true
	warning_fill.visible = false
	add_child(warning_fill)

func _process(delta: float) -> void:
	_apply_perspective_shift(delta)

	match state:
		State.APPROACH:
			_process_approach(delta)
		State.SHOMEN_UCHI_TELEGRAPH:
			_process_shomen_uchi_telegraph(delta)
		State.SHOMEN_UCHI_CUT:
			_process_shomen_uchi_cut(delta)
		State.RECOVER:
			_process_recover(delta)

	position.x = clamp(position.x, 200.0, 3800.0)

func _apply_perspective_shift(delta: float) -> void:
	if not is_zero_approx(pending_shift_x):
		var step_x := shift_speed_x * delta
		if absf(step_x) >= absf(pending_shift_x):
			position.x += pending_shift_x
			pending_shift_x = 0.0
			shift_speed_x = 0.0
		else:
			position.x += step_x
			pending_shift_x -= step_x

func _face_player() -> void:
	if player:
		flip_h = (player.position.x < position.x)

func _process_approach(delta: float) -> void:
	if not player:
		_play_idle_breath(delta)
		return

	_face_player()

	# Align with player's lane first if on a different track
	var player_lane: int = player.get("current_lane") if player.get("current_lane") != null else current_lane
	if player_lane != current_lane and is_zero_approx(pending_shift_x):
		var dir := 1 if player_lane > current_lane else -1
		change_lane(dir)

	var dist_x := position.x - player.position.x
	var abs_dist := absf(dist_x)

	if abs_dist > shomen_uchi_range * 0.85:
		# Walk toward the player until within Shomen-uchi range
		var move_dir := -1.0 if dist_x > 0 else 1.0
		position.x += move_dir * move_speed * delta
		_play_walk(delta)
	elif abs_dist < min_maai_distance:
		# Step back slightly to maintain proper combat spacing (maai)
		var back_dir := 1.0 if dist_x >= 0 else -1.0
		position.x += back_dir * (move_speed * 0.85) * delta
		_play_walk(delta)
	elif player_lane == current_lane and is_zero_approx(pending_shift_x):
		# Begin Shomen-uchi sequence
		_enter_shomen_uchi_telegraph()
	else:
		_play_idle_breath(delta)

func _enter_shomen_uchi_telegraph() -> void:
	_face_player()
	state = State.SHOMEN_UCHI_TELEGRAPH
	state_timer = 0.0

	# Frame 1: Raising hands
	if shomen_uchi_raise_texture:
		texture = shomen_uchi_raise_texture

	warning_bg.visible = true
	warning_fill.visible = true
	_update_warning_polygons(0.0)

func _process_shomen_uchi_telegraph(delta: float) -> void:
	# Cancel Shomen-uchi if the player crossed behind the enemy during wind-up
	if player:
		var facing_sign := -1.0 if flip_h else 1.0
		var rel_x := (player.position.x - position.x) * facing_sign
		if rel_x < -20.0:
			warning_bg.visible = false
			warning_fill.visible = false
			state = State.APPROACH
			return

	state_timer += delta

	# Transition sequentially from Frame 1 (raise) to Frame 2 (charge hold)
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
	warning_bg.visible = false
	warning_fill.visible = false

	# Frame 3: Downward cut landing at shoulder level
	if shomen_uchi_cut_texture:
		texture = shomen_uchi_cut_texture

	# Check if the player is still in the Shomen-uchi danger zone upon impact
	if player:
		var player_lane: int = player.get("current_lane") if player.get("current_lane") != null else -1
		var facing_sign := -1.0 if flip_h else 1.0
		var rel_x := (player.position.x - position.x) * facing_sign
		if player_lane == current_lane and rel_x >= -20.0 and rel_x <= shomen_uchi_range:
			print("HIT! Player caught by Shomen-uchi.")
		else:
			print("DODGED! Player stepped off the Shomen-uchi line.")

func _process_shomen_uchi_cut(delta: float) -> void:
	state_timer += delta
	if state_timer >= shomen_uchi_cut_duration:
		state = State.RECOVER
		state_timer = 0.0

		# Frame 4: Retracting pose
		if shomen_uchi_retract_texture:
			texture = shomen_uchi_retract_texture
		elif idle_texture:
			texture = idle_texture

		# Step forward along facing direction between Frame 3 and Frame 4 without passing through player
		var facing_sign := -1.0 if flip_h else 1.0
		var step_dist := shomen_uchi_step_distance
		if player:
			var dist_to_player := (player.position.x - position.x) * facing_sign
			if dist_to_player > 0.0:
				step_dist = minf(step_dist, maxf(0.0, dist_to_player - 120.0))

		var target_x := clampf(position.x + facing_sign * step_dist, 200.0, 3800.0)
		var tween := create_tween()
		tween.tween_property(self, "position:x", target_x, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _process_recover(delta: float) -> void:
	state_timer += delta
	# Hold Frame 4 (retracting pose) briefly before returning to idle breathing
	if state_timer >= shomen_uchi_retract_duration:
		_play_idle_breath(delta)

	if state_timer >= recover_duration:
		state = State.APPROACH

func _update_warning_polygons(progress: float) -> void:
	# Convert world dimensions to local node coordinates (accounting for lane scale)
	var facing_sign := -1.0 if flip_h else 1.0
	var local_len := (shomen_uchi_range * facing_sign) / scale.x
	var local_half_h := 42.0 / scale.y
	var slant_x := (-local_half_h * perspective_slope)

	# Full danger zone outline
	warning_bg.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(local_len + slant_x, -local_half_h),
		Vector2(local_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])

	# Expanding fill bar showing time until impact
	var fill_len := local_len * progress
	warning_fill.polygon = PackedVector2Array([
		Vector2(slant_x, -local_half_h),
		Vector2(fill_len + slant_x, -local_half_h),
		Vector2(fill_len - slant_x, local_half_h),
		Vector2(-slant_x, local_half_h)
	])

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

func change_lane(direction: int) -> void:
	var target_lane := clampi(current_lane + direction, 0, lane_y_positions.size() - 1)
	if target_lane == current_lane:
		return

	var delta_y := lane_y_positions[target_lane] - lane_y_positions[current_lane]
	pending_shift_x += delta_y * perspective_slope
	shift_speed_x = pending_shift_x / lane_switch_duration
	current_lane = target_lane

	if walk_texture:
		texture = walk_texture
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", lane_y_positions[current_lane], lane_switch_duration).set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "scale", Vector2.ONE * lane_scales[current_lane], lane_switch_duration)
