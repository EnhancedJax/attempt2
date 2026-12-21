class_name TridentProjectile extends Node2D

enum FlightState {
	FLYING,
	EMBEDDED,
	RECALLING
}

signal signal_returned()
signal signal_embedded(hit_position: Vector2)
signal signal_pierced(target: Node, hit_position: Vector2)

@export_group("Combat")
@export var damage: int = 10
@export var knockback_magnitude: float = 320.0
@export var throw_speed: float = 460.0
@export var recall_speed: float = 560.0
@export var max_range: float = 320.0
@export var catch_radius: float = 18.0
@export var wall_collision_mask: int = 1
@export_group("Aim Assist")
## Subtle mid-flight homing cone half-angle in degrees.
@export var homing_cone_deg: float = 9.0
## Maximum range in pixels for subtle mid-flight steering.
@export var homing_range: float = 128.0
## Maximum steering angular speed in radians per second.
@export var homing_turn_rate: float = 1.65

@export_group("Visuals")
@export var sprite: Sprite2D
@export var wake_trail: Line2D
@export var hit_area: Area2D
@export var sparks_scene: PackedScene
@export var max_trail_points: int = 16
@export var trail_sample_interval: float = 0.014

var owner_player: Player = null

var _state: FlightState = FlightState.FLYING
var _direction: Vector2 = Vector2.RIGHT
var _distance_traveled: float = 0.0
var _hit_targets: Array[Node] = []
var _trail_points: Array[Vector2] = []
var _trail_timer: float = 0.0
var _embed_time: float = 0.0
var _has_returned: bool = false


func _ready() -> void:
	if wake_trail != null:
		wake_trail.top_level = true
		wake_trail.global_position = Vector2.ZERO
		wake_trail.global_rotation = 0.0
		wake_trail.clear_points()
	if hit_area != null:
		hit_area.body_entered.connect(_on_hit_area_body_entered)


func launch(start_pos: Vector2, direction: Vector2, player: Player) -> void:
	global_position = start_pos
	owner_player = player
	_direction = direction.normalized()
	if _direction.length_squared() <= 0.0001:
		_direction = Vector2.RIGHT
	rotation = _direction.angle()
	_state = FlightState.FLYING
	_distance_traveled = 0.0
	_embed_time = 0.0
	_has_returned = false
	_hit_targets.clear()
	_trail_points.clear()
	_trail_points.append(global_position)
	_sync_wake_trail()
	queue_redraw()
	_check_overlapping_targets(_direction)


func recall() -> void:
	if _has_returned or _state == FlightState.RECALLING:
		return
	_state = FlightState.RECALLING
	_hit_targets.clear()
	if sprite != null:
		sprite.rotation = 0.0
		sprite.modulate = Color(1.25, 1.45, 1.45, 1.0)
	_trail_points.clear()
	_trail_points.append(global_position)
	_sync_wake_trail()
	queue_redraw()
	SoundManager.play_at_position_varied("trident", "recall", global_position, randf_range(0.95, 1.08), 1.0)
	var to_player_dir: Vector2 = _direction
	if owner_player != null and is_instance_valid(owner_player):
		var delta_vec: Vector2 = owner_player.global_position - global_position
		if delta_vec.length_squared() > 0.0001:
			to_player_dir = delta_vec.normalized()
	_check_overlapping_targets(to_player_dir)


func _physics_process(delta: float) -> void:
	if _has_returned:
		return

	match _state:
		FlightState.FLYING:
			_step_flying(delta)
		FlightState.EMBEDDED:
			_step_embedded(delta)
		FlightState.RECALLING:
			_step_recalling(delta)


func _step_flying(delta: float) -> void:
	_apply_subtle_flight_homing(delta)
	var step_distance: float = throw_speed * delta
	var step: Vector2 = _direction * step_distance

	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + step,
		wall_collision_mask
	)
	var hit: Variant = space_state.intersect_ray(query)
	if not hit.is_empty():
		var hit_pos: Vector2 = hit["position"] as Vector2
		var hit_normal: Vector2 = hit["normal"] as Vector2
		global_position = hit_pos + _direction * 3.0
		_check_overlapping_targets(_direction)
		_enter_embedded(hit_pos, hit_normal)
		return

	global_position += step
	_distance_traveled += step_distance
	_check_overlapping_targets(_direction)
	_update_wake_trail(delta)

	if _distance_traveled >= max_range:
		_enter_embedded(global_position, -_direction)


