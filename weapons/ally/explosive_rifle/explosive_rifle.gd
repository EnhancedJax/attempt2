class_name ExplosiveRifle extends WeaponBase

@export_group("Node References")
@export var animated_sprite: AnimatedSprite2D
@export var reload_sound_timer: Timer
@export var animation_player: AnimationPlayer

@export_group("Feel")
@export var camera_shake_strength: float = 8.5


func _ready() -> void:
	mag_count = mag_size
	ensure_ammo_initialized()
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	if bullet_spawner != null:
		bullet_spawner.signal_shot.connect(_on_shot)
	if reload_sound_timer != null:
		reload_sound_timer.timeout.connect(_on_reload_sound_timeout)
	if animated_sprite != null:
		animated_sprite.play(&"idle")


func handle_attack() -> void:
	if bullet_spawner != null:
		bullet_spawner.shoot()
	if mag_size != -1:
		mag_count -= 1
	SoundManager.play_at_position_varied("explosive_rifle", "shot", global_position, randf_range(0.92, 1.06), 1.0)
	if Main.camera != null:
		Main.camera.apply_shake(camera_shake_strength)


func handle_reload() -> void:
	if not can_start_reload():
		return
	super.handle_reload()
	if animated_sprite != null:
		animated_sprite.play(&"reload")
	SoundManager.play("explosive_rifle", "reload_1")
	if reload_sound_timer != null:
		reload_sound_timer.start(reload_time * 0.55)


func call_stop_reload() -> void:
	if reload_sound_timer != null:
		reload_sound_timer.stop()
	if animated_sprite != null:
		animated_sprite.play(&"idle")
	super.call_stop_reload()


func handle_finish_reload() -> void:
	super.handle_finish_reload()
	if animated_sprite != null:
		animated_sprite.play(&"idle")


func _on_reload_sound_timeout() -> void:
	SoundManager.play("explosive_rifle", "reload_2")


func _on_weapon_equipped(node: Node2D) -> void:
	if self == node:
		SoundManager.play("explosive_rifle", "equip")
		if animation_player != null:
			animation_player.play(&"equip")


func _on_shot() -> void:
	if animated_sprite != null:
		animated_sprite.play(&"idle")
		animated_sprite.play(&"shot")
