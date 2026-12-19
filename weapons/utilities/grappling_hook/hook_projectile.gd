class_name HookProjectile extends Node2D

enum HookState {
	FLYING,
	LATCHED_WALL,
	LATCHED_ENEMY,
	RETRACTING,
	FINISHED
}

signal signal_latched_wall(latch_pos: Vector2)
signal signal_latched_enemy(enemy: EntityBase)
signal signal_detached(was_manual: bool)
signal signal_finished()

@export_group("Hook Settings")
@export var launch_speed: float = 580.0
@export var retract_speed: float = 720.0
@export var max_range: float = 2400.0
@export var enemy_pull_speed: float = 320.0
@export var enemy_arrival_distance: float = 26.0
@export var max_enemy_pull_time: float = 1.6
@export var camera_shake_strength: float = 4.0

@export_group("Nodes")
@export var chain_line: Line2D
@export var hook_sprite: Sprite2D
@export var latch_sparks: CPUParticles2D
@export var wall_raycast: RayCast2D
@export var enemy_shapecast: ShapeCast2D

var _state: HookState = HookState.FINISHED
var _owner_player: Player = null
var _direction: Vector2 = Vector2.RIGHT
var _traveled_distance: float = 0.0
var _latched_enemy: EntityBase = null
var _enemy_pull_timer: float = 0.0
var _flight_time: float = 0.0
var _base_chain_width: float = 4.0


func _ready() -> void:
	if chain_line != null:
		_base_chain_width = chain_line.width
		chain_line.top_level = false
		chain_line.clear_points()


func launch(player: Player, dir: Vector2) -> void:
	_owner_player = player
	_direction = dir.normalized() if dir.length_squared() > 0.0001 else Vector2.RIGHT
	_traveled_distance = 0.0
	_latched_enemy = null
	_enemy_pull_timer = 0.0
	_flight_time = 0.0
	_state = HookState.FLYING

	if hook_sprite != null:
		hook_sprite.rotation = _direction.angle()

	if wall_raycast != null:
		wall_raycast.clear_exceptions()
		if _owner_player != null:
			wall_raycast.add_exception(_owner_player)

	if enemy_shapecast != null:
		enemy_shapecast.clear_exceptions()
		if _owner_player != null:
			enemy_shapecast.add_exception(_owner_player)

	_update_chain_visual()


func detach(was_manual: bool) -> void:
	if _state == HookState.FINISHED:
		return
	var was_latched: bool = _state == HookState.LATCHED_WALL or _state == HookState.LATCHED_ENEMY
	_state = HookState.FINISHED
	_release_enemy_pull()
	if was_latched:
		signal_detached.emit(was_manual)
	signal_finished.emit()
	queue_free()


func _exit_tree() -> void:
	_release_enemy_pull()


func _process(_delta: float) -> void:
	if _state == HookState.FINISHED:
		return
	_update_chain_visual()


func _physics_process(delta: float) -> void:
	if _state == HookState.FINISHED:
		return

	if not is_instance_valid(_owner_player) or _owner_player.is_dead:
		detach(false)
		return

	match _state:
		HookState.FLYING:
			_step_flying(delta)
		HookState.LATCHED_WALL:
			pass
		HookState.LATCHED_ENEMY:
			_step_latched_enemy(delta)
		HookState.RETRACTING:
			_step_retracting(delta)

	_update_chain_visual()


func _step_flying(delta: float) -> void:
	_flight_time += delta
	var remaining_range: float = maxf(0.0, max_range - _traveled_distance)
	var step_distance: float = minf(launch_speed * delta, remaining_range)
	var step_vec: Vector2 = _direction * step_distance

	var hit_enemy: EntityBase = null
	var enemy_hit_dist: float = INF
	var enemy_hit_normal: Vector2 = -_direction

	if enemy_shapecast != null:
		enemy_shapecast.position = Vector2.ZERO
		enemy_shapecast.target_position = step_vec
		enemy_shapecast.force_shapecast_update()
		if enemy_shapecast.is_colliding():
			var count: int = enemy_shapecast.get_collision_count()
			for idx: int in range(count):
				var collider: Object = enemy_shapecast.get_collider(idx)
				var candidate: EntityBase = _extract_valid_enemy(collider)
				if candidate == null:
					continue
				var col_point: Vector2 = enemy_shapecast.get_collision_point(idx)
				var dist: float = global_position.distance_to(col_point)
				if dist < enemy_hit_dist:
					enemy_hit_dist = dist
					hit_enemy = candidate
					var n: Vector2 = enemy_shapecast.get_collision_normal(idx)
					if n.length_squared() > 0.0001:
						enemy_hit_normal = n

	var has_wall_hit: bool = false
	var wall_hit_pos: Vector2 = Vector2.ZERO
	var wall_hit_normal: Vector2 = -_direction
	var wall_hit_dist: float = INF

	if wall_raycast != null:
		wall_raycast.position = Vector2.ZERO
		wall_raycast.target_position = step_vec
		wall_raycast.force_raycast_update()
		if wall_raycast.is_colliding():
			has_wall_hit = true
			wall_hit_pos = wall_raycast.get_collision_point()
			wall_hit_dist = global_position.distance_to(wall_hit_pos)
			var n: Vector2 = wall_raycast.get_collision_normal()
			if n.length_squared() > 0.0001:
				wall_hit_normal = n

	if hit_enemy != null and (not has_wall_hit or enemy_hit_dist <= wall_hit_dist + 4.0):
		_latch_to_enemy(hit_enemy, enemy_hit_normal)
		return

	if has_wall_hit:
		_latch_to_wall(wall_hit_pos, wall_hit_normal)
		return

	global_position += step_vec
	_traveled_distance += step_distance

	if _traveled_distance >= max_range:
		_state = HookState.RETRACTING


