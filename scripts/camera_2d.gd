extends Camera2D

@export var player: TatamiCharacter
@export var enemy: TatamiCharacter
@export var smooth_speed: float = 5.0

func _ready() -> void:
	if player and enemy:
		global_position = (player.global_position + enemy.global_position) * 0.5

func _process(delta: float) -> void:
	if player and enemy:
		var target_pos := (player.global_position + enemy.global_position) * 0.5
		global_position = global_position.lerp(target_pos, smooth_speed * delta)
