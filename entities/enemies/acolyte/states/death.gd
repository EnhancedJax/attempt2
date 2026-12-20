class_name AcolyteDeath extends State

var friction: float = 1000.0


func enter() -> void:
	p = sm.parent
	if sm.parent.weapon_node != null:
		if sm.parent.weapon_node is EnemyMagicBook:
			(sm.parent.weapon_node as EnemyMagicBook).cancel_cast()
		sm.parent.weapon_node.queue_free()
		sm.parent.weapon_node = null
	if sm.animator != null:
		sm.animator.play(&"RESET")
		sm.animator.play(&"death")
	sm.animatedSprite.stop()

	var particles: CPUParticles2D = sm.parent.get_node_or_null("CPUParticles2D") as CPUParticles2D
	if particles != null:
		particles.restart()
		particles.emitting = true

	p.disable()
	p.velocity = p.extra_velocity * 4.0


func physics_update(delta: float) -> void:
	p.velocity = p.velocity.move_toward(Vector2.ZERO, friction * delta)
	var collision: KinematicCollision2D = p.move_and_collide(p.velocity * delta)
	if collision != null:
		p.velocity = p.velocity.bounce(collision.get_normal()) * 0.8
