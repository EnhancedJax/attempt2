class_name TridentUtility extends UtilityBase

@export_group("Trident Settings")
@export var projectile_scene: PackedScene
@export var throw_spawn_offset: float = 12.0
@export_group("Aim Assist")
## Half-angle in degrees of the subtle launch aim-assist cone.
@export var aim_assist_cone_deg: float = 14.0
## Maximum range in pixels for trident launch aim-assist.
@export var aim_assist_range: float = 320.0
## Blend factor toward the best target inside the cone (0 = off, 1 = full snap).
@export var aim_assist_strength: float = 0.72

var _active_projectile: TridentProjectile = null


func _ready() -> void:
	utility_name = "Trident"
	max_charges = 1
	refill_time = 0.0
	use_cooldown = 1.0
	aim_mode = AimMode.DIRECTION
	super._ready()


func on_aim_released(aim_vector: Vector2) -> void:
	super.on_aim_released(aim_vector)
	if not can_use():
		return
	if aim_vector.length() < min_aim_deadzone:
		return
	if projectile_scene == null:
		push_error("TridentUtility missing projectile_scene")
		return

	var base_dir: Vector2 = aim_vector.normalized()
	var throw_dir: Vector2 = _apply_aim_assist(owner_player.global_position, base_dir)
	var spawn_pos: Vector2 = owner_player.global_position + throw_dir * throw_spawn_offset

	# Start 10s cooldown while keeping charges = 1 (cooldown-based utility).
	charges = max_charges
	cooldown_timer = use_cooldown
	signal_cooldown_changed.emit(cooldown_timer, use_cooldown)
	_emit_charges()

	var proj_node: Node = projectile_scene.instantiate()
	if not (proj_node is TridentProjectile):
		proj_node.queue_free()
		push_error("TridentUtility projectile_scene root is not TridentProjectile")
		return

	var trident_proj: TridentProjectile = proj_node as TridentProjectile
	_active_projectile = trident_proj
	trident_proj.signal_returned.connect(_on_projectile_returned)
	trident_proj.tree_exiting.connect(_on_projectile_tree_exiting)

	Main.spawn_node(trident_proj, spawn_pos, 3)
	trident_proj.launch(spawn_pos, throw_dir, owner_player)

	SoundManager.play_at_position_varied("trident", "throw", spawn_pos, randf_range(0.92, 1.1), 1.0)
	if Main.camera != null:
		Main.camera.apply_shake(3.0)

	set_secondary_mode(true, "RECALL")


func on_secondary_pressed() -> void:
	if _active_projectile != null and is_instance_valid(_active_projectile):
		_active_projectile.recall()
	else:
		_active_projectile = null
		set_secondary_mode(false, "")


func cancel_active() -> void:
	super.cancel_active()
	if _active_projectile != null and is_instance_valid(_active_projectile):
		if _active_projectile.signal_returned.is_connected(_on_projectile_returned):
			_active_projectile.signal_returned.disconnect(_on_projectile_returned)
		if _active_projectile.tree_exiting.is_connected(_on_projectile_tree_exiting):
			_active_projectile.tree_exiting.disconnect(_on_projectile_tree_exiting)
		_active_projectile.queue_free()
	_active_projectile = null


func _on_projectile_returned() -> void:
	_active_projectile = null
	set_secondary_mode(false, "")


func _on_projectile_tree_exiting() -> void:
	_active_projectile = null
	set_secondary_mode(false, "")


func _apply_aim_assist(origin: Vector2, base_dir: Vector2) -> Vector2:
	if aim_assist_strength <= 0.0 or aim_assist_cone_deg <= 0.0:
		return base_dir
	if owner_player == null or not is_inside_tree():
		return base_dir

	var max_cone_rad: float = deg_to_rad(aim_assist_cone_deg)
	var space_state: PhysicsDirectSpaceState2D = owner_player.get_world_2d().direct_space_state
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	var best_dir: Vector2 = base_dir
	var best_score: float = INF
	var found_target: bool = false

	for node: Node in enemies:
		if not is_instance_valid(node) or not (node is EntityBase):
			continue
		var enemy: EntityBase = node as EntityBase
		if enemy.is_ally or enemy.is_dead:
			continue
		var to_enemy: Vector2 = enemy.global_position - origin
		var dist: float = to_enemy.length()
		if dist < 8.0 or dist > aim_assist_range:
			continue
		var dir_to_enemy: Vector2 = to_enemy / dist
		var angle_err: float = absf(base_dir.angle_to(dir_to_enemy))
		if angle_err > max_cone_rad:
			continue

		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(origin, enemy.global_position, 1)
		query.exclude = [owner_player.get_rid(), enemy.get_rid()]
		if not space_state.intersect_ray(query).is_empty():
			continue

		var score: float = (angle_err / max_cone_rad) + (dist / maxf(1.0, aim_assist_range)) * 0.25
		if score < best_score:
			best_score = score
			best_dir = dir_to_enemy
			found_target = true

	if not found_target:
		return base_dir

	var signed_delta: float = base_dir.angle_to(best_dir)
	return base_dir.rotated(signed_delta * clampf(aim_assist_strength, 0.0, 1.0)).normalized()
