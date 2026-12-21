class_name DeathDroppedProp
extends Node2D

signal signal_bounced()
signal signal_recalled()

var _sprite: Sprite2D = null
var _shadow_alpha: float = 0.42
var _shadow_radius: Vector2 = Vector2(6.0, 2.5)
var _ground_pos: Vector2 = Vector2.ZERO
var _start_pos: Vector2 = Vector2.ZERO
var _landing_pos: Vector2 = Vector2.ZERO
var _arc_height: float = 24.0
var _bounce_height: float = 7.0
var _flight_duration: float = 0.52
var _bounce_duration: float = 0.22
var _spin_speed: float = 12.0
var _final_rotation: float = 0.0
var _base_scale: Vector2 = Vector2.ONE
var _elapsed: float = 0.0
var _phase: int = 0 # 0 = idle, 1 = flight, 2 = bounce, 3 = landed, 4 = recall
var _recall_delay: float = 0.0
var _recall_duration: float = 0.34
var _recall_start_pos: Vector2 = Vector2.ZERO
var _recall_target_pos: Vector2 = Vector2.ZERO
var _recall_curve_offset: Vector2 = Vector2.ZERO
var _visual_height: float = 0.0


func setup(item: DeathDropItem, ui_scale: Vector2, start_pos: Vector2, landing_pos: Vector2) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_start_pos = start_pos
	_landing_pos = landing_pos
	_ground_pos = start_pos
	global_position = start_pos

	_sprite = Sprite2D.new()
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.texture = item.texture
	_sprite.modulate = item.tint
	_base_scale = ui_scale * item.base_scale
	_sprite.scale = _base_scale
	add_child(_sprite)

	var tex_size: Vector2 = item.texture.get_size() if item.texture != null else Vector2(12.0, 12.0)
	_shadow_radius = Vector2(maxf(3.0, tex_size.x * _base_scale.x * 0.32), maxf(1.5, tex_size.y * _base_scale.y * 0.14))

	_arc_height = randf_range(18.0, 34.0) * maxf(0.7, ui_scale.y)
	_bounce_height = _arc_height * randf_range(0.22, 0.34)
	_flight_duration = randf_range(0.42, 0.58)
	_bounce_duration = randf_range(0.18, 0.26)
	var spin_dir: float = -1.0 if landing_pos.x < start_pos.x else 1.0
	_spin_speed = spin_dir * randf_range(10.0, 17.0)
	_final_rotation = randf_range(-0.42, 0.42)
	_elapsed = 0.0
	_phase = 1


func start_recall(target_pos: Vector2, delay_sec: float, duration_sec: float = 0.34) -> void:
	_recall_delay = maxf(0.0, delay_sec)
	_recall_duration = maxf(0.12, duration_sec)
	_recall_start_pos = _ground_pos
	_recall_target_pos = target_pos
	var delta_vec: Vector2 = target_pos - _recall_start_pos
	var perp: Vector2 = Vector2(-delta_vec.y, delta_vec.x).normalized()
	_recall_curve_offset = perp * randf_range(-20.0, 20.0)
	_elapsed = 0.0
	_phase = 4


func _process(delta: float) -> void:
	if _phase == 1:
		_elapsed += delta
		var t: float = clampf(_elapsed / _flight_duration, 0.0, 1.0)
		var ease_t: float = 1.0 - pow(1.0 - t, 2.0)
		_ground_pos = _start_pos.lerp(_landing_pos, ease_t)
		_visual_height = sin(t * PI) * _arc_height
		global_position = _ground_pos
		if _sprite != null:
			_sprite.position = Vector2(0.0, -_visual_height)
			_sprite.rotation += _spin_speed * delta
		queue_redraw()
		if t >= 1.0:
			_phase = 2
			_elapsed = 0.0
			signal_bounced.emit()
	elif _phase == 2:
		_elapsed += delta
		var t: float = clampf(_elapsed / _bounce_duration, 0.0, 1.0)
		_ground_pos = _landing_pos
		_visual_height = sin(t * PI) * _bounce_height
		global_position = _ground_pos
		if _sprite != null:
			_sprite.position = Vector2(0.0, -_visual_height)
			_sprite.rotation = lerpf(_sprite.rotation, _final_rotation, minf(1.0, delta * 14.0))
		queue_redraw()
		if t >= 1.0:
			_phase = 3
			_visual_height = 0.0
			if _sprite != null:
				_sprite.position = Vector2.ZERO
				_sprite.rotation = _final_rotation
			queue_redraw()
	elif _phase == 4:
		if _recall_delay > 0.0:
			_recall_delay -= delta
			return
		_elapsed += delta
		var t: float = clampf(_elapsed / _recall_duration, 0.0, 1.0)
		var ease_t: float = t * t * (3.0 - 2.0 * t)
		var mid_pos: Vector2 = _recall_start_pos.lerp(_recall_target_pos, ease_t) + _recall_curve_offset * sin(t * PI)
		_ground_pos = mid_pos
		_visual_height = sin(t * PI) * 10.0
		global_position = _ground_pos
		if _sprite != null:
			_sprite.position = Vector2(0.0, -_visual_height)
			_sprite.rotation += _spin_speed * 1.35 * delta
			var shrink: float = lerpf(1.0, 0.25, ease_t * ease_t)
			_sprite.scale = _base_scale * shrink
			_sprite.modulate.a = lerpf(1.0, 0.0, smoothstep(0.72, 1.0, t))
		queue_redraw()
		if t >= 1.0:
			_phase = 0
			visible = false
			signal_recalled.emit()


func _draw() -> void:
	if not visible:
		return
	var height_scale: float = clampf(1.0 - (_visual_height / maxf(1.0, _arc_height * 1.4)), 0.35, 1.0)
	var shadow_a: float = _shadow_alpha * height_scale * modulate.a
	if _phase == 4:
		shadow_a *= 0.25
	if shadow_a <= 0.01:
		return
	var rx: float = _shadow_radius.x * height_scale
	var ry: float = _shadow_radius.y * height_scale
	var pts: PackedVector2Array = PackedVector2Array()
	for i: int in range(12):
		var ang: float = (float(i) / 12.0) * TAU
		pts.append(Vector2(cos(ang) * rx, sin(ang) * ry + 3.0))
	draw_colored_polygon(pts, Color(0.0, 0.0, 0.0, shadow_a))
