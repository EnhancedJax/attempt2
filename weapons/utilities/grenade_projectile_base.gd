class_name GrenadeProjectileBase extends Node2D

@export_group("Projectile Visuals")
@export var visual_root: Node2D
@export var shadow_node: Node2D
@export var post_land_fuse: float = 0.14
@export var spin_speed: float = 12.0
@export var wall_collision_mask: int = 1

var owner_player: Player = null
var _velocity_xy: Vector2 = Vector2.ZERO
var _flight_duration: float = 0.4
var _elapsed: float = 0.0
var _arc_height: float = 28.0
var _has_landed: bool = false
var _fuse_timer: float = 0.0
var _has_detonated: bool = false


func launch(start_pos: Vector2, target_pos: Vector2, flight_time: float, arc_height: float, player: Player) -> void:
	global_position = start_pos
	owner_player = player
	_flight_duration = maxf(0.08, flight_time)
	_arc_height = arc_height
	_velocity_xy = (target_pos - start_pos) / _flight_duration
	_elapsed = 0.0
	_has_landed = false
	_fuse_timer = post_land_fuse
	_has_detonated = false


func _physics_process(delta: float) -> void:
	if _has_detonated:
		return

	if not _has_landed:
		_elapsed += delta
		var step: Vector2 = _velocity_xy * delta
		_move_with_wall_bounce(step)

		var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
		var height: float = 4.0 * _arc_height * t * (1.0 - t)
		if visual_root != null:
			visual_root.position = Vector2(0.0, -height)
			visual_root.rotation += spin_speed * delta
		if shadow_node != null:
			var shadow_scale: float = lerpf(1.0, 0.55, height / maxf(1.0, _arc_height))
			shadow_node.scale = Vector2(shadow_scale, shadow_scale)

		if t >= 1.0:
			_has_landed = true
			if visual_root != null:
				visual_root.position = Vector2.ZERO
			if shadow_node != null:
				shadow_node.scale = Vector2.ONE
			_on_landed()
			if _fuse_timer <= 0.0:
				_trigger_detonate()
	else:
		_fuse_timer -= delta
		if _fuse_timer <= 0.0:
			_trigger_detonate()


func _move_with_wall_bounce(step: Vector2) -> void:
	if step.length_squared() <= 0.0001:
		return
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
		global_position = hit_pos + hit_normal * 2.0
		_velocity_xy = _velocity_xy.bounce(hit_normal) * 0.45
	else:
		global_position += step


func _trigger_detonate() -> void:
	if _has_detonated:
		return
	_has_detonated = true
	_on_detonate()


func _on_landed() -> void:
	pass


func _on_detonate() -> void:
	queue_free()
