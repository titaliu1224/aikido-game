extends Sprite2D

# 1. Texture settings (assign your textures in the Inspector panel)
@export var idle_texture: Texture2D
@export var idle_breath_texture: Texture2D
@export var walk_texture: Texture2D

# 2. Movement and 3-lane tatami settings
@export var move_speed: float = 350.0
@export var step_interval: float = 0.18  # Interval in seconds to toggle walk/idle frames
@export var idle_interval: float = 0.60  # Interval in seconds to toggle idle breathing frames
@export var lane_switch_duration: float = 0.18  # Duration in seconds for lane transition

# Perspective slant ratio (dx / dy):
# Negative value means moving UP shifts RIGHT, and moving DOWN shifts LEFT
@export var perspective_slope: float = -0.35

# Y-positions for the 3 tatami lanes (top, middle, bottom)
var lane_y_positions: Array[float] = [856.0, 987.0, 1145.0]
var lane_scales: Array[float] = [0.4, 0.5, 0.6]  # Subtle depth scaling per lane
var current_lane: int = 1  # Default to middle lane (0 = top, 1 = middle, 2 = bottom)

var anim_timer: float = 0.0
var anim_toggle: bool = false
var was_moving: bool = false

# Smooth horizontal perspective shift tracking
var pending_shift_x: float = 0.0
var shift_speed_x: float = 0.0

func _ready() -> void:
	if idle_texture:
		texture = idle_texture
	position.y = lane_y_positions[current_lane]
	scale = Vector2.ONE * lane_scales[current_lane]

func _process(delta: float) -> void:
	# --- Apply smooth perspective X-offset during lane transitions ---
	if not is_zero_approx(pending_shift_x):
		var step_x := shift_speed_x * delta
		if absf(step_x) >= absf(pending_shift_x):
			position.x += pending_shift_x
			pending_shift_x = 0.0
			shift_speed_x = 0.0
		else:
			position.x += step_x
			pending_shift_x -= step_x

	# --- Horizontal movement (Left/Right arrows or A/D) ---
	var dir_x := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		dir_x = -1.0
	if Input.is_key_pressed(KEY_D):
		dir_x = 1.0

	var is_moving := (dir_x != 0) or (not is_zero_approx(pending_shift_x))

	if dir_x != 0:
		position.x += dir_x * move_speed * delta

	# --- Animation state handling ---
	if is_moving:
		if not was_moving:
			anim_timer = 0.0
			anim_toggle = true
			if walk_texture:
				texture = walk_texture
		
		anim_timer += delta
		if anim_timer >= step_interval:
			anim_timer = 0.0
			anim_toggle = !anim_toggle
			texture = walk_texture if anim_toggle else idle_texture
	else:
		# Reset immediately to base idle stance upon stopping
		if was_moving:
			anim_timer = 0.0
			anim_toggle = false
			if idle_texture:
				texture = idle_texture
		
		# Two-frame idle breathing cycle when stationary
		anim_timer += delta
		if anim_timer >= idle_interval:
			anim_timer = 0.0
			anim_toggle = !anim_toggle
			if anim_toggle and idle_breath_texture:
				texture = idle_breath_texture
			elif idle_texture:
				texture = idle_texture

	was_moving = is_moving

	# Clamp horizontal movement within the 4000px dojo boundaries
	position.x = clamp(position.x, 200.0, 3800.0)

func _unhandled_input(event: InputEvent) -> void:
	# --- Vertical lane switching (Up/Down arrows or W/S) ---
	if event.is_action_pressed("ui_up") or (event is InputEventKey and event.pressed and event.keycode == KEY_W):
		change_lane(-1)
	elif event.is_action_pressed("ui_down") or (event is InputEventKey and event.pressed and event.keycode == KEY_S):
		change_lane(1)

func change_lane(direction: int) -> void:
	var target_lane := clampi(current_lane + direction, 0, lane_y_positions.size() - 1)
	if target_lane == current_lane:
		return
	
	# Calculate Y distance and corresponding perspective X shift
	var delta_y := lane_y_positions[target_lane] - lane_y_positions[current_lane]
	pending_shift_x += delta_y * perspective_slope
	shift_speed_x = pending_shift_x / lane_switch_duration
	
	current_lane = target_lane
	
	# Trigger stepping pose and smoothly transition Y and scale
	if walk_texture:
		texture = walk_texture
	var tween := create_tween().set_parallel(true)
	tween.tween_property(self, "position:y", lane_y_positions[current_lane], lane_switch_duration).set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "scale", Vector2.ONE * lane_scales[current_lane], lane_switch_duration)
