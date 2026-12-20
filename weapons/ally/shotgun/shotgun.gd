extends WeaponBase

var ATTACK = BulletType.new()

func _ready() -> void:
	mag_size = 6
	mag_count = mag_size
	Main.signal_player_equipped_weapon.connect(_on_weapon_equipped)
	bullet_spawner.signal_shot.connect(_on_shot)

func handle_attack() -> void:
	mag_count -= 1
	bullet_spawner.shoot()
	SoundManager.play_at_position_varied("shotgun", "shot", global_position, randf_range(0.8,1.2), 1)

func handle_reload() -> void:
	super.handle_reload()
	SoundManager.play("shotgun", "reload")
	$AnimatedSprite2D.play('reload')

func handle_finish_reload() -> void:
	ensure_ammo_initialized()
	if is_infinite_ammo():
		mag_count = mini(mag_size, mag_count + 1)
	elif reserve_ammo > 0 and mag_count < mag_size:
		mag_count += 1
		reserve_ammo -= 1
	can_reload = can_start_reload()
	signal_weapon_did_reload.emit()
	SoundManager.play("shotgun", "cycle")
	$AnimatedSprite2D.play('idle')

func _on_weapon_equipped(node: Node2D):
	if self == node:
		$AnimatedSprite2D/AnimationPlayer.play("equip")
		SoundManager.play("shotgun", "cycle")

func _on_shot():
	$AnimatedSprite2D.play('idle')
	#$Sprite2D/AnimationPlayer.play("RESET")
	$AnimatedSprite2D.play('shot')
