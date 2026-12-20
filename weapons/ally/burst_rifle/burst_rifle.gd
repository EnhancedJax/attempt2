extends WeaponBase

@export_group("Burst Settings")
## Number of rounds fired per burst trigger.
@export var burst_count: int = 3
## Delay in seconds between each round inside a single burst.
@export var time_between_burst_shots: float = 0.065
## Pause in seconds after a burst finishes before another burst can start.
@export var burst_cooldown: float = 0.38
## Camera shake intensity applied on each round in the burst.
@export var camera_shake_strength: float = 4.0

@export_group("Node References")
@export var animated_sprite: AnimatedSprite2D
@export var animation_player: AnimationPlayer
@export var burst_shot_timer: Timer
@export var burst_cooldown_timer: Timer
@export var reload_sound_timer: Timer

var _is_bursting: bool = false
var _is_on_burst_cooldown: bool = false
var _burst_shots_remaining: int = 0


func _ready() -> void:
	mag_count = mag_size
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	bullet_spawner.signal_shot.connect(_on_shot)
	burst_shot_timer.timeout.connect(_on_burst_shot_timer_timeout)
	burst_cooldown_timer.timeout.connect(_on_burst_cooldown_timer_timeout)
	reload_sound_timer.timeout.connect(_on_reload_sound_timer_timeout)
	visibility_changed.connect(_on_visibility_changed)


func handle_use(_delta: float, _is_just_pressed_fire: bool, is_pressed_fire: bool, auto_firing: bool) -> void:
	ensure_ammo_initialized()
	if _is_bursting or _is_on_burst_cooldown:
		return
	if not (is_pressed_fire or auto_firing) or not bullet_spawner.can_shoot:
		return

	if (mag_count > 0 or mag_size == -1) and not is_reloading:
		_start_burst()
		return

	handle_out_of_ammo()
	if can_start_reload():
		handle_reload()


func handle_attack() -> void:
	bullet_spawner.shoot()
	if mag_size != -1:
		mag_count -= 1
	SoundManager.play_at_position_varied("burst_rifle", "shot", global_position, randf_range(0.95, 1.15), 1.0)
	if Main.camera:
		Main.camera.apply_shake(camera_shake_strength)


func handle_reload() -> void:
	_cancel_burst()
	super.handle_reload()
	animated_sprite.play(&"reload")
	SoundManager.play("burst_rifle", "reload_1")
	reload_sound_timer.start(reload_time / 2.0)


func call_stop_reload() -> void:
	_cancel_burst()
	reload_sound_timer.stop()
	animated_sprite.play(&"idle")
	super.call_stop_reload()


func handle_finish_reload() -> void:
	super.handle_finish_reload()
	animated_sprite.play(&"idle")


func _start_burst() -> void:
	_is_bursting = true
	_burst_shots_remaining = max(burst_count, 1)
	_fire_burst_round()


func _fire_burst_round() -> void:
	if not visible or is_reloading:
		_cancel_burst()
		return
	if mag_size != -1 and mag_count <= 0:
		_finish_burst()
		return

	handle_attack()
	if ejects_shells:
		eject_shell()
	signal_weapon_did_use.emit(_calculate_kickback_vector())
	can_reload = can_start_reload()
	_burst_shots_remaining -= 1

	if _burst_shots_remaining > 0 and (mag_count > 0 or mag_size == -1):
		burst_shot_timer.start(time_between_burst_shots)
	else:
		_finish_burst()


func _finish_burst() -> void:
	_is_bursting = false
	_burst_shots_remaining = 0
	burst_shot_timer.stop()
	if burst_cooldown > 0.0:
		_is_on_burst_cooldown = true
		burst_cooldown_timer.start(burst_cooldown)
	if mag_size != -1 and mag_count <= 0 and not is_reloading:
		handle_out_of_ammo()
		if can_start_reload():
			handle_reload()


func _cancel_burst() -> void:
	_is_bursting = false
	_is_on_burst_cooldown = false
	_burst_shots_remaining = 0
	burst_shot_timer.stop()
	burst_cooldown_timer.stop()


func _on_burst_shot_timer_timeout() -> void:
	if _is_bursting:
		_fire_burst_round()


func _on_burst_cooldown_timer_timeout() -> void:
	_is_on_burst_cooldown = false


func _on_reload_sound_timer_timeout() -> void:
	SoundManager.play("burst_rifle", "reload_2")


func _on_weapon_equipped(node: Node2D) -> void:
	if self == node:
		SoundManager.play("burst_rifle", "equip")
		animation_player.play(&"equip")


func _on_shot() -> void:
	animated_sprite.play(&"idle")
	animated_sprite.play(&"shot")


func _on_visibility_changed() -> void:
	if not visible:
		_cancel_burst()
		reload_sound_timer.stop()
