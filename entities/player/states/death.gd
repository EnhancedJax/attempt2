extends State
class_name PlayerDeath

func enter() -> void:
	if sm.player != null:
		sm.player.velocity = Vector2.ZERO
		sm.player.extra_velocity = Vector2.ZERO
		sm.player.impulse_velocity = Vector2.ZERO
		if sm.player.weapon_node != null:
			sm.player.weapon_node.visible = false
			if sm.player.weapon_node is WeaponBase:
				var w: WeaponBase = sm.player.weapon_node as WeaponBase
				w.call_stop_reload()
				if w.bullet_spawner != null:
					w.bullet_spawner.cancel_pending_shots()
	if sm.animatedSprite != null:
		sm.animatedSprite.play("death")

func _on_animated_sprite_2d_animation_finished() -> void:
	if sm.current_state == self and sm.player != null and sm.player.is_dead:
		sm.player.process_mode = Node.PROCESS_MODE_DISABLED
