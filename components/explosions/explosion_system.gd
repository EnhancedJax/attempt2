class_name ExplosionSystem extends RefCounted

const DEFAULT_VFX_PATH: String = "res://weapons/utilities/grenade/grenade_vfx.tscn"
const DEFAULT_SCORCH_PATH: String = "res://weapons/utilities/grenade/scorch_decal.tscn"


static func detonate(
	origin_node: Node2D,
	world_pos: Vector2,
	config: ExplosionConfig,
	owner_to_ignore: Node = null,
	fallback_dir: Vector2 = Vector2.RIGHT
) -> void:
	if origin_node == null or not is_instance_valid(origin_node) or not origin_node.is_inside_tree():
		return
	if config == null:
		return

	_apply_blast_damage(origin_node, world_pos, config, owner_to_ignore, fallback_dir)
	_spawn_scorch_decal(world_pos, config)
	_spawn_explosion_vfx(world_pos, config)
	_play_audio_and_juice(world_pos, config)


static func _apply_blast_damage(
	origin_node: Node2D,
	world_pos: Vector2,
	config: ExplosionConfig,
	owner_to_ignore: Node,
	fallback_dir: Vector2
) -> void:
	var space_state: PhysicsDirectSpaceState2D = origin_node.get_world_2d().direct_space_state
	var shape: CircleShape2D = CircleShape2D.new()
	shape.radius = config.blast_radius

	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, world_pos)
	query.collision_mask = 4 | 8
	query.collide_with_bodies = true
	query.collide_with_areas = true

	var results: Variant = space_state.intersect_shape(query, 64)
	var hit_targets: Array[Node] = []

	for result: Variant in results:
		var collider_obj: Object = result.get("collider")
		if not (collider_obj is Node):
			continue
		var hurtbox: HurtboxComponent = _resolve_hurtbox(collider_obj as Node)
		if hurtbox == null:
			continue

		var target_node: Node = hurtbox.get_parent()
		if target_node == null or target_node == owner_to_ignore:
			continue
		if hit_targets.has(target_node):
			continue
		if not _is_valid_blast_target(target_node):
			continue

		hit_targets.append(target_node)

		var target_pos: Vector2 = world_pos
		if target_node is Node2D:
			target_pos = (target_node as Node2D).global_position

		var delta_vec: Vector2 = target_pos - world_pos
		var dist: float = delta_vec.length()
		var damage: int = _compute_damage(dist, config)
		var dir: Vector2 = delta_vec.normalized() if dist > 0.001 else fallback_dir
		var kb_scale: float = lerpf(1.0, 0.45, clampf(dist / maxf(1.0, config.blast_radius), 0.0, 1.0))
		var knockback: Vector2 = dir * config.knockback_strength * kb_scale

		var attack: AttackBase = AttackBase.new()
		attack.damage = damage
		attack.knockback_vector = knockback
		var source_label: String = origin_node.name if origin_node != null else "Explosion"
		if owner_to_ignore is EntityBase:
			source_label = (owner_to_ignore as EntityBase).get_display_name()
		attack.death_cause = DeathCause.create(source_label, "Explosion", DeathCause.Category.EXPLOSION)
		hurtbox.signal_hit.emit(attack)

		if target_node is EntityBase:
			var entity: EntityBase = target_node as EntityBase
			entity.apply_impulse(knockback, config.knockback_damping)


static func _compute_damage(dist: float, config: ExplosionConfig) -> int:
	if dist <= config.point_blank_radius or config.min_damage >= config.max_damage:
		return config.max_damage
	var denom: float = maxf(1.0, config.blast_radius - config.point_blank_radius)
	var t: float = clampf((dist - config.point_blank_radius) / denom, 0.0, 1.0)
	return maxi(config.min_damage, int(roundf(lerpf(float(config.max_damage), float(config.min_damage), t))))


static func _resolve_hurtbox(node: Node) -> HurtboxComponent:
	if node is HurtboxComponent:
		return node as HurtboxComponent
	var direct: Node = node.get_node_or_null("HurtboxComponent")
	if direct is HurtboxComponent:
		return direct as HurtboxComponent
	for child: Node in node.get_children():
		if child is HurtboxComponent:
			return child as HurtboxComponent
	return null


static func _is_valid_blast_target(target_node: Node) -> bool:
	if target_node.is_in_group("enemies"):
		if target_node is EntityBase and (target_node as EntityBase).is_dead:
			return false
		return true
	if target_node is CollisionObject2D:
		var col_obj: CollisionObject2D = target_node as CollisionObject2D
		if col_obj.get_collision_layer_value(4):
			return true
	return false


static func _spawn_scorch_decal(world_pos: Vector2, config: ExplosionConfig) -> void:
	var scene: PackedScene = config.scorch_decal_scene
	if scene == null:
		scene = load(DEFAULT_SCORCH_PATH) as PackedScene
	if scene == null:
		return
	var decal: Node = scene.instantiate()
	if decal is GrenadeScorchDecal:
		(decal as GrenadeScorchDecal).configure(config.scorch_scale, config.darken_radius, config.darken_strength)
	Main.spawn_node(decal, world_pos, 1)


static func _spawn_explosion_vfx(world_pos: Vector2, config: ExplosionConfig) -> void:
	var scene: PackedScene = config.vfx_scene
	if scene == null:
		scene = load(DEFAULT_VFX_PATH) as PackedScene
	if scene == null:
		return
	var vfx: Node = scene.instantiate()
	if vfx is GrenadeExplosionVfx:
		(vfx as GrenadeExplosionVfx).configure(config.blast_radius)
	Main.spawn_node(vfx, world_pos, 3)


static func _play_audio_and_juice(world_pos: Vector2, config: ExplosionConfig) -> void:
	if not config.sound_bank.is_empty():
		if not config.sound_event.is_empty():
			SoundManager.play_at_position_varied(config.sound_bank, config.sound_event, world_pos, randf_range(0.92, 1.08), 0.0)
		if not config.secondary_sound_event.is_empty():
			SoundManager.play_at_position_varied(config.sound_bank, config.secondary_sound_event, world_pos, randf_range(0.88, 1.12), config.secondary_sound_volume_db)

	if Main.camera != null and config.camera_shake_strength > 0.0:
		Main.camera.apply_shake(config.camera_shake_strength)
	if config.impact_frame_duration > 0.0:
		Main.impact_frame(config.impact_frame_duration)
