class_name RepulseGrenade extends GrenadeUtilityBase

@export_group("Audio")
@export var sound_bank_label: String = "repulse_grenade"


func _on_grenade_thrown(start_pos: Vector2, _target_pos: Vector2) -> void:
	SoundManager.play_at_position_varied(sound_bank_label, "throw", start_pos, randf_range(0.92, 1.1), 1.0)
