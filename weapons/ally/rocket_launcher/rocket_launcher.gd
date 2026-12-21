class_name RocketLauncher extends WeaponBase

@export_group("Node References")
@export var animated_sprite: AnimatedSprite2D
@export var animation_player: AnimationPlayer
@export var backblast_particles: CPUParticles2D
@export var reload_sound_timer: Timer

@export_group("Feel")
@export var launch_shake_strength: float = 11.0


func _ready() -> void:
	mag_count = mag_size
	ensure_ammo_initialized()
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	if bullet_spawner != null:
		bullet_spawner.signal_shot.connect(_on_shot)
	if reload_sound_timer != null:
		reload_sound_timer.timeout.connect(_on_reload_sound_timeout)
	_sync_idle_animation()


func handle_attack() -> void:
	if bullet_spawner != null:
		bullet_spawner.shoot()
	if mag_size != -1:
		mag_count -= 1
	if backblast_particles != null:
		backblast_particles.restart()
		backblast_particles.emitting = true
	SoundManager.play_at_position_varied("rocket_launcher", "shot", global_position, randf_range(0.92, 1.06), 1.5)
	if Main.camera != null:
		Main.camera.apply_shake(launch_shake_strength)


func handle_reload() -> void:
	if not can_start_reload():
		return
	super.handle_reload()
	if animated_sprite != null:
		animated_sprite.play(&"reload")
	SoundManager.play("rocket_launcher", "reload")
	if reload_sound_timer != null:
		reload_sound_timer.start(reload_time * 0.68)


func call_stop_reload() -> void:
	if reload_sound_timer != null:
		reload_sound_timer.stop()
	_sync_idle_animation()
	super.call_stop_reload()


func handle_finish_reload() -> void:
	super.handle_finish_reload()
	_sync_idle_animation()


func _sync_idle_animation() -> void:
	if animated_sprite == null:
		return
	if mag_count > 0 or mag_size == -1:
		animated_sprite.play(&"idle")
	else:
		animated_sprite.play(&"empty")


func _on_reload_sound_timeout() -> void:
	SoundManager.play("rocket_launcher", "reload")


func _on_weapon_equipped(node: Node2D) -> void:
	if self == node:
		SoundManager.play("rocket_launcher", "equip")
		if animation_player != null:
			animation_player.play(&"equip")
		_sync_idle_animation()


func _on_shot() -> void:
	if animated_sprite != null:
		animated_sprite.play(&"shot")
