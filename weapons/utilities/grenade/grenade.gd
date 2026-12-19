class_name FragGrenadeUtility extends GrenadeUtilityBase


func _ready() -> void:
	utility_name = "Grenade"
	max_charges = 1
	refill_time = 10.0
	use_cooldown = 0.0
	max_throw_distance = 140.0
	super._ready()


func _on_grenade_thrown(start_pos: Vector2, _target_pos: Vector2) -> void:
	SoundManager.play_at_position_varied("grenade", "throw", start_pos, randf_range(0.92, 1.08), 0.0)
