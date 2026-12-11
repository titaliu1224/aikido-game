class_name CombatManager
extends Node

@export var player: Player
@export var enemy: Enemy
@export var technique_sprite: Sprite2D
@export var qte_prompt_scene: PackedScene
@export var techniques: Array[TechniqueData] = []

# Combo cancel window & failure screen shake settings
@export var lane_cancel_window: float = 0.12
@export var shake_intensity: float = 14.0
@export var shake_duration: float = 0.30

var is_qte_active: bool = false
var _is_playing_technique: bool = false
var _active_data: TechniqueData
var _sorted_techniques: Array[TechniqueData] = []

var _qte_sequence: Array[Key] = []
var _qte_step: int = 0
var _qte_timer: float = 0.0
var _final_frame_timer: float = 0.0

var _ukemi_roll_dir: float = -1.0
var _ukemi_roll_flip_h: bool = false

var _qte_ui: QtePrompt
var _shake_tween: Tween

func _ready() -> void:
	if not technique_sprite:
		technique_sprite = Sprite2D.new()
		technique_sprite.name = "TechniqueSprite"
		add_child(technique_sprite)
	technique_sprite.visible = false

	# Prioritize techniques with a modifier key (e.g., W + Enter) over plain single-key triggers
	for tech in techniques:
		if tech:
			_sorted_techniques.append(tech)
	_sorted_techniques.sort_custom(func(a: TechniqueData, b: TechniqueData) -> bool:
		return a.trigger_modifier != TechniqueData.TriggerModifier.NONE and b.trigger_modifier == TechniqueData.TriggerModifier.NONE
	)

	if qte_prompt_scene:
		_qte_ui = qte_prompt_scene.instantiate() as QtePrompt
		if _qte_ui:
			_qte_ui.z_index = 100
			add_child(_qte_ui)

	if enemy:
		enemy.shomen_uchi_impacted.connect(_on_enemy_shomen_uchi_impacted)

func _process(delta: float) -> void:
	if is_qte_active and _active_data:
		_qte_timer -= delta
		if _qte_ui:
			_qte_ui.update_progress(_qte_timer / maxf(_active_data.qte_key_time_limit, 0.01))
		if _qte_timer <= 0.0:
			_fail_qte()
		return

	if _is_playing_technique and _active_data:
		_final_frame_timer += delta
		if _final_frame_timer >= _active_data.final_frame_duration:
			_finish_technique()

func _unhandled_input(event: InputEvent) -> void:
	if is_qte_active:
		if event is InputEventKey and event.pressed and not event.echo:
			var key: Key = event.keycode
			if key not in [KEY_W, KEY_A, KEY_S, KEY_D]:
				return
			get_viewport().set_input_as_handled()
			if key == _qte_sequence[_qte_step]:
				_advance_qte_step()
			else:
				_fail_qte()
		return

	if _is_playing_technique:
		return

	if event.is_action_pressed("trigger_technique"):
		_try_trigger_technique()

func _try_trigger_technique() -> void:
	if not (player and enemy):
		return
	if enemy.state == Enemy.State.IRIMI_NAGE_THROWN or enemy.state == Enemy.State.UKEMI_ROLL:
		return

	var switching_lane: bool = player.is_switching_lane()
	if switching_lane and not player.can_cancel_lane_switch(lane_cancel_window):
		return

	var enemy_on_right: bool = (enemy.position.x >= player.position.x)
	for tech in _sorted_techniques:
		if tech.matches_trigger(enemy_on_right):
			if switching_lane:
				player.revert_lane_switch()
			get_viewport().set_input_as_handled()
			_begin_technique(tech)
			return

