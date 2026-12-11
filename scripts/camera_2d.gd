extends Camera2D

@export var player: TatamiCharacter
@export var enemy: TatamiCharacter
@export var smooth_speed: float = 5.0

func _ready() -> void:
	if player and enemy:
		global_position = _get_midpoint()

func _process(delta: float) -> void:
	if not (player and enemy):
		return
	var weight: float = 1.0 - exp(-smooth_speed * delta)
	global_position = global_position.lerp(_get_midpoint(), weight)

func _get_midpoint() -> Vector2:
	return (player.global_position + enemy.global_position) * 0.5
