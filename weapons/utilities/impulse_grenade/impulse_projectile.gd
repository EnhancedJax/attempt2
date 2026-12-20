class_name ImpulseGrenadeProjectile extends GrenadeProjectileBase

@export_group("Impulse Blast")
@export var vfx_scene: PackedScene
@export var blast_radius: float = 112.0
@export var max_push_strength: float = 760.0
@export var min_push_strength: float = 420.0
@export var impulse_damping: float = 5.2
@export var phase_duration: float = 0.58
@export var camera_shake_strength: float = 11.0

@export_group("Projectile Polish")
@export var sprite_node: Sprite2D
@export var trail_particles: CPUParticles2D
@export var fuse_ring: Polygon2D

var _throw_direction: Vector2 = Vector2(0.0, -1.0)
var _pulse_time: float = 0.0


func launch(start_pos: Vector2, target_pos: Vector2, flight_time: float, arc_height: float, player: Player) -> void:
	super.launch(start_pos, target_pos, flight_time, arc_height, player)
	var delta_vec: Vector2 = target_pos - start_pos
	if delta_vec.length_squared() > 0.01:
		_throw_direction = delta_vec.normalized()
	else:
		_throw_direction = Vector2(0.0, -1.0)
	if fuse_ring != null:
		fuse_ring.visible = false
	if trail_particles != null:
		trail_particles.emitting = true


func _process(delta: float) -> void:
	_pulse_time += delta
	if sprite_node != null:
		var pulse_speed: float = 26.0 if _has_landed else 12.0
		var glow: float = 1.0 + 0.35 * (0.5 + 0.5 * sin(_pulse_time * pulse_speed))
		sprite_node.modulate = Color(glow, glow * 1.08, glow * 1.18, 1.0)
	if _has_landed and fuse_ring != null:
		var fuse_ratio: float = 1.0 - clampf(_fuse_timer / maxf(0.01, post_land_fuse), 0.0, 1.0)
		var ring_scale: float = lerpf(0.35, 1.0, fuse_ratio)
		fuse_ring.scale = Vector2(ring_scale, ring_scale)
		fuse_ring.modulate.a = lerpf(0.25, 0.72, fuse_ratio)


func _on_landed() -> void:
	if trail_particles != null:
		trail_particles.emitting = false
	if fuse_ring != null:
		fuse_ring.visible = true
		fuse_ring.scale = Vector2(0.35, 0.35)


func _on_detonate() -> void:
	_spawn_vfx()
	SoundManager.play_at_position_varied("impulse_grenade", "blast", global_position, randf_range(0.94, 1.08), 1.0)

	if Main.camera != null:
		Main.camera.apply_shake(camera_shake_strength)

	_apply_blast_to_player()
	_apply_blast_to_enemies()
	queue_free()


func _spawn_vfx() -> void:
	if vfx_scene == null:
		return
	var vfx: Node = vfx_scene.instantiate()
	Main.spawn_node(vfx, global_position, 3)


func _apply_blast_to_player() -> void:
	var player: Player = Main.player
	if player == null or player.is_dead:
		return
	var offset: Vector2 = player.global_position - global_position
	var dist: float = offset.length()
	if dist > blast_radius:
		return

	var dir_away: Vector2 = _resolve_push_direction(offset, dist, player)
	var push_strength: float = _compute_push_strength(dist)
	player.apply_impulse(dir_away * push_strength, impulse_damping)
	player.start_impulse_phase(phase_duration)
	SoundManager.play_at_position_varied("impulse_grenade", "phase", player.global_position, randf_range(0.96, 1.08), 0.0)


func _apply_blast_to_enemies() -> void:
	var enemy_nodes: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for node: Node in enemy_nodes:
		if not (node is EntityBase):
			continue
		var enemy: EntityBase = node as EntityBase
		if enemy.is_dead:
			continue
		var offset: Vector2 = enemy.global_position - global_position
		var dist: float = offset.length()
		if dist > blast_radius:
			continue

		var dir_away: Vector2 = _resolve_push_direction(offset, dist, enemy)
		var push_strength: float = _compute_push_strength(dist)
		enemy.apply_impulse(dir_away * push_strength, impulse_damping)


func _resolve_push_direction(offset: Vector2, dist: float, entity: EntityBase) -> Vector2:
	if dist >= 2.0:
		return offset / dist
	if entity.velocity.length_squared() > 4.0:
		return entity.velocity.normalized()
	if _throw_direction.length_squared() > 0.01:
		return _throw_direction.normalized()
	return Vector2(0.0, -1.0)


func _compute_push_strength(dist: float) -> float:
	var t: float = clampf(dist / maxf(1.0, blast_radius), 0.0, 1.0)
	return lerpf(max_push_strength, min_push_strength, t)
