extends State
class_name PlayerDeath

func enter():
	sm.player.weapon_node.queue_free()
	sm.animatedSprite.play("death")

func _on_animated_sprite_2d_animation_finished() -> void:
	if sm.current_state == self:
		sm.player.process_mode = Node.PROCESS_MODE_DISABLED
