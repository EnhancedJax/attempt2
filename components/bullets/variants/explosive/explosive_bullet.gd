class_name ExplosiveBullet
extends ProjectileBullet

@export var smoke_trail: CPUParticles2D

var _explosive_props: ExplosiveBulletProps = null
var _has_detonated: bool = false
var _travel_dir: Vector2 = Vector2.RIGHT


func initialize(_bullet_data: Variant, _start_rotation: float) -> void:
	super.initialize(_bullet_data, _start_rotation)
	_explosive_props = _bullet_data as ExplosiveBulletProps
	_has_detonated = false
	_travel_dir = Vector2(cos(_start_rotation), sin(_start_rotation)).normalized()

	# Use a zero-damage AttackBase so HurtboxComponent invokes handle_hit() and lets
	# ExplosionSystem.detonate() apply exact AoE damage once without double-damaging.
	ATTACK = AttackBase.new()
	ATTACK.damage = 0
	ATTACK.knockback_vector = Vector2.ZERO

	if smoke_trail != null and _explosive_props != null:
		smoke_trail.emitting = _explosive_props.has_smoke_trail
		if _explosive_props.has_smoke_trail:
			var grad: Gradient = Gradient.new()
			grad.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
			var mid_col: Color = _explosive_props.trail_color_start.lerp(_explosive_props.trail_color_end, 0.45)
			mid_col.a = 0.65
			grad.colors = PackedColorArray([_explosive_props.trail_color_start, mid_col, _explosive_props.trail_color_end])
			smoke_trail.color_ramp = grad


func _physics_process(delta: float) -> void:
	if _has_detonated:
		return
	if _explosive_props != null and _explosive_props.acceleration > 0.0 and velocity.length_squared() > 0.01:
		var dir: Vector2 = velocity.normalized()
		var next_speed: float = minf(_explosive_props.max_speed, velocity.length() + _explosive_props.acceleration * delta)
		velocity = dir * next_speed
		_travel_dir = dir
		if bullet_data != null and bullet_data.should_rotate:
			rotation = dir.angle()
	super._physics_process(delta)


func handle_hit() -> void:
	if _has_detonated:
		return
	signal_bullet_collision.emit()
	_detonate()


func _timeout() -> void:
	if _has_detonated:
		return
	signal_bullet_collision.emit()
	_detonate()


func _handle_remove() -> void:
	if not _has_detonated:
		_detonate()
		return
	_disable()
	signal_bullet_removed.emit()


func _detonate() -> void:
	if _has_detonated:
		return
	_has_detonated = true
	if smoke_trail != null:
		smoke_trail.emitting = false

	if _explosive_props != null:
		var config: ExplosionConfig = _explosive_props.to_explosion_config()
		ExplosionSystem.detonate(self, global_position, config, Main.player, _travel_dir)

	_disable()
	signal_bullet_removed.emit()