func _apply_subtle_flight_homing(delta: float) -> void:
	if homing_turn_rate <= 0.0 or homing_cone_deg <= 0.0:
		return
	if not is_inside_tree():
		return

	var max_cone_rad: float = deg_to_rad(homing_cone_deg)
	var space_state: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	var best_dir: Vector2 = _direction
	var best_score: float = INF
	var has_candidate: bool = false

	for node: Node in enemies:
		if not is_instance_valid(node) or not (node is EntityBase):
			continue
		var enemy: EntityBase = node as EntityBase
		if enemy.is_ally or enemy.is_dead or _hit_targets.has(enemy):
			continue
		var to_enemy: Vector2 = enemy.global_position - global_position
		var dist: float = to_enemy.length()
		if dist < 6.0 or dist > homing_range:
			continue
		var dir_to_enemy: Vector2 = to_enemy / dist
		var angle_err: float = absf(_direction.angle_to(dir_to_enemy))
		if angle_err > max_cone_rad:
			continue

		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(global_position, enemy.global_position, wall_collision_mask)
		query.exclude = [enemy.get_rid()]
		if not space_state.intersect_ray(query).is_empty():
			continue

		var score: float = (angle_err / max_cone_rad) + (dist / maxf(1.0, homing_range)) * 0.35
		if score < best_score:
			best_score = score
			best_dir = dir_to_enemy
			has_candidate = true

	if not has_candidate:
		return

	var max_turn: float = homing_turn_rate * delta
	var signed_angle: float = clampf(_direction.angle_to(best_dir), -max_turn, max_turn)
	_direction = _direction.rotated(signed_angle).normalized()
	rotation = _direction.angle()


func _step_embedded(delta: float) -> void:
	_embed_time += delta
	if sprite != null:
		var wobble: float = sin(_embed_time * 54.0) * 0.13 * exp(-_embed_time * 14.0)
		sprite.rotation = wobble
		var pulse: float = 0.5 + 0.5 * sin(_embed_time * 6.5)
		sprite.modulate = Color(1.0 + pulse * 0.22, 1.0 + pulse * 0.34, 1.0 + pulse * 0.34, 1.0)
	_decay_wake_trail(delta)
	queue_redraw()


func _step_recalling(delta: float) -> void:
	if owner_player == null or not is_instance_valid(owner_player) or owner_player.is_dead:
		_finish_return(false)
		return

	var to_player: Vector2 = owner_player.global_position - global_position
	var dist: float = to_player.length()
	if dist <= catch_radius:
		_finish_return(true)
		return

	var move_dir: Vector2 = to_player / dist
	var step_len: float = minf(recall_speed * delta, dist)
	global_position += move_dir * step_len
	rotation = move_dir.angle()
	_check_overlapping_targets(move_dir)
	_update_wake_trail(delta)

	if (owner_player.global_position - global_position).length() <= catch_radius:
		_finish_return(true)


func _enter_embedded(impact_pos: Vector2, impact_normal: Vector2) -> void:
	_state = FlightState.EMBEDDED
	_embed_time = 0.0
	_spawn_spark_burst(impact_pos, impact_normal, true)
	SoundManager.play_at_position_varied("trident", "embed", impact_pos, randf_range(0.92, 1.08), 1.0)
	signal_embedded.emit(impact_pos)
	queue_redraw()


func _finish_return(with_catch_feedback: bool) -> void:
	if _has_returned:
		return
	_has_returned = true
	if with_catch_feedback and owner_player != null and is_instance_valid(owner_player):
		_spawn_spark_burst(owner_player.global_position, -_direction, false)
		if Main.camera != null:
			Main.camera.apply_shake(2.5)
	signal_returned.emit()
	queue_free()


func _on_hit_area_body_entered(body: Node2D) -> void:
	if _has_returned or _state == FlightState.EMBEDDED:
		return
	var hit_dir: Vector2 = _direction
	if _state == FlightState.RECALLING and owner_player != null and is_instance_valid(owner_player):
		var to_player: Vector2 = owner_player.global_position - global_position
		if to_player.length_squared() > 0.0001:
			hit_dir = to_player.normalized()
	_try_pierce_target(body, hit_dir)


func _check_overlapping_targets(hit_dir: Vector2) -> void:
	if hit_area == null or _has_returned or _state == FlightState.EMBEDDED:
		return
	var bodies: Array[Node2D] = hit_area.get_overlapping_bodies()
	for body: Node2D in bodies:
		_try_pierce_target(body, hit_dir)
	_check_overlapping_enemy_hurtboxes(hit_dir)


func _check_overlapping_enemy_hurtboxes(hit_dir: Vector2) -> void:
	if not is_inside_tree() or hit_area == null:
		return
	var hit_col: CollisionShape2D = _find_collision_shape(hit_area)
	if hit_col == null or hit_col.shape == null:
		return
	var hit_xform: Transform2D = hit_col.global_transform
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for node: Node in enemies:
		if not is_instance_valid(node) or _hit_targets.has(node):
			continue
		if node is EntityBase:
			var entity: EntityBase = node as EntityBase
			if entity.is_ally or entity.is_dead:
				continue
		var hurtbox: HurtboxComponent = _find_hurtbox(node)
		if hurtbox == null:
			continue
		var hurtbox_col: CollisionShape2D = _find_collision_shape(hurtbox)
		if hurtbox_col == null or hurtbox_col.disabled or hurtbox_col.shape == null:
			continue
		if hit_col.shape.collide(hit_xform, hurtbox_col.shape, hurtbox_col.global_transform):
			_try_pierce_target(node, hit_dir)


