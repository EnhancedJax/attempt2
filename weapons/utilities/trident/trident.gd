class_name TridentUtility extends UtilityBase

@export_group("Trident Settings")
@export var projectile_scene: PackedScene
@export var throw_spawn_offset: float = 12.0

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

	var throw_dir: Vector2 = aim_vector.normalized()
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
