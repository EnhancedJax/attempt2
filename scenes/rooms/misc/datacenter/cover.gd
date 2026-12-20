extends StaticBody2D

const Burst = preload("impact_burst.gd")
const Kind = Burst.MaterialType

@export_group("Cover")
@export var kind: Burst.MaterialType
@export_range(0, 2) var variant: int = 0
## Remaining health at the start of each damage frame, excluding rubble.
@export var thresholds: Array[int] = []

@export_group("Components")
@export var health: HealthComponent
@export var hurtbox: HurtboxComponent
@export var footprint: CollisionShape2D
@export var sprite: Sprite2D
@export var status_light: PointLight2D
@export var indicator: Polygon2D

var _hit: Burst
var _leak: Burst
var _shake: Tween
var _stage: int = 0
var _elapsed: float = 0.0
var _until_leak: float = 0.0
var _normal: Vector2 = Vector2.ZERO
var _contact: Vector2 = Vector2.ZERO


func _ready() -> void:
	sprite.frame_coords = Vector2i(0, mini(sprite.vframes - 1, variant))
	hurtbox.signal_hit.connect(_on_hit)
	health.signal_health_depleted.connect(_on_depleted)
	_elapsed = randf_range(0, TAU)
	set_process(kind == Kind.STASIS)


# Solid contacts stop a projectile before it overlaps our Area2D.
func hit_solid_cover(attack: AttackBase, point: Vector2, normal: Vector2) -> void:
	if health.is_dead or attack == null or attack.damage <= 0:
		return
	_contact = to_local(point)
	_normal = normal
	hurtbox.signal_hit.emit(attack)
	_normal = Vector2.ZERO


# Sprite origins sort near the front of the footprint. Keep effects on the artwork.
func _art_center() -> Vector2:
	return sprite.position + sprite.offset


func _on_hit(attack: AttackBase) -> void:
	if health.is_dead:
		return
	health.take_damage(attack.damage)
	if health.is_dead:
		return
	if _hit == null:
		_hit = Burst.new()
		add_child(_hit)
	var direction: Vector2 = _normal
	_hit.position = _contact
	if direction.is_zero_approx():
		direction = Vector2.UP if attack.knockback_vector.is_zero_approx() else -attack.knockback_vector.normalized()
		_hit.position = _art_center()
	_hit.hit(kind, direction, variant == 1)
	while _stage < thresholds.size() and health.health <= thresholds[_stage]:
		_stage += 1
	sprite.frame_coords = Vector2i(_stage, sprite.frame_coords.y)
	if kind == Kind.SERVER or kind == Kind.PILLAR:
		if _shake != null:
			_shake.kill()
		sprite.position.x = -1
		_shake = create_tween()
		_shake.tween_property(sprite, "position:x", 1.0, 0.03)
		_shake.tween_property(sprite, "position:x", 0.0, 0.03)
	if kind != Kind.DESK and kind != Kind.CASE and _stage > 0:
		set_process(true)


func _process(delta: float) -> void:
	_elapsed += delta
	if kind == Kind.STASIS:
		# FogOfWar controls energy. Pulse color independently throughout reveal.
		status_light.color = Color("5e9aaa").lerp(Color("bac8ce"), 0.23 + 0.22 * sin(_elapsed * 2.0))
	elif kind == Kind.SERVER:
		indicator.color = Color("b88642") if _stage == 1 else Color("a64d43")
		indicator.visible = sin(_elapsed * (5 if _stage == 1 else 16)) > 0
	if _stage == 0 or _stage < thresholds.size():
		return
	_until_leak -= delta
	if _until_leak > 0:
		return
	if _leak == null:
		_leak = Burst.new()
		add_child(_leak)
		_leak.position = _art_center()
	match kind:
		Kind.STASIS:
			_leak.position = status_light.position + Vector2(8, 3)
			_until_leak = 0.45
		Kind.PILLAR:
			_leak.position = Vector2(randf_range(-10, 10), -30)
			_until_leak = 0.6
		_:
			if indicator != null:
				_leak.position = to_local(indicator.global_position)
			_until_leak = randf_range(0.9, 1.8)
	_leak.leak(kind)


func _on_depleted() -> void:
	health.is_dead = true
	set_process(false)
	footprint.set_deferred("disabled", true)
	hurtbox.queue_free()
	collision_layer = 0
	if status_light != null:
		status_light.visible = false
		_spill_coolant()
	if indicator != null:
		indicator.visible = false
	if _shake != null:
		_shake.kill()
	sprite.position.x = 0.0
	sprite.frame_coords = Vector2i(sprite.hframes - 1, sprite.frame_coords.y)
	z_index = -1
	var finale: Burst = Burst.new()
	get_parent().add_child(finale)
	finale.position = position + _art_center()
	finale.shatter(kind, variant == 1)


func _spill_coolant() -> void:
	# The painted wet base remains fixed while the outer pool seeps beyond it.
	var pool: Polygon2D = Polygon2D.new()
	pool.show_behind_parent = true
	pool.color = Color("30494fe0")
	pool.position.y = 5 if thresholds.size() == 1 else 10
	pool.polygon = PackedVector2Array([
		Vector2(-13, -6), Vector2(13, -6), Vector2(13, -4), Vector2(18, -4),
		Vector2(18, 0), Vector2(21, 0), Vector2(21, 4), Vector2(16, 4),
		Vector2(16, 6), Vector2(9, 6), Vector2(9, 10), Vector2(1, 10),
		Vector2(1, 8), Vector2(-11, 8), Vector2(-11, 6), Vector2(-15, 6),
		Vector2(-15, 3), Vector2(-19, 3), Vector2(-19, -2), Vector2(-13, -2)
	])
	pool.scale = Vector2(0.48, 0.35)
	sprite.add_child(pool)
	create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(
		pool, "scale", Vector2.ONE, 0.82)
