class_name TridentSparks extends CPUParticles2D


func _ready() -> void:
	finished.connect(_on_finished)
	emitting = true


func configure_burst(burst_direction: Vector2, is_wall_impact: bool) -> void:
	if burst_direction.length_squared() > 0.0001:
		direction = burst_direction.normalized()
	if is_wall_impact:
		amount = 14
		spread = 115.0
		initial_velocity_min = 45.0
		initial_velocity_max = 125.0
		lifetime = 0.28
		color = Color(1.0, 0.92, 0.58, 1.0)
	else:
		amount = 18
		spread = 70.0
		initial_velocity_min = 65.0
		initial_velocity_max = 165.0
		lifetime = 0.24
		color = Color(0.58, 0.98, 1.0, 1.0)


func _on_finished() -> void:
	queue_free()
