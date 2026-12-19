class_name ImpulseGrenade extends GrenadeUtilityBase


func _on_grenade_thrown(start_pos: Vector2, _target_pos: Vector2) -> void:
	SoundManager.play_at_position_varied("impulse_grenade", "throw", start_pos, randf_range(0.94, 1.08), 0.0)
