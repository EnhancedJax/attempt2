class_name PlayerGrappleSlide extends State

@export var pull_speed: float = 340.0
@export var arrival_distance: float = 16.0
@export var release_momentum_factor: float = 0.45
@export var slide_dust: CPUParticles2D

var target_position: Vector2 = Vector2.ZERO
var _active: bool = false
var _last_dir: Vector2 = Vector2.ZERO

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
	if apply_momentum and p != null and _last_dir != Vector2.ZERO:
		p.apply_impulse(_last_dir * (pull_speed * release_momentum_factor), 9.0)
	if sm != null and sm.current_state == self:
		sm.on_child_transition(self, "Walk")


func enter() -> void:
	p = sm.player
	_active = true
	p.extra_velocity = Vector2.ZERO
	p.impulse_velocity = Vector2.ZERO
	sm.animatedSprite.play("slide")
	_update_visual_direction()


func update(delta: float) -> void:
	if p.weapon_node != null:
		p.weapon_node.handle_use(delta, p.is_just_pressed_fire, p.is_holding_down_fire, false)
	_update_visual_direction()


func physics_update(_delta: float) -> void:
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

	_last_dir = to_target / dist
	p.velocity = _last_dir * pull_speed
	p.move_and_slide()

	if p.get_slide_collision_count() > 0:
		var hit_wall: bool = false
		for idx: int in range(p.get_slide_collision_count()):
			var col: KinematicCollision2D = p.get_slide_collision(idx)
			if col.get_normal().dot(_last_dir) < -0.5:
				hit_wall = true
				break
		if hit_wall:
			_active = false
			p.velocity = Vector2.ZERO
			sm.on_child_transition(self, "Walk")


func exit() -> void:
	_active = false
	if slide_dust != null:
		slide_dust.emitting = false
	signal_grapple_slide_ended.emit()


func _update_visual_direction() -> void:
	var to_target: Vector2 = target_position - p.global_position
	if to_target.length_squared() > 1.0:
		var dir: Vector2 = to_target.normalized()
		if dir.x != 0.0:
			sm.animatedSprite.flip_h = dir.x < 0.0
		if slide_dust != null:
			slide_dust.direction = -dir
			slide_dust.emitting = true
