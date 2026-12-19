class_name TeleportBeam
extends Node2D

@export_group("Nodes")
@export var beam_rect: ColorRect
@export var particles: CPUParticles2D
@export var beam_light: PointLight2D

@export_group("Appearance")
@export var ring_color: Color = Color(0.38, 0.96, 1.0, 1.0)
@export var ring_max_radius: float = 13.0

var _ring_radius: float = 0.0
var _ring_alpha: float = 0.0
var _beam_material: ShaderMaterial = null

func _ready() -> void:
	z_index = 40
	if beam_rect != null and beam_rect.material is ShaderMaterial:
		_beam_material = (beam_rect.material as ShaderMaterial).duplicate() as ShaderMaterial
		beam_rect.material = _beam_material
		_beam_material.set_shader_parameter("intensity", 0.0)
		_beam_material.set_shader_parameter("width_scale", 0.1)
	if beam_light != null:
		beam_light.energy = 0.0

func _draw() -> void:
	if _ring_alpha <= 0.01 or _ring_radius <= 0.2:
		return
	var fill_col: Color = Color(ring_color.r, ring_color.g, ring_color.b, _ring_alpha * 0.22)
	var edge_col: Color = Color(ring_color.r, ring_color.g, ring_color.b, _ring_alpha * 0.95)
	var rx: float = _ring_radius
	var ry: float = _ring_radius * 0.42
	var center: Vector2 = Vector2(0.0, 6.0)
	var points: PackedVector2Array = PackedVector2Array()
	var segments: int = 24
	for i: int in range(segments + 1):
		var a: float = float(i) * TAU / float(segments)
		points.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	draw_colored_polygon(points, fill_col)
	draw_polyline(points, edge_col, 1.4)

func play_depart(hold_duration: float = 0.28) -> void:
	if _beam_material != null:
		_beam_material.set_shader_parameter("flow_direction", 1.0)
	if particles != null:
		particles.position = Vector2(0.0, 4.0)
		particles.direction = Vector2(0.0, -1.0)
		particles.gravity = Vector2(0.0, -240.0)
		particles.emitting = true

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_method(_set_beam_intensity, 0.0, 1.25, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_beam_width, 0.12, 1.0, 0.09).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_ring_radius, 2.0, ring_max_radius, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_ring_alpha, 0.0, 1.0, 0.09)
	if beam_light != null:
		tween.tween_property(beam_light, "energy", 1.1, 0.09)

	tween.chain().tween_interval(hold_duration)

	tween.chain().set_parallel(true)
	tween.tween_method(_set_beam_width, 1.0, 0.06, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_beam_intensity, 1.25, 0.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_ring_radius, ring_max_radius, 1.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_ring_alpha, 1.0, 0.0, 0.12)
	if beam_light != null:
		tween.tween_property(beam_light, "energy", 0.0, 0.12)

	tween.chain().tween_interval(0.35)
	tween.chain().tween_callback(queue_free)

func play_arrive(hold_duration: float = 0.28) -> void:
	if _beam_material != null:
		_beam_material.set_shader_parameter("flow_direction", -1.0)
	if particles != null:
		particles.position = Vector2(0.0, -48.0)
		particles.direction = Vector2(0.0, 1.0)
		particles.gravity = Vector2(0.0, 260.0)
		particles.emitting = true

	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_method(_set_beam_intensity, 0.0, 1.35, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_beam_width, 0.18, 1.08, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_ring_radius, ring_max_radius * 1.2, ring_max_radius * 0.85, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_ring_alpha, 0.0, 1.0, 0.08)
	if beam_light != null:
		tween.tween_property(beam_light, "energy", 1.2, 0.08)

	tween.chain().tween_interval(hold_duration)

	tween.chain().set_parallel(true)
	tween.tween_method(_set_beam_width, 1.08, 0.05, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_beam_intensity, 1.35, 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_method(_set_ring_radius, ring_max_radius * 0.85, ring_max_radius * 1.35, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_ring_alpha, 1.0, 0.0, 0.14)
	if beam_light != null:
		tween.tween_property(beam_light, "energy", 0.0, 0.14)

	tween.chain().tween_interval(0.35)
	tween.chain().tween_callback(queue_free)

func _set_beam_intensity(value: float) -> void:
	if _beam_material != null:
		_beam_material.set_shader_parameter("intensity", value)

func _set_beam_width(value: float) -> void:
	if _beam_material != null:
		_beam_material.set_shader_parameter("width_scale", value)

func _set_ring_radius(value: float) -> void:
	_ring_radius = value
	queue_redraw()

func _set_ring_alpha(value: float) -> void:
	_ring_alpha = value
	queue_redraw()
