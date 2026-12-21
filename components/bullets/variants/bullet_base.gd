class_name Bullet
extends RigidBody2D

signal signal_bullet_collision()
signal signal_bullet_removed()

func initialize(_bullet_data: Variant, _start_rotation: float) -> void:
	pass

func handle_hit() -> void:
	pass

func set_death_cause(_cause: DeathCause) -> void:
	pass

func force_clear() -> void:
	handle_hit()
