class_name FragGrenadeProjectile extends GrenadeProjectileBase

@export_group("Explosion Settings")
@export var blast_radius: float = 80.0
@export var point_blank_radius: float = 16.0
@export var max_damage: int = 20
@export var min_damage: int = 10
@export var knockback_strength: float = 260.0
@export var camera_shake_strength: float = 14.0
@export var impact_frame_duration: float = 0.03

@export_group("Effects")
@export var vfx_scene: PackedScene
@export var scorch_decal_scene: PackedScene
@export var sprite_node: Sprite2D

var _flash_accum: float = 0.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _has_landed and not _has_detonated and sprite_node != null:
		_flash_accum += delta
		var pulse: float = 0.5 + 0.5 * sin(_flash_accum * 55.0)
		sprite_node.modulate = Color(1.0 + pulse * 1.4, 1.0 - pulse * 0.45, 1.0 - pulse * 0.45, 1.0)


func _on_landed() -> void:
	if visual_root != null:
		visual_root.scale = Vector2(1.18, 0.82)
		var tween: Tween = create_tween()
		tween.tween_property(visual_root, "scale", Vector2.ONE, 0.1)


func _on_detonate() -> void:
	_apply_blast_damage()
	_spawn_scorch_decal()
	_spawn_explosion_vfx()

	SoundManager.play_at_position_varied("grenade", "explode", global_position, randf_range(0.92, 1.08), 0.0)
	SoundManager.play_at_position_varied("grenade", "debris", global_position, randf_range(0.88, 1.12), -2.0)

	if Main.camera != null:
		Main.camera.apply_shake(camera_shake_strength)
	Main.impact_frame(impact_frame_duration)

	queue_free()


func _apply_blast_damage() -> void:
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = blast_radius

	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, global_position)
	query.collision_mask = 4 | 8
	query.collide_with_bodies = true
	query.collide_with_areas = true

	var results: Variant = space_state.intersect_shape(query, 64)
	var hit_targets: Array[Node] = []

	for result: Variant in results:
		var collider_obj: Object = result.get("collider")
		if not (collider_obj is Node):
			continue
		var collider_node: Node = collider_obj as Node
		var hurtbox: HurtboxComponent = _resolve_hurtbox(collider_node)
		if hurtbox == null:
			continue

		var target_node: Node = hurtbox.get_parent()
		if target_node == null or target_node == owner_player:
			continue
		if hit_targets.has(target_node):
			continue
		if not _is_valid_blast_target(target_node):
			continue

		hit_targets.append(target_node)

		var target_pos: Vector2 = global_position
		if target_node is Node2D:
			target_pos = (target_node as Node2D).global_position

		var delta_vec: Vector2 = target_pos - global_position
		var dist: float = delta_vec.length()
		var damage: int = _compute_damage(dist)
		var dir: Vector2 = delta_vec.normalized() if dist > 0.001 else Vector2.RIGHT
		var kb_scale: float = lerpf(1.0, 0.45, clampf(dist / maxf(1.0, blast_radius), 0.0, 1.0))
		var knockback: Vector2 = dir * knockback_strength * kb_scale

		var attack: AttackBase = AttackBase.new()
		attack.damage = damage
		attack.knockback_vector = knockback
		hurtbox.signal_hit.emit(attack)

		if target_node is EntityBase:
			var entity: EntityBase = target_node as EntityBase
			entity.apply_impulse(knockback, 7.5)


func _compute_damage(dist: float) -> int:
	if dist <= point_blank_radius:
		return max_damage
	var denom: float = maxf(1.0, blast_radius - point_blank_radius)
	var t: float = clampf((dist - point_blank_radius) / denom, 0.0, 1.0)
	return maxi(min_damage, int(roundf(lerpf(float(max_damage), float(min_damage), t))))


func _resolve_hurtbox(node: Node) -> HurtboxComponent:
	if node is HurtboxComponent:
		return node as HurtboxComponent
	var direct: Node = node.get_node_or_null("HurtboxComponent")
	if direct is HurtboxComponent:
		return direct as HurtboxComponent
	for child: Node in node.get_children():
		if child is HurtboxComponent:
			return child as HurtboxComponent
	return null


func _is_valid_blast_target(target_node: Node) -> bool:
	if target_node.is_in_group("enemies"):
		if target_node is EntityBase and (target_node as EntityBase).is_dead:
			return false
		return true
	if target_node is CollisionObject2D:
		var col_obj: CollisionObject2D = target_node as CollisionObject2D
		if col_obj.get_collision_layer_value(4):
			return true
	return false


func _spawn_scorch_decal() -> void:
	if scorch_decal_scene == null:
		return
	var decal: Node = scorch_decal_scene.instantiate()
	Main.spawn_node(decal, global_position, 1)


func _spawn_explosion_vfx() -> void:
	if vfx_scene == null:
		return
	var vfx: Node = vfx_scene.instantiate()
	Main.spawn_node(vfx, global_position, 3)
