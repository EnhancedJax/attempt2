class_name AttackBase extends Resource

@export var damage: int
@export var damage_tick_interval: float = -1.0
@export var death_cause: DeathCause = null
var knockback_vector: Vector2 = Vector2.ZERO
