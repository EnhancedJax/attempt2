class_name ReviveShockwave
extends Node2D

const COLOR_GOLD: Color = Color(1.0, 0.86, 0.34, 1.0)
const COLOR_CYAN: Color = Color(0.36, 0.94, 1.0, 1.0)
const COLOR_WHITE: Color = Color(1.0, 0.98, 0.90, 1.0)

var _elapsed: float = 0.0
var _duration: float = 0.68
var _max_radius: float = 112.0
var _ring_particles: CPUParticles2D = null
var _rising_particles: CPUParticles2D = null


func _ready() -> void:
	z_index = 12
	_spawn_particles()


func play(max_radius: float = 112.0, duration: float = 0.68) -> void:
	_max_radius = max_radius
	_duration = maxf(0.2, duration)
	_elapsed = 0.0
	if _ring_particles != null:
		_ring_particles.restart()
		_ring_particles.emitting = true
	if _rising_particles != null:
		_rising_particles.restart()
		_rising_particles.emitting = true


func _process(delta: float) -> void:
	_elapsed += delta
	queue_redraw()
	if _elapsed >= _duration + 0.55:
		queue_free()


func _draw() -> void:
	if _elapsed >= _duration:
		return
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var outer_r: float = lerpf(6.0, _max_radius, ease_out)
	var inner_r: float = lerpf(2.0, _max_radius * 0.72, ease_out)
	var fade: float = 1.0 - smoothstep(0.18, 1.0, t)

	# Soft inner flash bloom
	if t < 0.35:
		var flash_a: float = (1.0 - t / 0.35) * 0.45
		draw_circle(Vector2.ZERO, lerpf(10.0, 34.0, t / 0.35), Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, flash_a))

	# Outer radiant gold shockwave ring
	draw_arc(Vector2.ZERO, outer_r, 0.0, TAU, 40, Color(COLOR_GOLD.r, COLOR_GOLD.g, COLOR_GOLD.b, fade * 0.95), lerpf(4.5, 1.0, t), false)
	# Bright white core line
	draw_arc(Vector2.ZERO, outer_r * 0.96, 0.0, TAU, 40, Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, fade * 0.75), lerpf(2.0, 0.5, t), false)
	# Trailing cyan tech ring
	draw_arc(Vector2.ZERO, inner_r, 0.0, TAU, 32, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, fade * 0.85), lerpf(3.0, 0.8, t), false)

	# Starburst rays pulsing outward briefly
	if t < 0.45:
		var ray_alpha: float = (1.0 - t / 0.45) * 0.85
		for i: int in range(8):
			var ang: float = float(i) * (TAU / 8.0) + t * 0.6
			var p0: Vector2 = Vector2.from_angle(ang) * (6.0 + outer_r * 0.25)
			var p1: Vector2 = Vector2.from_angle(ang) * (outer_r * 0.88)
			var col: Color = COLOR_GOLD if i % 2 == 0 else COLOR_CYAN
			draw_line(p0, p1, Color(col.r, col.g, col.b, ray_alpha), 1.4)


func _spawn_particles() -> void:
	# Radial sparkle burst
	_ring_particles = CPUParticles2D.new()
	_ring_particles.one_shot = true
	_ring_particles.explosiveness = 0.88
	_ring_particles.amount = 34
	_ring_particles.lifetime = 0.65
	_ring_particles.spread = 180.0
	_ring_particles.initial_velocity_min = 48.0
	_ring_particles.initial_velocity_max = 128.0
	_ring_particles.damping_min = 90.0
	_ring_particles.damping_max = 150.0
	_ring_particles.scale_amount_min = 1.5
	_ring_particles.scale_amount_max = 3.2
	_ring_particles.gravity = Vector2(0.0, -24.0)
	var burst_grad: Gradient = Gradient.new()
	burst_grad.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	burst_grad.colors = PackedColorArray([COLOR_WHITE, COLOR_GOLD, Color(COLOR_CYAN.r, COLOR_CYAN.g, COLOR_CYAN.b, 0.0)])
	_ring_particles.color_ramp = burst_grad
	add_child(_ring_particles)

	# Rising golden-cyan shimmer motes around the player
	_rising_particles = CPUParticles2D.new()
	_rising_particles.one_shot = true
	_rising_particles.explosiveness = 0.25
	_rising_particles.amount = 24
	_rising_particles.lifetime = 0.85
	_rising_particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_rising_particles.emission_rect_extents = Vector2(16.0, 10.0)
	_rising_particles.direction = Vector2(0.0, -1.0)
	_rising_particles.spread = 22.0
	_rising_particles.initial_velocity_min = 24.0
	_rising_particles.initial_velocity_max = 56.0
	_rising_particles.scale_amount_min = 1.2
	_rising_particles.scale_amount_max = 2.6
	_rising_particles.gravity = Vector2(0.0, -14.0)
	var rise_grad: Gradient = Gradient.new()
	rise_grad.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	rise_grad.colors = PackedColorArray([COLOR_CYAN, COLOR_GOLD, Color(COLOR_WHITE.r, COLOR_WHITE.g, COLOR_WHITE.b, 0.0)])
	_rising_particles.color_ramp = rise_grad
	add_child(_rising_particles)
