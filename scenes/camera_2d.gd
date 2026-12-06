extends Camera2D

@export var player: Node2D
@export var enemy: Node2D
@export var smooth_speed: float = 5.0

func _process(delta: float) -> void:
	if player and enemy:
		# Track the midpoint between player and enemy
		var target_pos := (player.global_position + enemy.global_position) * 0.5
		global_position = global_position.lerp(target_pos, smooth_speed * delta)
