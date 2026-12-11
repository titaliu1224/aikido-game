class_name Player
extends TatamiCharacter

signal technique_requested(technique_name: StringName)

@export var enemy: TatamiCharacter

var was_moving: bool = false
var is_performing_technique: bool = false

func _process(delta: float) -> void:
	super._process(delta)

	if is_performing_technique:
		return

	_face_enemy()

	var dir_x := _get_horizontal_input()
	var is_moving := (dir_x != 0.0) or is_switching_lane()

	if dir_x != 0.0:
		position.x += dir_x * move_speed * delta

	if is_moving:
		if not was_moving:
			anim_timer = 0.0
			anim_toggle = true
			if walk_texture:
				texture = walk_texture
		_play_walk(delta)
	else:
		if was_moving:
			anim_timer = 0.0
			anim_toggle = false
			if idle_texture:
				texture = idle_texture
		_play_idle_breath(delta)

	was_moving = is_moving
	_clamp_dojo_x()

func _face_enemy() -> void:
	if enemy:
		flip_h = (enemy.position.x < position.x)

func _unhandled_input(event: InputEvent) -> void:
	if is_performing_technique:
		return

	# Request Irimi-nage from CombatManager when pressing W + J
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_J:
		if Input.is_key_pressed(KEY_W) or Input.is_action_pressed("ui_up"):
			technique_requested.emit(&"irimi_nage")
			return

	if event.is_action_pressed("ui_up") or (event is InputEventKey and event.pressed and event.keycode == KEY_W):
		change_lane(-1)
	elif event.is_action_pressed("ui_down") or (event is InputEventKey and event.pressed and event.keycode == KEY_S):
		change_lane(1)

func enter_paired_technique(target_lane: int, target_x: float, paired_flip_h: bool) -> void:
	is_performing_technique = true
	was_moving = false
	visible = false

	current_lane = target_lane
	cancel_lane_switch()
	position.x = target_x
	flip_h = paired_flip_h

func exit_paired_technique() -> void:
	is_performing_technique = false
	visible = true
	anim_timer = 0.0
	anim_toggle = false
	if idle_texture:
		texture = idle_texture

func _get_horizontal_input() -> float:
	var dir_x := Input.get_axis("ui_left", "ui_right")
	if Input.is_key_pressed(KEY_A):
		dir_x = -1.0
	if Input.is_key_pressed(KEY_D):
		dir_x = 1.0
	return dir_x
