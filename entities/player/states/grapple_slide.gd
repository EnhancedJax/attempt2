class_name PlayerGrappleSlide extends State

@export_group("Grapple Movement")
@export var pull_speed: float = 340.0
@export var arrival_distance: float = 16.0
@export var release_momentum_factor: float = 0.45
## Maximum perpendicular steering speed while grappling.
@export var steer_speed: float = 105.0
## Maximum steering deviation angle in degrees from the direct anchor line.
@export var max_steer_angle_deg: float = 28.0
## Smoothing responsiveness for lateral steering input.
@export var steer_response: float = 10.0
## Brief bullet-dodge grace window (in seconds) kept after grapple detach momentum.
@export var post_detach_dodge_grace: float = 0.15
@export var player_hurtbox: HurtboxComponent
@export var slide_dust: CPUParticles2D

var target_position: Vector2 = Vector2.ZERO
var _active: bool = false
var _last_dir: Vector2 = Vector2.ZERO
var _steer_lateral: float = 0.0
var _suppress_exit_grace: bool = false

signal signal_grapple_slide_ended()


func start_pull(anchor_world_pos: Vector2) -> void:
	target_position = anchor_world_pos
	_active = true
	if sm != null and sm.current_state != self:
		sm.on_child_transition(sm.current_state, "GrappleSlide")


func stop_pull(apply_momentum: bool = true) -> void:
	if not _active:
		return
	_active = false
	_suppress_exit_grace = not apply_momentum
	if apply_momentum and p != null and _last_dir != Vector2.ZERO:
		p.apply_impulse(_last_dir * (pull_speed * release_momentum_factor), 9.0)
	if sm != null and sm.current_state == self:
		sm.on_child_transition(self, "Walk")


func enter() -> void:
	p = sm.player
	_active = true
	_steer_lateral = 0.0
	_suppress_exit_grace = false
	_set_bullet_dodge(true, 0.0)
	p.extra_velocity = Vector2.ZERO
	p.impulse_velocity = Vector2.ZERO
	sm.animatedSprite.play("slide")
	_update_visual_direction()


func update(delta: float) -> void:
	if p.weapon_node != null:
		p.weapon_node.handle_use(delta, p.is_just_pressed_fire, p.is_holding_down_fire, false)
	_update_visual_direction()


func physics_update(delta: float) -> void:
	if not _active:
		sm.on_child_transition(self, "Walk")
		return

	var to_target: Vector2 = target_position - p.global_position
	var dist: float = to_target.length()
	if dist <= arrival_distance:
		_active = false
		p.velocity = Vector2.ZERO
		sm.on_child_transition(self, "Walk")
		return

	var pull_dir: Vector2 = to_target / dist
	var perp_dir: Vector2 = Vector2(-pull_dir.y, pull_dir.x)
	var input_dir: Vector2 = Input.get_vector("left", "right", "up", "down")
	var desired_lateral: float = input_dir.dot(perp_dir) * steer_speed
	_steer_lateral = lerpf(_steer_lateral, desired_lateral, minf(1.0, steer_response * delta))

	var speed_adjust: float = 1.0 + clampf(input_dir.dot(pull_dir), -1.0, 1.0) * 0.12
	var desired_velocity: Vector2 = pull_dir * (pull_speed * speed_adjust) + perp_dir * _steer_lateral
	var max_angle_rad: float = deg_to_rad(max_steer_angle_deg)
	var angle_diff: float = clampf(pull_dir.angle_to(desired_velocity), -max_angle_rad, max_angle_rad)
	var clamped_dir: Vector2 = pull_dir.rotated(angle_diff)

	_last_dir = clamped_dir
	p.velocity = clamped_dir * desired_velocity.length()
	p.move_and_slide()

	if p.get_slide_collision_count() > 0:
		var hit_wall: bool = false
		for idx: int in range(p.get_slide_collision_count()):
			var col: KinematicCollision2D = p.get_slide_collision(idx)
			if col.get_normal().dot(pull_dir) < -0.65:
				hit_wall = true
				break
		if hit_wall:
			_active = false
			p.velocity = Vector2.ZERO
			sm.on_child_transition(self, "Walk")


func exit() -> void:
	_active = false
	_steer_lateral = 0.0
	var grace: float = 0.0 if _suppress_exit_grace else post_detach_dodge_grace
	_suppress_exit_grace = false
	_set_bullet_dodge(false, grace)
	if slide_dust != null:
		slide_dust.emitting = false
	signal_grapple_slide_ended.emit()


func _set_bullet_dodge(active: bool, grace_duration: float) -> void:
	if p is Player:
		(p as Player).set_grapple_bullet_dodge(active, grace_duration)
	elif player_hurtbox != null:
		player_hurtbox.set_collision_mask_value(2, not active)


func _update_visual_direction() -> void:
	var dir: Vector2 = _last_dir
	if dir.length_squared() <= 0.01:
		var to_target: Vector2 = target_position - p.global_position
		if to_target.length_squared() > 1.0:
			dir = to_target.normalized()
	if dir.length_squared() > 0.01:
		if dir.x != 0.0:
			sm.animatedSprite.flip_h = dir.x < 0.0
		if slide_dust != null:
			slide_dust.direction = -dir
			slide_dust.emitting = true
