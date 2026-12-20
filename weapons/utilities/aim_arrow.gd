class_name UtilityAimArrow extends Node2D

@export var arrow_color: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var direction_arrow_length: float = 44.0
@export var shaft_width: float = 3.0
@export var head_length: float = 8.0
@export var head_half_width: float = 5.0
@export var landing_ring_radius: float = 7.0

var _is_active: bool = false
var _aim_vector: Vector2 = Vector2.ZERO
var _aim_mode: UtilityBase.AimMode = UtilityBase.AimMode.DIRECTION
var _max_distance: float = 140.0


func _ready() -> void:
	modulate = Color(1.0, 1.0, 1.0, 0.5)
	visible = false


func show_aim(aim_vector: Vector2, mode: UtilityBase.AimMode, max_distance: float) -> void:
	_aim_vector = aim_vector
	_aim_mode = mode
	_max_distance = max_distance
	_is_active = aim_vector.length() > 0.05
	visible = _is_active
	queue_redraw()


func hide_aim() -> void:
	_is_active = false
	_aim_vector = Vector2.ZERO
	visible = false
	queue_redraw()


func _draw() -> void:
	if not _is_active or _aim_vector.length_squared() <= 0.0001:
		return

	var dir: Vector2 = _aim_vector.normalized()
	var length: float = direction_arrow_length
	if _aim_mode == UtilityBase.AimMode.RANGE_VECTOR:
		var min_len: float = minf(16.0, maxf(8.0, _max_distance * 0.15))
		length = maxf(min_len, _max_distance * clampf(_aim_vector.length(), 0.0, 1.0))

	var tip: Vector2 = dir * length
	var shaft_end: Vector2 = dir * maxf(2.0, length - head_length)
	var perp: Vector2 = Vector2(-dir.y, dir.x)

	# Shaft line from player center
	draw_line(Vector2.ZERO, shaft_end, arrow_color, shaft_width, false)

	# Arrowhead triangle
	var head_points: PackedVector2Array = PackedVector2Array([
		tip,
		shaft_end + perp * head_half_width,
		shaft_end - perp * head_half_width
	])
	draw_colored_polygon(head_points, arrow_color)

	# Subtle landing reticle for grenade range aiming
	if _aim_mode == UtilityBase.AimMode.RANGE_VECTOR:
		draw_arc(tip, landing_ring_radius, 0.0, TAU, 24, arrow_color, 1.5, false)
