class_name DualPistols extends WeaponBase

@export_group("Dual Pistol Nodes")
@export var primary_pivot: Node2D
@export var secondary_pivot: Node2D
@export var primary_sprite: AnimatedSprite2D
@export var secondary_sprite: AnimatedSprite2D
@export var secondary_spawner: BulletSpawner
@export var reload_sound_timer: Timer
@export var animation_player: AnimationPlayer

@export_group("Dual Pistol Tuning")
## Alternating fire interval between left and right pistol shots.
@export var fire_interval: float = 0.105
## Camera shake applied per pistol shot.
@export var camera_shake_strength: float = 3.2

var _fire_secondary_next: bool = false
var _fire_cooldown: float = 0.0
var _secondary_target: Node2D = null
var _last_primary_aim: Vector2 = Vector2.RIGHT
var _last_secondary_aim: Vector2 = Vector2.RIGHT


func _ready() -> void:
	mag_count = mag_size
	ensure_ammo_initialized()
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	if reload_sound_timer != null:
		reload_sound_timer.timeout.connect(_on_reload_sound_timeout)
	if primary_sprite != null:
		primary_sprite.play(&"idle")
	if secondary_sprite != null:
		secondary_sprite.play(&"idle")


func _process(delta: float) -> void:
	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)


func get_secondary_aim_target() -> Node2D:
	if not visible:
		return null
	if _secondary_target != null and is_instance_valid(_secondary_target):
		if _secondary_target is EntityBase and (_secondary_target as EntityBase).is_dead:
			return null
		return _secondary_target
	return null


func update_sprite_flip(aim_pos: Vector2) -> void:
	# Keep root neutral so each pistol independently aims at its own target!
	rotation = 0.0
	scale = Vector2.ONE
	_last_primary_aim = aim_pos

	var primary_target: Node2D = Main.player_autoaim_target
	_secondary_target = Main.get_secondary_target_for_aim(aim_pos, primary_target)

	if _secondary_target != null and is_instance_valid(_secondary_target):
		_last_secondary_aim = _secondary_target.global_position
	else:
		_last_secondary_aim = aim_pos

	_aim_pivot(primary_pivot, _last_primary_aim)
	_aim_pivot(secondary_pivot, _last_secondary_aim)


func _aim_pivot(pivot: Node2D, target_pos: Vector2) -> void:
	if pivot == null:
		return
	var dir: Vector2 = target_pos - pivot.global_position
	if dir.length_squared() < 0.01:
		return
	pivot.scale.y = -absf(pivot.scale.y) if target_pos.x < pivot.global_position.x else absf(pivot.scale.y)
	pivot.look_at(target_pos)


func handle_use(_delta: float, _is_just_pressed_fire: bool, is_pressed_fire: bool, auto_firing: bool) -> void:
	ensure_ammo_initialized()
	if not (is_pressed_fire or auto_firing) or _fire_cooldown > 0.0:
		return
	if is_reloading:
		return

	if mag_count > 0 or mag_size == -1:
		handle_attack()
		signal_weapon_did_use.emit(_calculate_kickback_vector())
		can_reload = can_start_reload()
		if mag_count > 0 or mag_size == -1:
			return

	handle_out_of_ammo()
	if can_start_reload():
		handle_reload()


func handle_attack() -> void:
	var use_secondary: bool = _fire_secondary_next
	_fire_secondary_next = not _fire_secondary_next
	_fire_cooldown = fire_interval

	var active_spawner: BulletSpawner = secondary_spawner if use_secondary else bullet_spawner
	var active_sprite: AnimatedSprite2D = secondary_sprite if use_secondary else primary_sprite
	var active_pivot: Node2D = secondary_pivot if use_secondary else primary_pivot

	if active_spawner != null:
		active_spawner.can_shoot = true
		active_spawner.shoot()

	if mag_size != -1:
		mag_count -= 1

	if active_sprite != null:
		active_sprite.play(&"idle")
		active_sprite.play(&"shot")

	if ejects_shells and active_pivot != null:
		var flip_sign: float = -1.0 if active_pivot.scale.y < 0.0 else 1.0
		var port_world: Vector2 = active_pivot.global_position + Vector2(shell_eject_offset.x, shell_eject_offset.y * flip_sign).rotated(active_pivot.global_rotation)
		eject_shell(port_world, true, active_pivot.global_rotation, true)

	var pitch: float = randf_range(0.95, 1.08) if not use_secondary else randf_range(1.06, 1.2)
	SoundManager.play_at_position_varied("dual_pistols", "shot", global_position, pitch, 0.5)
	if Main.camera != null:
		Main.camera.apply_shake(camera_shake_strength)


func _calculate_kickback_vector() -> Vector2:
	var ref_pivot: Node2D = primary_pivot if _fire_secondary_next else secondary_pivot
	var angle: float = ref_pivot.global_rotation if ref_pivot != null else global_rotation
	return Vector2(cos(angle), sin(angle)) * -kickback


func handle_reload() -> void:
	if not can_start_reload():
		return
	super.handle_reload()
	if primary_sprite != null:
		primary_sprite.play(&"reload")
	if secondary_sprite != null:
		secondary_sprite.play(&"reload")
	SoundManager.play("dual_pistols", "reload_1")
	if reload_sound_timer != null:
		reload_sound_timer.start(reload_time * 0.55)


func call_stop_reload() -> void:
	if reload_sound_timer != null:
		reload_sound_timer.stop()
	if primary_sprite != null:
		primary_sprite.play(&"idle")
	if secondary_sprite != null:
		secondary_sprite.play(&"idle")
	super.call_stop_reload()


func handle_finish_reload() -> void:
	super.handle_finish_reload()
	if primary_sprite != null:
		primary_sprite.play(&"idle")
	if secondary_sprite != null:
		secondary_sprite.play(&"idle")


func _on_reload_sound_timeout() -> void:
	SoundManager.play("dual_pistols", "reload_2")


func _on_weapon_equipped(node: Node2D) -> void:
	if self == node:
		SoundManager.play("dual_pistols", "equip")
		if animation_player != null:
			animation_player.play(&"equip")
