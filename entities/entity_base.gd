class_name EntityBase extends CharacterBody2D

const FLOATING_NUMBER = preload("res://scenes/misc/floating_number.tscn")

@export var is_ally: bool = true # changes weapon class
@export_group("Death Cause")
@export var display_name: String = ""
@export var death_cause_icon: Texture2D = null

signal signal_death()

@onready var animatedSprite2D: AnimatedSprite2D = $AnimatedSprite2D
@onready var animationPlayer: AnimationPlayer = $AnimatedSprite2D/AnimationPlayer
@onready var damageNumbersOrigin : Marker2D = $DamageNumbersOrigin
@onready var weaponOrigin : Marker2D = $WeaponOrigin
@onready var _health : HealthComponent = $HealthComponent
@onready var _hurtbox : Area2D = $HurtboxComponent

var is_walking_left : bool = false
var is_walking_backwards : bool = false
var is_invincible : bool = false
var weapon_node : Node2D

const FRICTION: float = 40000.0
var extra_velocity: Vector2 = Vector2.ZERO
var impulse_velocity: Vector2 = Vector2.ZERO
var impulse_damping: float = 8.0
var pull_override_active: bool = false
var pull_override_velocity: Vector2 = Vector2.ZERO
var is_dead : bool = false

func _ready() -> void:
	if animatedSprite2D.sprite_frames.has_animation(&"default"):
		animatedSprite2D.play(&"default")
	_health.connect("signal_health_deducted", _on_health_deducted)
	_health.connect("signal_health_depleted", _on_health_depleted)
	_hurtbox.connect("signal_hit", _on_hitbox_hit)

func _process(_delta: float) -> void:
	if not is_dead:
		is_walking_left = velocity.x < 0
		is_walking_backwards = velocity.x > 0 if is_walking_left else velocity.x < 0
		animatedSprite2D.flip_h = get_aim_position().x < global_position.x

func physics_update(delta: float) -> void:
	if pull_override_active:
		velocity = pull_override_velocity
		extra_velocity = Vector2.ZERO
		impulse_velocity = Vector2.ZERO
		move_and_slide()
		return

	var base_velocity: Vector2 = velocity
	var extra_velocity_move_toward: Vector2 = Vector2.ZERO
	if extra_velocity != Vector2.ZERO:
		extra_velocity_move_toward = lerp(extra_velocity, Vector2.ZERO, 0.1)
		extra_velocity = Vector2.ZERO

	velocity = base_velocity + extra_velocity_move_toward + impulse_velocity
	move_and_slide()
	velocity = base_velocity

	if impulse_velocity != Vector2.ZERO:
		var decay_step: float = impulse_velocity.length() * impulse_damping * delta
		impulse_velocity = impulse_velocity.move_toward(Vector2.ZERO, maxf(decay_step, 120.0 * delta))
		if impulse_velocity.length_squared() < 4.0:
			impulse_velocity = Vector2.ZERO

# /* ------------- Methods ------------ */

func get_aim_position() -> Vector2: 
	var player = Main.player
	if player:
		return player.global_position
	else:
		return Vector2.ZERO

func _on_hitbox_hit(attack: AttackBase):
	if is_invincible:
		return
	
	# Apply knockback force
	apply_force(attack.knockback_vector)
	_health.take_damage(attack.damage)

func _on_health_deducted(health: int, max_health: int):
	animationPlayer.play("RESET")
	animationPlayer.play("take_attack")

func _on_health_depleted():
	if not is_dead:
		is_dead = true
		if not is_ally and is_in_group("enemies"):
			Main.record_enemy_killed()
		signal_death.emit()
		do_die()


func get_display_name() -> String:
	if not display_name.strip_edges().is_empty():
		return display_name.strip_edges()
	return name.capitalize()


func build_death_cause(attack_label: String = "", category: DeathCause.Category = DeathCause.Category.UNKNOWN, custom_msg: String = "") -> DeathCause:
	return DeathCause.create(get_display_name(), attack_label, category, death_cause_icon, custom_msg)

func _on_weapon_did_use(kickback_vector: Vector2):
	apply_force(kickback_vector)

func do_die():
	queue_free()

func disable():
	print('DISABLE')
	self.remove_from_group("enemies")
	self.set_collision_layer_value(3, false)
	_hurtbox.set_collision_mask_value(3, false)

# /* ------------ Interals ------------ */

# overriden by the player class for custom implementation. Still valid for enemies and allies.
func equip_weapon(weapon_id: int) -> Lookup.WeaponType:
	var weapon = Lookup.get_weapon(weapon_id, is_ally)
	if weapon_node:
		weapon_node.queue_free()
	
	weapon_node = weapon.scene.instantiate()
	if weapon_node is WeaponBase:
		(weapon_node as WeaponBase).weapon_display_name = weapon.name
	weapon_node.connect("signal_weapon_did_use", _on_weapon_did_use)
	weapon_node.position = weaponOrigin.position
	weapon_node.visible = false
	add_child(weapon_node)

	return weapon

func apply_force(force: Vector2) -> void:
	extra_velocity += force

func apply_impulse(impulse: Vector2, damping: float = 8.0) -> void:
	impulse_velocity += impulse
	impulse_damping = damping

func set_pull_override(active: bool, pull_vel: Vector2 = Vector2.ZERO) -> void:
	pull_override_active = active
	pull_override_velocity = pull_vel

func _show_damage_number(damage: int):
	var damage_number = FLOATING_NUMBER.instantiate()
	get_tree().root.add_child(damage_number)
	damage_number.global_position = damageNumbersOrigin.global_position
	damage_number.get_child(0).text = str(damage)

	var random_x_offset = randf_range(-100, 100)
	var random_y_offset = randf_range(-100, 100)

	var tween = get_tree().create_tween()
	tween.parallel().tween_property(damage_number, "position:y", damage_number.position.y + random_y_offset, 1.0).set_trans(tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(damage_number, "modulate:a", 0, 1.0).set_trans(tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(damage_number, "scale", Vector2.ZERO, 1.0).set_trans(tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(damage_number, "position:x", damage_number.position.x + random_x_offset, 1.0).set_trans(tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
	tween.connect("finished", Callable(damage_number, "queue_free"))
	tween.play()