func _find_collision_shape(parent: Node) -> CollisionShape2D:
	for child: Node in parent.get_children():
		if child is CollisionShape2D:
			return child as CollisionShape2D
	return null


func _try_pierce_target(target: Node, hit_dir: Vector2) -> void:
	if target == null or not is_instance_valid(target):
		return
	if target == owner_player:
		return
	if _hit_targets.has(target):
		return
	if target is EntityBase:
		var entity: EntityBase = target as EntityBase
		if entity.is_ally or entity.is_dead:
			return

	var hurtbox: HurtboxComponent = _find_hurtbox(target)
	if hurtbox == null:
		return

	_hit_targets.append(target)

	var attack: AttackBase = AttackBase.new()
	attack.damage = damage
	attack.knockback_vector = Vector2.ZERO if target is BossBase else hit_dir * 60.0
	hurtbox.signal_hit.emit(attack)

	if target is EntityBase and not (target is BossBase):
		var entity_target: EntityBase = target as EntityBase
		if not entity_target.is_invincible:
			entity_target.apply_impulse(hit_dir * knockback_magnitude, 10.0)

	var hit_pos: Vector2 = global_position
	if target is Node2D:
		hit_pos = (target as Node2D).global_position

	_spawn_spark_burst(hit_pos, hit_dir, false)
	SoundManager.play_at_position_varied("trident", "pierce", hit_pos, randf_range(0.92, 1.12), 1.0)
	if Main.camera != null:
		Main.camera.apply_shake(4.0)
	signal_pierced.emit(target, hit_pos)


func _find_hurtbox(target: Node) -> HurtboxComponent:
	var direct: Node = target.get_node_or_null("HurtboxComponent")
	if direct is HurtboxComponent:
		return direct as HurtboxComponent
	for child: Node in target.get_children():
		if child is HurtboxComponent:
			return child as HurtboxComponent
	return null


func _spawn_spark_burst(pos: Vector2, burst_dir: Vector2, is_wall_impact: bool) -> void:
	if sparks_scene == null:
		return
	var spark_node: Node = sparks_scene.instantiate()
	if spark_node is TridentSparks:
		(spark_node as TridentSparks).configure_burst(burst_dir, is_wall_impact)
	Main.spawn_node(spark_node, pos, 3)


func _update_wake_trail(delta: float) -> void:
	if wake_trail == null:
		return
	_trail_timer += delta
	if _trail_timer >= trail_sample_interval or _trail_points.is_empty():
		_trail_timer = 0.0
		_trail_points.append(global_position)
		while _trail_points.size() > max_trail_points:
			_trail_points.remove_at(0)
	else:
		_trail_points[_trail_points.size() - 1] = global_position
	_sync_wake_trail()


func _decay_wake_trail(delta: float) -> void:
	if wake_trail == null or _trail_points.is_empty():
		return
	_trail_timer += delta
	if _trail_timer >= 0.018:
		_trail_timer = 0.0
		_trail_points.remove_at(0)
		_sync_wake_trail()


func _sync_wake_trail() -> void:
	if wake_trail == null:
		return
	var packed: PackedVector2Array = PackedVector2Array()
	for pt: Vector2 in _trail_points:
		packed.append(pt)
	wake_trail.points = packed


func _draw() -> void:
	if _state != FlightState.EMBEDDED:
		return
	var pulse: float = 0.5 + 0.5 * sin(_embed_time * 5.2)
	var outer_radius: float = lerpf(8.5, 13.5, pulse)
	var inner_radius: float = lerpf(4.5, 6.5, 1.0 - pulse)
	var aqua_ring: Color = Color(0.32, 0.95, 0.98, lerpf(0.65, 0.22, pulse))
	var gold_ring: Color = Color(0.98, 0.82, 0.30, lerpf(0.30, 0.72, pulse))
	var glow_fill: Color = Color(0.28, 0.92, 0.96, 0.14 + 0.10 * pulse)

	draw_circle(Vector2.ZERO, inner_radius + 2.0, glow_fill)
	draw_arc(Vector2.ZERO, outer_radius, 0.0, TAU, 24, aqua_ring, 1.4, true)
	draw_arc(Vector2.ZERO, inner_radius, 0.0, TAU, 20, gold_ring, 1.2, true)
