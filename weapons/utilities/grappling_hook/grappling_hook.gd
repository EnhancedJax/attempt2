class_name GrapplingHookUtility extends UtilityBase

const HookProjectileType = preload("res://weapons/utilities/grappling_hook/hook_projectile.gd")

@export_group("Grappling Hook")
@export var hook_projectile_scene: PackedScene
@export var sound_bank_label: String = "grappling_hook"
@export var reel_sfx_interval: float = 0.16

var _active_hook: HookProjectileType = null
var _is_wall_pulling: bool = false
var _reel_sfx_timer: float = 0.0
var _bound_grapple_state: PlayerGrappleSlide = null


func _ready() -> void:
	utility_name = "Grappling Hook"
	max_charges = 5
	refill_time = 10.0
	use_cooldown = 0.0
	aim_mode = UtilityBase.AimMode.DIRECTION
	super._ready()


func setup(player: Player) -> void:
	_unbind_grapple_slide_signal()
	super.setup(player)
	if owner_player != null and owner_player.grapple_slide_state != null:
		_bound_grapple_state = owner_player.grapple_slide_state
		if not _bound_grapple_state.signal_grapple_slide_ended.is_connected(_on_grapple_slide_ended):
			_bound_grapple_state.signal_grapple_slide_ended.connect(_on_grapple_slide_ended)


func _process(delta: float) -> void:
	super._process(delta)

	if is_secondary_active:
		if owner_player == null or owner_player.is_dead or not is_instance_valid(_active_hook):
			cancel_active()
			return
		_reel_sfx_timer -= delta
		if _reel_sfx_timer <= 0.0:
			_reel_sfx_timer = reel_sfx_interval
			_play_sfx("reel", owner_player.global_position, randf_range(0.95, 1.12), -3.0)


func can_use() -> bool:
	if is_instance_valid(_active_hook):
		return false
	return super.can_use()


func on_aim_released(aim_vector: Vector2) -> void:
	super.on_aim_released(aim_vector)
	if not can_use():
		return
	if aim_vector.length() < min_aim_deadzone:
		return
	if hook_projectile_scene == null:
		push_error("GrapplingHookUtility missing hook_projectile_scene.")
		return

	consume_charge()

	var launch_dir: Vector2 = aim_vector.normalized()
	var spawn_pos: Vector2 = owner_player.global_position
	var proj_node: Node = hook_projectile_scene.instantiate()
	var hook: HookProjectileType = proj_node as HookProjectileType
	if hook == null:
		proj_node.queue_free()
		push_error("GrapplingHookUtility hook_projectile_scene root must extend HookProjectile.")
		return

	_active_hook = hook
	_is_wall_pulling = false
	hook.signal_latched_wall.connect(_on_hook_latched_wall)
	hook.signal_latched_enemy.connect(_on_hook_latched_enemy)
	hook.signal_detached.connect(_on_hook_detached)
	hook.signal_finished.connect(_on_hook_finished)

	Main.spawn_node(hook, spawn_pos, 3)
	hook.launch(owner_player, launch_dir)
	_play_sfx("launch", spawn_pos, randf_range(0.94, 1.08), 0.5)


func on_secondary_pressed() -> void:
	if not is_secondary_active:
		return

	var sfx_pos: Vector2 = owner_player.global_position if owner_player != null else global_position
	_play_sfx("detach", sfx_pos, randf_range(0.95, 1.08), 0.0)

	if _is_wall_pulling and owner_player != null and owner_player.grapple_slide_state != null:
		_is_wall_pulling = false
		owner_player.grapple_slide_state.stop_pull(true)

	if is_instance_valid(_active_hook):
		_disconnect_and_detach_hook(true)

	set_secondary_mode(false, "")


func cancel_active() -> void:
	_is_wall_pulling = false
	_reel_sfx_timer = 0.0

	if owner_player != null and owner_player.grapple_slide_state != null:
		owner_player.grapple_slide_state.stop_pull(false)

	if is_instance_valid(_active_hook):
		_disconnect_and_detach_hook(false)

	super.cancel_active()


func on_unequip() -> void:
	cancel_active()
	_unbind_grapple_slide_signal()


func _on_hook_latched_wall(latch_pos: Vector2) -> void:
	_play_sfx("latch_wall", latch_pos, randf_range(0.92, 1.1), 1.0)
	_is_wall_pulling = true
	_reel_sfx_timer = 0.06
	set_secondary_mode(true, "DETACH")
	if owner_player != null and owner_player.grapple_slide_state != null:
		owner_player.grapple_slide_state.start_pull(latch_pos)


func _on_hook_latched_enemy(enemy: EntityBase) -> void:
	var hit_pos: Vector2 = enemy.global_position if is_instance_valid(enemy) else global_position
	_play_sfx("latch_enemy", hit_pos, randf_range(0.92, 1.1), 1.0)
	_is_wall_pulling = false
	_reel_sfx_timer = 0.06
	set_secondary_mode(true, "DETACH")


func _on_grapple_slide_ended() -> void:
	if not _is_wall_pulling:
		return
	_is_wall_pulling = false

	if is_instance_valid(_active_hook):
		_disconnect_and_detach_hook(false)

	set_secondary_mode(false, "")
	if owner_player != null:
		_play_sfx("detach", owner_player.global_position, randf_range(0.95, 1.08), -2.0)


func _on_hook_detached(was_manual: bool) -> void:
	if was_manual:
		return
	if _is_wall_pulling and owner_player != null and owner_player.grapple_slide_state != null:
		_is_wall_pulling = false
		owner_player.grapple_slide_state.stop_pull(false)
	set_secondary_mode(false, "")
	if owner_player != null:
		_play_sfx("detach", owner_player.global_position, randf_range(0.95, 1.08), -2.0)


func _on_hook_finished() -> void:
	_active_hook = null
	if not _is_wall_pulling:
		set_secondary_mode(false, "")


func _disconnect_and_detach_hook(was_manual: bool) -> void:
	var hook_to_free: HookProjectileType = _active_hook
	_active_hook = null
	if not is_instance_valid(hook_to_free):
		return
	if hook_to_free.signal_latched_wall.is_connected(_on_hook_latched_wall):
		hook_to_free.signal_latched_wall.disconnect(_on_hook_latched_wall)
	if hook_to_free.signal_latched_enemy.is_connected(_on_hook_latched_enemy):
		hook_to_free.signal_latched_enemy.disconnect(_on_hook_latched_enemy)
	if hook_to_free.signal_detached.is_connected(_on_hook_detached):
		hook_to_free.signal_detached.disconnect(_on_hook_detached)
	if hook_to_free.signal_finished.is_connected(_on_hook_finished):
		hook_to_free.signal_finished.disconnect(_on_hook_finished)
	hook_to_free.detach(was_manual)


func _unbind_grapple_slide_signal() -> void:
	if is_instance_valid(_bound_grapple_state):
		if _bound_grapple_state.signal_grapple_slide_ended.is_connected(_on_grapple_slide_ended):
			_bound_grapple_state.signal_grapple_slide_ended.disconnect(_on_grapple_slide_ended)
	_bound_grapple_state = null


func _play_sfx(event_name: String, world_pos: Vector2, pitch: float = 1.0, volume_db: float = 0.0) -> void:
	SoundManager.play_at_position_varied(sound_bank_label, event_name, world_pos, pitch, volume_db)
