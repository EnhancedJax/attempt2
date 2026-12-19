class_name PlayerRoll extends State

@export var ROLL_SPEED: float
@export var ROLL_DURATION: float = 0.4
@export var PLAYER_HURTBOX: HurtboxComponent
@export var curve: Curve
@export var slide_dust: CPUParticles2D

var roll_direction: Vector2
var roll_timer: float = 0.0


func enter() -> void:
	p = sm.player
	roll_timer = ROLL_DURATION
	set_invincible(true)
	p.weapon_node.visible = false

	var input_dir: Vector2 = Input.get_vector("left", "right", "up", "down")
	roll_direction = input_dir if input_dir != Vector2.ZERO else (p.get_aim_position() - p.global_position).normalized()
	p.velocity = roll_direction * ROLL_SPEED
	p.extra_velocity = Vector2.ZERO

	sm.animatedSprite.play("roll")
	_face_slide_direction()
	slide_dust.direction = -roll_direction
	slide_dust.emitting = roll_direction != Vector2.ZERO


func update(_delta: float) -> void:
	# EntityBase faces the aim target every frame, even when sliding away.
	_face_slide_direction()


func _face_slide_direction() -> void:
	if roll_direction.x != 0.0:
		sm.animatedSprite.flip_h = roll_direction.x < 0.0


func physics_update(delta: float) -> void:
	if roll_timer <= 0.0:
		sm.on_child_transition(self, "Walk")
		return

	var curve_time: float = roll_timer / ROLL_DURATION
	var speed_multiplier: float = 1.0 - curve.sample_baked(curve_time)
	p.velocity = roll_direction * (ROLL_SPEED * speed_multiplier)
	p.extra_velocity = Vector2.ZERO
	p.move_and_slide()
	roll_timer -= delta


func exit() -> void:
	slide_dust.emitting = false
	set_invincible(false)
	p.weapon_node.visible = true


func set_invincible(value: bool) -> void:
	PLAYER_HURTBOX.set_collision_mask_value(2, !value)
