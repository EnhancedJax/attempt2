extends WeaponBase

@export_group("Node References")
@export var animated_sprite: AnimatedSprite2D
@export var animation_player: AnimationPlayer
@export var reload_timer_2: Timer
@export var reload_timer_3: Timer


func _ready() -> void:
	mag_count = mag_size
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	bullet_spawner.signal_shot.connect(_on_shot)
	reload_timer_2.timeout.connect(_play_second_reload_sound)
	reload_timer_3.timeout.connect(_play_third_reload_sound)


func handle_attack() -> void:
	mag_count -= 1
	bullet_spawner.shoot()
	SoundManager.play_at_position_varied("smg", "shot", global_position, randf_range(0.8, 1.2), 1.0)
	if Main.camera:
		Main.camera.apply_shake(5.0)


func handle_reload() -> void:
	super.handle_reload()
	animated_sprite.play(&"reload")
	SoundManager.play("smg", "reload_1")
	reload_timer_2.start()
	reload_timer_3.start()


func call_stop_reload() -> void:
	reload_timer_2.stop()
	reload_timer_3.stop()
	animated_sprite.play(&"idle")
	super.call_stop_reload()


func handle_finish_reload() -> void:
	super.handle_finish_reload()
	animated_sprite.play(&"idle")


func _play_second_reload_sound() -> void:
	SoundManager.play("smg", "reload_2")


func _play_third_reload_sound() -> void:
	SoundManager.play("smg", "rack")


func _on_weapon_equipped(node: Node2D) -> void:
	if self == node:
		SoundManager.play("smg", "rack")
		animation_player.play(&"equip")


func _on_shot() -> void:
	animated_sprite.play(&"idle")
	animated_sprite.play(&"shot")
