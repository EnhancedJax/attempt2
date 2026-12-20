extends RigidBody2D

const Burst = preload("impact_burst.gd")

@export_group("Components")
@export var sensor: Area2D
@export var sprite: Sprite2D

var _scuff: Burst


func _ready() -> void:
	sensor.body_entered.connect(_on_body_entered)
	_face(global_rotation)


func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	_face(state.transform.get_rotation())


func _face(angle: float) -> void:
	# Quantize yaw to the illustrated views so the casters remain on the
	# ground and all the artwork stays on the pixel grid during rotation.
	sprite.rotation = -angle
	sprite.frame = posmod(roundi(angle * sprite.hframes / TAU), sprite.hframes)


func _on_body_entered(body: Node2D) -> void:
	# Team layers contain both actors and shots. Only the sensor scans them,
	# so a projectile neither collides with the seat nor consumes pierce.
	var direction: Vector2
	if body is ProjectileBullet:
		direction = body.velocity.normalized()
	elif body is LaserBullet:
		direction = Vector2.RIGHT.rotated(body.global_rotation)
	elif body is CharacterBody2D:
		direction = body.global_position.direction_to(global_position)
		var speed: float = clampf(body.velocity.length(), 40.0, 220.0)
		apply_impulse(direction * speed * 0.85, direction.orthogonal() * 0.8)
		return
	else:
		return
	var offset: float = 1.5 if randf() > 0.5 else -1.5
	apply_impulse(direction * 46, direction.orthogonal() * offset)
	if _scuff == null:
		_scuff = Burst.new()
		add_child(_scuff)
	_scuff.hit(Burst.MaterialType.CASTER, -direction.rotated(-global_rotation))
