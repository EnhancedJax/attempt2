extends HurtboxComponent


func _on_body_entered(body: Node2D) -> void:
	# The projectile's swept collision already delivered this hit. Keep the
	# ordinary area path for beam damage and its repeated damage ticks.
	if body is ProjectileBullet:
		return
	super._on_body_entered(body)
