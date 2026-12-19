## Unused. The dodge input now enters PlayerSlide. Keep the original roll for reuse.
class_name PlayerRoll extends State

@export var ROLL_SPEED: float
@export var ROLL_DURATION: float = 0.4
@export var PLAYER_HURTBOX: HurtboxComponent
@export var curve: Curve

var roll_direction: Vector2
var roll_timer: float = 0.0


func enter() -> void:
	p = sm.player
	roll_timer = ROLL_DURATION
	set_invincible(true)
	if p.weapon_node:
		p.weapon_node.visible = false

	var input_dir: Vector2 = Input.get_vector("left", "right", "up", "down")
	roll_direction = input_dir if input_dir != Vector2.ZERO else (p.get_aim_position() - p.global_position).normalized()
	p.velocity = roll_direction * ROLL_SPEED
	p.extra_velocity = Vector2.ZERO

	sm.animatedSprite.play("roll")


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
	set_invincible(false)
	if p.weapon_node:
		p.weapon_node.visible = true


func set_invincible(value: bool) -> void:
	PLAYER_HURTBOX.set_collision_mask_value(2, !value)
