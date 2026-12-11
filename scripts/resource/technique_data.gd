class_name TechniqueData
extends Resource

enum QteKey {
	W,
	A,
	S,
	D
}

enum TriggerModifier {
	NONE,
	W,
	A,
	S,
	D
}

@export var technique_id: StringName = &"irimi_nage"
@export var textures: Array[Texture2D] = []            # Frames 0..N-2 = QTE steps, last frame = final throw
@export var final_frame_duration: float = 0.22         # Hold time on the final throw frame before ukemi roll
@export var ukemi_end_offset_x: float = 140.0          # Distance Uke is displaced at the final frame (at scale = 0.5)
@export var ukemi_same_as_attack_dir: bool = true      # true = roll along attack momentum, false = thrown back

@export_group("Trigger")
# Define modifier assuming Enemy is on the right; A and D auto-mirror when Enemy is on the left
@export var trigger_modifier: TriggerModifier = TriggerModifier.W

@export_group("QTE")
# Define keys assuming Enemy is on the right; A and D auto-mirror when Enemy is on the left
@export var default_qte_sequence: Array[QteKey] = [
	QteKey.D,
	QteKey.W,
	QteKey.A
]

func matches_trigger(enemy_on_right: bool) -> bool:
	if trigger_modifier == TriggerModifier.NONE:
		return true
	return Input.is_key_pressed(resolve_modifier_keycode(enemy_on_right))

func uses_vertical_modifier() -> bool:
	return trigger_modifier == TriggerModifier.W or trigger_modifier == TriggerModifier.S

func resolve_modifier_keycode(enemy_on_right: bool) -> Key:
	match trigger_modifier:
		TriggerModifier.W:
			return KEY_W
		TriggerModifier.S:
			return KEY_S
		TriggerModifier.D:
			return KEY_D if enemy_on_right else KEY_A
		TriggerModifier.A:
			return KEY_A if enemy_on_right else KEY_D
	return KEY_NONE

func resolve_qte_keys(enemy_on_right: bool) -> Array[Key]:
	var result: Array[Key] = []
	for k in default_qte_sequence:
		result.append(_map_qte_key(k, enemy_on_right))
	return result

func _map_qte_key(k: QteKey, enemy_on_right: bool) -> Key:
	match k:
		QteKey.W:
			return KEY_W
		QteKey.S:
			return KEY_S
		QteKey.D:
			return KEY_D if enemy_on_right else KEY_A
		QteKey.A:
			return KEY_A if enemy_on_right else KEY_D
	return KEY_NONE