func _begin_technique(data: TechniqueData) -> void:
	_active_data = data
	_is_playing_technique = true
	_final_frame_timer = 0.0

	var target_lane: int = enemy.current_lane
	var target_x: float = enemy.position.x
	var enemy_on_right: bool = (enemy.position.x >= player.position.x)
	var enemy_attack_dir: float = -1.0 if enemy_on_right else 1.0
	var paired_flip_h: bool = (enemy_attack_dir > 0.0)

	_ukemi_roll_dir = enemy_attack_dir if data.ukemi_same_as_attack_dir else -enemy_attack_dir
	_ukemi_roll_flip_h = (_ukemi_roll_dir > 0.0)

	player.enter_paired_technique(target_lane, target_x, paired_flip_h)
	enemy.enter_paired_technique()

	var lane_y: float = enemy.lane_y_positions[target_lane]
	var lane_scale: float = enemy.lane_scales[target_lane]
	technique_sprite.position = Vector2(target_x, lane_y)
	technique_sprite.scale = Vector2.ONE * lane_scale
	technique_sprite.flip_h = paired_flip_h
	technique_sprite.visible = true
	_set_technique_frame(0)

	_qte_sequence = data.resolve_qte_keys(enemy_on_right)
	if _qte_sequence.is_empty():
		_set_technique_frame(data.textures.size() - 1)
		return

	is_qte_active = true
	_qte_step = 0
	_qte_timer = data.qte_key_time_limit

	if _qte_ui:
		_qte_ui.position = Vector2(target_x, lane_y - 280.0 * lane_scale)
		_qte_ui.setup(_qte_sequence, _qte_step)

func _advance_qte_step() -> void:
	_qte_step += 1

	if _qte_step < _qte_sequence.size():
		_set_technique_frame(_qte_step)
		_qte_timer = _active_data.qte_key_time_limit
		if _qte_ui:
			_qte_ui.set_current_step(_qte_step)
			_qte_ui.update_progress(1.0)
	else:
		# All QTE keys succeeded -> show the final throw frame
		is_qte_active = false
		if _qte_ui:
			_qte_ui.hide_prompt()
		_final_frame_timer = 0.0
		_set_technique_frame(_active_data.textures.size() - 1)

func _fail_qte() -> void:
	is_qte_active = false
	_is_playing_technique = false
	_active_data = null
	technique_sprite.visible = false
	if _qte_ui:
		_qte_ui.hide_prompt()

	player.exit_paired_technique()
	enemy.cancel_paired_technique()
	_trigger_screen_shake()

func _finish_technique() -> void:
	var end_offset: float = _active_data.ukemi_end_offset_x
	_is_playing_technique = false
	_active_data = null
	technique_sprite.visible = false

	player.exit_paired_technique()
	enemy.start_ukemi_roll(_ukemi_roll_dir, _ukemi_roll_flip_h, end_offset)

func _set_technique_frame(frame_idx: int) -> void:
	if not _active_data or _active_data.textures.is_empty():
		return
	var clamped_idx: int = clampi(frame_idx, 0, _active_data.textures.size() - 1)
	if _active_data.textures[clamped_idx]:
		technique_sprite.texture = _active_data.textures[clamped_idx]

func _trigger_screen_shake() -> void:
	var cam: Camera2D = get_viewport().get_camera_2d()
	if not cam:
		return

	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()

	_shake_tween = create_tween()
	_shake_tween.tween_method(
		func(progress: float) -> void:
			var current_strength: float = shake_intensity * (1.0 - progress)
			cam.offset = Vector2(
				randf_range(-current_strength, current_strength),
				randf_range(-current_strength, current_strength)
			),
		0.0,
		1.0,
		shake_duration
	)
	_shake_tween.tween_callback(func() -> void: cam.offset = Vector2.ZERO)

func _on_enemy_shomen_uchi_impacted(attack_range: float, back_margin: float) -> void:
	if not (player and enemy):
		return

	var rel_x: float = (player.position.x - enemy.position.x) * enemy.facing_sign()
	if player.current_lane == enemy.current_lane and rel_x >= -back_margin and rel_x <= attack_range:
		print("HIT! Player caught by Shomen-uchi.")
	else:
		print("DODGED! Player stepped off the Shomen-uchi line.")
