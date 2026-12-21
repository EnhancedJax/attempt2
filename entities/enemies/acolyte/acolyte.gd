class_name ArcaneAcolyte extends EntityBase


func _ready() -> void:
	if display_name.is_empty():
		display_name = "Arcane Acolyte"
	super._ready()
	equip_weapon(1)
	$CPUParticles2D.emitting = true


func _process(delta: float) -> void:
	super._process(delta)
	if weapon_node != null:
		weapon_node.update_sprite_flip(get_aim_position())
		weapon_node.visible = true


func _on_hitbox_hit(attack: AttackBase) -> void:
	super._on_hitbox_hit(attack)
	Main.signal_player_landed_hit.emit()
	SoundManager.play_at_position_varied("acolyte", "hit", global_position, randf_range(0.88, 1.15), 1.0)


func get_aim_position() -> Vector2:
	if Main.player != null and is_instance_valid(Main.player):
		return Main.player.global_position
	return global_position


func do_die() -> void:
	SoundManager.play_at_position_varied("acolyte", "die", global_position, randf_range(0.88, 1.12), 1.0)
