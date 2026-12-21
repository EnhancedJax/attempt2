class_name WeaponBase extends Node2D

enum ShellType {
	BRASS_SMALL,
	BRASS_MEDIUM,
	SHOTGUN_RED,
	HEAVY_BRASS
}

const DRY_FIRE_STREAM: AudioStream = preload("res://components/shells/dry_fire.wav")

signal signal_weapon_did_use(kickback_vector: Vector2) # to be called by weapon implementation
signal signal_weapon_reloading(duration: float) # to be called by weapon implementation
signal signal_reload_stopped()
signal signal_weapon_did_reload() # to be called by weapon implementation

@export var kickback: float = 100.0
@export var bullet_spawner: BulletSpawner
@export var mag_size: int = -1
@export var reload_time: float = 0.5
@export var weapon_display_name: String = ""

@export_group("Ammo")
## Total Gungeon-style ammo pool (including the initial loaded magazine). -1 means infinite ammo.
@export var max_ammo: int = -1

@export_group("Shell Ejection")
## Whether firing this weapon ejects spent shell casings onto the floor.
@export var ejects_shells: bool = false
@export var shell_type: ShellType = ShellType.BRASS_MEDIUM
## Local offset from the weapon origin where casings eject.
@export var shell_eject_offset: Vector2 = Vector2(6.0, -2.0)

var firing_handler: FiringHandlerBase
@onready var mag_count: int = mag_size
var reserve_ammo: int = -1
var can_reload: bool = false
var is_reloading: bool = false

var _ammo_initialized: bool = false
var _last_dry_fire_ms: int = 0
var _dry_fire_player: AudioStreamPlayer2D = null

# /* ------------- Methods ------------ */

func ensure_ammo_initialized() -> void:
	if _ammo_initialized:
		return
	_ammo_initialized = true
	if mag_size > 0 and mag_count <= 0:
		mag_count = mag_size
	if max_ammo <= 0:
		reserve_ammo = -1
	else:
		reserve_ammo = maxi(0, max_ammo - maxi(0, mag_count))


func is_infinite_ammo() -> bool:
	return max_ammo <= 0


func get_total_ammo() -> int:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		return -1
	return maxi(0, mag_count) + maxi(0, reserve_ammo)


func get_ammo_ratio() -> float:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		return 1.0
	return clampf(float(get_total_ammo()) / float(maxi(1, max_ammo)), 0.0, 1.0)


func is_ammo_full() -> bool:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		return true
	return get_total_ammo() >= max_ammo


func is_out_of_ammo() -> bool:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		return false
	return mag_count <= 0 and reserve_ammo <= 0


func can_start_reload() -> bool:
	ensure_ammo_initialized()
	if is_reloading or mag_size <= 0 or mag_count >= mag_size:
		return false
	if is_infinite_ammo():
		return true
	return reserve_ammo > 0


func refill_ammo_full() -> int:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		return 0
	var before: int = get_total_ammo()
	if before >= max_ammo:
		return 0
	if mag_size > 0:
		mag_count = mini(mag_size, max_ammo)
		reserve_ammo = maxi(0, max_ammo - mag_count)
	else:
		reserve_ammo = max_ammo
	can_reload = can_start_reload()
	return get_total_ammo() - before


func refill_ammo_fraction(fraction: float) -> int:
	ensure_ammo_initialized()
	if is_infinite_ammo() or fraction <= 0.0:
		return 0
	var before: int = get_total_ammo()
	if before >= max_ammo:
		return 0
	var add_amount: int = maxi(1, int(ceil(float(max_ammo) * fraction)))
	var actual_add: int = mini(add_amount, max_ammo - before)
	if mag_size > 0 and mag_count <= 0:
		var to_mag: int = mini(mag_size, actual_add)
		mag_count += to_mag
		reserve_ammo += (actual_add - to_mag)
	else:
		reserve_ammo += actual_add
	can_reload = can_start_reload()
	return actual_add