func _step_latched_enemy(delta: float) -> void:
	_enemy_pull_timer += delta
	if not is_instance_valid(_latched_enemy) or _latched_enemy.is_dead:
		detach(false)
		return

	global_position = _latched_enemy.global_position
	var to_player: Vector2 = _owner_player.global_position - _latched_enemy.global_position
	var dist: float = to_player.length()

	if dist > 1.0 and hook_sprite != null:
		hook_sprite.rotation = (-to_player).angle()

	if dist <= enemy_arrival_distance or _enemy_pull_timer >= max_enemy_pull_time:
		detach(false)
		return

	var pull_dir: Vector2 = to_player / dist
	_latched_enemy.set_pull_override(true, pull_dir * enemy_pull_speed)


func _step_retracting(delta: float) -> void:
	var to_player: Vector2 = _owner_player.global_position - global_position
	var dist: float = to_player.length()
	var step_dist: float = retract_speed * delta

	if dist <= maxf(12.0, step_dist):
		_state = HookState.FINISHED
		signal_finished.emit()
		queue_free()
		return

	var move_dir: Vector2 = to_player / dist
	global_position += move_dir * step_dist
	if hook_sprite != null:
		hook_sprite.rotation = (-move_dir).angle()


func _latch_to_wall(latch_pos: Vector2, surface_normal: Vector2) -> void:
	_state = HookState.LATCHED_WALL
	global_position = latch_pos
	if hook_sprite != null:
		hook_sprite.rotation = _direction.angle()
	_emit_latch_sparks(surface_normal)
	_trigger_tension_flash()
	_apply_latch_shake()
	signal_latched_wall.emit(latch_pos)


func _latch_to_enemy(enemy: EntityBase, hit_normal: Vector2) -> void:
	_state = HookState.LATCHED_ENEMY
	_latched_enemy = enemy
	_enemy_pull_timer = 0.0
	global_position = enemy.global_position
	_emit_latch_sparks(hit_normal)
	_trigger_tension_flash()
	_apply_latch_shake()
	signal_latched_enemy.emit(enemy)


func _extract_valid_enemy(collider: Object) -> EntityBase:
	if collider == null:
		return null
	var entity: EntityBase = null
	if collider is EntityBase:
		entity = collider as EntityBase
	elif collider is Node:
		var parent_node: Node = (collider as Node).get_parent()
		if parent_node is EntityBase:
			entity = parent_node as EntityBase
	if entity == null or entity == _owner_player:
		return null
	if not entity.is_in_group("enemies"):
		return null
	if entity.is_dead:
		return null
	return entity


func _release_enemy_pull() -> void:
	if is_instance_valid(_latched_enemy):
		_latched_enemy.set_pull_override(false)
	_latched_enemy = null


func _emit_latch_sparks(surface_normal: Vector2) -> void:
	if latch_sparks == null:
		return
	var spark_dir: Vector2 = surface_normal.normalized() if surface_normal.length_squared() > 0.0001 else -_direction
	latch_sparks.direction = spark_dir
	latch_sparks.restart()
	latch_sparks.emitting = true


func _trigger_tension_flash() -> void:
	if chain_line == null:
		return
	chain_line.modulate = Color(2.2, 2.2, 2.5, 1.0)
	chain_line.width = _base_chain_width + 1.5
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(chain_line, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(chain_line, "width", _base_chain_width, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _apply_latch_shake() -> void:
	if Main.camera != null and camera_shake_strength > 0.0:
		Main.camera.apply_shake(camera_shake_strength)


func _update_chain_visual() -> void:
	if chain_line == null or not is_instance_valid(_owner_player):
		return

	var start_local: Vector2 = to_local(_owner_player.global_position)
	var end_local: Vector2 = Vector2.ZERO

	if _state == HookState.FLYING:
		var delta_vec: Vector2 = end_local - start_local
		var length: float = delta_vec.length()
		if length > 16.0:
			var perp: Vector2 = Vector2(-delta_vec.y, delta_vec.x) / length
			var wave_amp: float = minf(3.0, length * 0.025) * maxf(0.0, 1.0 - _flight_time * 3.5)
			var pts: PackedVector2Array = PackedVector2Array()
			const SEGMENTS: int = 5
			for i: int in range(SEGMENTS + 1):
				var frac: float = float(i) / float(SEGMENTS)
				var base_pt: Vector2 = start_local.lerp(end_local, frac)
				var offset: float = sin(frac * PI) * sin(_flight_time * 36.0 + frac * PI * 2.0) * wave_amp
				pts.append(base_pt + perp * offset)
			chain_line.points = pts
			return

	chain_line.points = PackedVector2Array([start_local, end_local])
