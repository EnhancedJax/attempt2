class_name PlayerSlide extends State

@export var slide_speed: float
@export var slide_duration: float = 0.4
@export var player_hurtbox: HurtboxComponent
@export var curve: Curve
@export var slide_dust: CPUParticles2D

var _slide_direction: Vector2
var _slide_timer: float = 0.0


func enter() -> void:
	p = sm.player
	_slide_timer = slide_duration
	_set_invincible(true)

	var input_dir: Vector2 = Input.get_vector("left", "right", "up", "down")
	_slide_direction = input_dir if input_dir != Vector2.ZERO else (p.get_aim_position() - p.global_position).normalized()
	p.velocity = _slide_direction * slide_speed
	p.extra_velocity = Vector2.ZERO

	sm.animatedSprite.play("slide")
	_face_slide_direction()
	slide_dust.direction = -_slide_direction
	slide_dust.emitting = _slide_direction != Vector2.ZERO


func update(delta: float) -> void:
	if p.weapon_node:
		p.weapon_node.handle_use(delta, p.is_just_pressed_fire, p.is_holding_down_fire, false)

	# EntityBase faces the aim target every frame, even when sliding away.
	_face_slide_direction()


func _face_slide_direction() -> void:
	if _slide_direction.x != 0.0:
		sm.animatedSprite.flip_h = _slide_direction.x < 0.0


func physics_update(delta: float) -> void:
	if _slide_timer <= 0.0:
		sm.on_child_transition(self, "Walk")
		return

	var curve_time: float = _slide_timer / slide_duration
	var speed_multiplier: float = 1.0 - curve.sample_baked(curve_time)
	p.velocity = _slide_direction * (slide_speed * speed_multiplier)
	p.extra_velocity = Vector2.ZERO
	p.move_and_slide()
	_slide_timer -= delta


func exit() -> void:
	slide_dust.emitting = false
	_set_invincible(false)


func _set_invincible(value: bool) -> void:
	if p is Player:
		(p as Player).set_slide_bullet_dodge(value)
	elif player_hurtbox != null:
		player_hurtbox.set_collision_mask_value(2, !value)