func eject_shell(custom_origin: Vector2 = Vector2.ZERO, use_custom_origin: bool = false, custom_angle: float = 0.0, use_custom_angle: bool = false) -> void:
	if not ejects_shells:
		return
	var rot: float = custom_angle if use_custom_angle else global_rotation
	var flip_sign: float = -1.0 if scale.y < 0.0 else 1.0
	var world_pos: Vector2 = custom_origin if use_custom_origin else (global_position + Vector2(shell_eject_offset.x, shell_eject_offset.y * flip_sign).rotated(rot))
	var eject_dir: Vector2 = Vector2(-0.38, -0.92 * flip_sign).rotated(rot)
	var inherit_vel: Vector2 = Vector2.ZERO
	if Main.player != null and is_instance_valid(Main.player) and get_parent() == Main.player:
		inherit_vel = Main.player.velocity
	Main.spawn_shell_casing(world_pos, eject_dir, shell_type, inherit_vel)


func update_sprite_flip(aim_pos: Vector2) -> void:
	scale.y = -abs(scale.y) if aim_pos.x < global_position.x else abs(scale.y)
	look_at(aim_pos)


# @ override
func handle_attack() -> void:
	print('shoot')


# @ override
func handle_out_of_ammo() -> void:
	if not is_out_of_ammo():
		return
	var now_ms: int = Time.get_ticks_msec()
	if now_ms - _last_dry_fire_ms < 320:
		return
	_last_dry_fire_ms = now_ms
	_play_dry_fire_click()
	if Main.player != null and is_instance_valid(Main.player) and get_parent() == Main.player:
		Main.player.show_status_label("EMPTY")


# @ override
func handle_reload() -> void:
	if not can_start_reload():
		return
	can_reload = false
	is_reloading = true
	signal_weapon_reloading.emit(reload_time)


# @ override
func handle_finish_reload() -> void:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		mag_count = mag_size
	else:
		var needed: int = maxi(0, mag_size - mag_count)
		var loaded: int = mini(needed, reserve_ammo)
		mag_count += loaded
		reserve_ammo -= loaded
	can_reload = can_start_reload()
	signal_weapon_did_reload.emit()


func call_reload() -> void:
	handle_reload()


func call_stop_reload() -> void:
	is_reloading = false
	can_reload = can_start_reload()
	signal_reload_stopped.emit()


func call_finish_reload() -> void:
	is_reloading = false
	can_reload = false
	handle_finish_reload()


# /* ------------ Internals ------------ */

func register_firing_handler(handler: FiringHandlerBase) -> void:
	firing_handler = handler


func handle_use(_delta: float, _is_just_pressed_fire: bool, is_pressed_fire: bool, auto_firing: bool) -> void:
	ensure_ammo_initialized()
	if (is_pressed_fire or auto_firing) and bullet_spawner.can_shoot:
		if (mag_count > 0 or mag_size == -1) and not is_reloading:
			handle_attack()
			if ejects_shells:
				eject_shell()
			signal_weapon_did_use.emit(_calculate_kickback_vector())
			can_reload = can_start_reload()
			if mag_count > 0 or mag_size == -1:
				return
		handle_out_of_ammo()
		if can_start_reload():
			handle_reload()


func _calculate_kickback_vector() -> Vector2:
	return Vector2(cos(self.global_rotation), sin(self.global_rotation)) * -kickback


func _play_dry_fire_click() -> void:
	if _dry_fire_player == null:
		_dry_fire_player = AudioStreamPlayer2D.new()
		_dry_fire_player.stream = DRY_FIRE_STREAM
		_dry_fire_player.bus = "Sound"
		_dry_fire_player.volume_db = -6.0
		add_child(_dry_fire_player)
	_dry_fire_player.pitch_scale = randf_range(0.94, 1.08)
	_dry_fire_player.play()
