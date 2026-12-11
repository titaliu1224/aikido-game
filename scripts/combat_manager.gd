class_name CombatManager
extends Node

@export var player: Player
@export var enemy: Enemy
@export var technique_sprite: Sprite2D  # Child Sprite2D used to render combined two-character animations

# Irimi-nage combined animation settings
@export var irimi_nage_textures: Array[Texture2D] = []
@export var irimi_nage_frame_duration: float = 0.22
@export var irimi_nage_end_offset_x: float = 140.0  # Distance Uke is displaced at Frame 4 (calibrated at scale = 0.5)

# QTE & paired animation state
var is_qte_active: bool = false
var _is_playing_technique: bool = false
var _active_technique: StringName = &""
var _technique_timer: float = 0.0

# Post-throw ukemi direction resolved by the active technique
var _ukemi_roll_dir: float = -1.0
var _ukemi_roll_flip_h: bool = false

func _ready() -> void:
	if not technique_sprite:
		technique_sprite = Sprite2D.new()
		technique_sprite.name = "TechniqueSprite"
		add_child(technique_sprite)
	technique_sprite.visible = false

	if player:
		player.technique_requested.connect(_on_player_technique_requested)
	if enemy:
		enemy.shomen_uchi_impacted.connect(_on_enemy_shomen_uchi_impacted)

func _process(delta: float) -> void:
	if _is_playing_technique:
		_process_technique_playback(delta)

func _on_player_technique_requested(technique_name: StringName) -> void:
	if not (player and enemy) or is_qte_active or _is_playing_technique:
		return
	if technique_name != &"irimi_nage":
		return
	if enemy.state == Enemy.State.IRIMI_NAGE_THROWN or enemy.state == Enemy.State.UKEMI_ROLL:
		return

	_begin_qte(technique_name)

func _begin_qte(technique_name: StringName) -> void:
	# TODO: Start QTE sequence, UI prompt, and optional slow-motion here
	# Bypass QTE for now and resolve immediately as success
	_on_qte_resolved(technique_name, true)

func _on_qte_resolved(technique_name: StringName, success: bool) -> void:
	is_qte_active = false
	if not success:
		# TODO: Handle QTE failure (e.g., break stance or resume enemy attack)
		return

	if technique_name == &"irimi_nage":
		_execute_irimi_nage()

func _execute_irimi_nage() -> void:
	_is_playing_technique = true
	_active_technique = &"irimi_nage"
	_technique_timer = 0.0

	var target_lane: int = enemy.current_lane
	var target_x: float = enemy.position.x

	# Enemy's attack direction: +1.0 if approaching from left to right, -1.0 if right to left
	var enemy_attack_dir: float = 1.0 if player.position.x >= enemy.position.x else -1.0
	var paired_flip_h: bool = (enemy_attack_dir > 0.0)

	# Irimi-nage carries Uke along their attack momentum (+1.0 = rolls left-to-right, -1.0 = right-to-left)
	_ukemi_roll_dir = enemy_attack_dir
	_ukemi_roll_flip_h = (_ukemi_roll_dir > 0.0)

	# Hide both individual sprites and align Player to the throw spot for when it reappears
	player.enter_paired_technique(target_lane, target_x, paired_flip_h)
	enemy.enter_paired_technique()

	# Position and show the combined two-character sprite under CombatManager
	technique_sprite.position = Vector2(target_x, enemy.lane_y_positions[target_lane])
	technique_sprite.scale = Vector2.ONE * enemy.lane_scales[target_lane]
	technique_sprite.flip_h = paired_flip_h
	technique_sprite.visible = true

	if not irimi_nage_textures.is_empty() and irimi_nage_textures[0]:
		technique_sprite.texture = irimi_nage_textures[0]

func _process_technique_playback(delta: float) -> void:
	_technique_timer += delta
	var frame_count: int = maxi(irimi_nage_textures.size(), 4)
	var total_duration: float = float(frame_count) * irimi_nage_frame_duration

	if _technique_timer >= total_duration:
		_finish_irimi_nage()
		return

	var frame_idx: int = mini(int(_technique_timer / irimi_nage_frame_duration), irimi_nage_textures.size() - 1)
	if frame_idx >= 0 and irimi_nage_textures[frame_idx]:
		technique_sprite.texture = irimi_nage_textures[frame_idx]

func _finish_irimi_nage() -> void:
	_is_playing_technique = false
	_active_technique = &""
	technique_sprite.visible = false

	player.exit_paired_technique()
	enemy.start_ukemi_roll(_ukemi_roll_dir, _ukemi_roll_flip_h, irimi_nage_end_offset_x)

func _on_enemy_shomen_uchi_impacted(attack_range: float, back_margin: float) -> void:
	if not (player and enemy):
		return

	var rel_x: float = (player.position.x - enemy.position.x) * enemy.facing_sign()
	if player.current_lane == enemy.current_lane and rel_x >= -back_margin and rel_x <= attack_range:
		print("HIT! Player caught by Shomen-uchi.")
	else:
		print("DODGED! Player stepped off the Shomen-uchi line.")
