class_name EnemyMagicBook extends WeaponBase

@export_group("Magic Book")
@export var animated_sprite: AnimatedSprite2D
@export var charge_duration: float = 0.42
@export var hover_offset: Vector2 = Vector2(10.0, -3.0)
@export var hover_amplitude: float = 2.2
@export var hover_speed: float = 4.6
@export var cast_ring_radius: float = 16.0

var is_casting: bool = false
var _hover_time: float = 0.0
var _charge_elapsed: float = 0.0
var _facing_sign: float = 1.0


func _ready() -> void:
	if animated_sprite != null:
		animated_sprite.play(&"idle")


func _process(delta: float) -> void:
	_hover_time += delta
	var bob_y: float = sin(_hover_time * hover_speed) * hover_amplitude
	if animated_sprite != null:
		animated_sprite.position = Vector2(hover_offset.x * _facing_sign, hover_offset.y + bob_y)
	if bullet_spawner != null:
		bullet_spawner.position = Vector2(hover_offset.x * _facing_sign, hover_offset.y + bob_y)

	if is_casting:
		_charge_elapsed += delta
		queue_redraw()
		if _charge_elapsed >= charge_duration:
			_release_circle_spell()


func update_sprite_flip(aim_pos: Vector2) -> void:
	# Keep the floating grimoire upright and smoothly place it on the side facing the player.
	_facing_sign = -1.0 if aim_pos.x < global_position.x else 1.0
	rotation = 0.0
	scale = Vector2.ONE
	if animated_sprite != null:
		animated_sprite.flip_h = _facing_sign < 0.0


func handle_attack() -> void:
	if is_casting:
		return
	is_casting = true
	_charge_elapsed = 0.0
	if animated_sprite != null:
		animated_sprite.play(&"charge")
	SoundManager.play_at_position_varied("magic_book", "charge", global_position, randf_range(0.92, 1.08), -2.0)
	queue_redraw()


func cancel_cast() -> void:
	is_casting = false
	_charge_elapsed = 0.0
	if bullet_spawner != null:
		bullet_spawner.cancel_pending_shots()
	queue_redraw()


func _release_circle_spell() -> void:
	is_casting = false
	_charge_elapsed = 0.0
	if animated_sprite != null:
		animated_sprite.play(&"cast")
	if bullet_spawner != null:
		bullet_spawner.shoot()
	SoundManager.play_at_position_varied("magic_book", "cast", global_position, randf_range(0.9, 1.12), 0.0)
	queue_redraw()
	var reset_timer: SceneTreeTimer = get_tree().create_timer(0.28)
	reset_timer.timeout.connect(_on_cast_anim_done)


func _on_cast_anim_done() -> void:
	if not is_casting and animated_sprite != null and is_instance_valid(animated_sprite):
		animated_sprite.play(&"idle")


func _draw() -> void:
	if not is_casting:
		return
	var t: float = clampf(_charge_elapsed / maxf(0.01, charge_duration), 0.0, 1.0)
	var center: Vector2 = bullet_spawner.position if bullet_spawner != null else Vector2.ZERO
	var outer_r: float = lerpf(cast_ring_radius * 1.35, cast_ring_radius * 0.65, t)
	var inner_r: float = lerpf(3.0, cast_ring_radius * 0.5, t)
	var ring_col: Color = Color(0.86, 0.48, 1.0, lerpf(0.28, 0.9, t))
	var rune_col: Color = Color(1.0, 0.88, 0.42, lerpf(0.25, 0.95, t))
	draw_arc(center, outer_r, 0.0, TAU, 24, ring_col, 1.4, false)
	draw_arc(center, inner_r, 0.0, TAU, 16, rune_col, 1.0, false)
	var spin: float = t * PI
	for idx: int in range(6):
		var ang: float = spin + float(idx) * (TAU / 6.0)
		var pt: Vector2 = center + Vector2(cos(ang), sin(ang)) * outer_r
		draw_circle(pt, 1.3, rune_col)
