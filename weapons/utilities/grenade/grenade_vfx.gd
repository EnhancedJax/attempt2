class_name GrenadeExplosionVfx extends Node2D

const BASE_BLAST_RADIUS: float = 80.0

@export_group("Explosion Timing")
@export var blast_radius: float = 80.0
@export var flash_duration: float = 0.28
@export var total_lifetime: float = 1.05

@export_group("Particle Nodes")
@export var smoke_particles: CPUParticles2D
@export var ember_particles: CPUParticles2D
@export var dust_particles: CPUParticles2D

var _elapsed: float = 0.0
var _radius_scale: float = 1.0


func configure(p_blast_radius: float) -> void:
	blast_radius = maxf(20.0, p_blast_radius)
	_radius_scale = clampf(blast_radius / BASE_BLAST_RADIUS, 0.55, 1.85)
	if is_node_ready():
		_apply_particle_scaling()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 20
	_radius_scale = clampf(blast_radius / BASE_BLAST_RADIUS, 0.55, 1.85)
	_apply_particle_scaling()
	if smoke_particles != null:
		smoke_particles.emitting = true
	if ember_particles != null:
		ember_particles.emitting = true
	if dust_particles != null:
		dust_particles.emitting = true
	queue_redraw()


func _apply_particle_scaling() -> void:
	if is_equal_approx(_radius_scale, 1.0):
		return
	if smoke_particles != null:
		smoke_particles.emission_sphere_radius = 14.0 * _radius_scale
		smoke_particles.initial_velocity_min = 24.0 * _radius_scale
		smoke_particles.initial_velocity_max = 95.0 * _radius_scale
		smoke_particles.scale_amount_min = 5.0 * clampf(_radius_scale, 0.7, 1.35)
		smoke_particles.scale_amount_max = 12.0 * clampf(_radius_scale, 0.7, 1.35)
	if ember_particles != null:
		ember_particles.emission_sphere_radius = 6.0 * _radius_scale
		ember_particles.initial_velocity_min = 85.0 * _radius_scale
		ember_particles.initial_velocity_max = 220.0 * _radius_scale
	if dust_particles != null:
		dust_particles.emission_sphere_radius = 10.0 * _radius_scale
		dust_particles.initial_velocity_min = 45.0 * _radius_scale
		dust_particles.initial_velocity_max = 145.0 * _radius_scale


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed <= flash_duration + 0.05:
		queue_redraw()
	if _elapsed >= total_lifetime:
		queue_free()


func _draw() -> void:
	if _elapsed >= flash_duration:
		return

	var t: float = clampf(_elapsed / maxf(0.01, flash_duration), 0.0, 1.0)
	var ease_out: float = 1.0 - pow(1.0 - t, 3.0)
	var fade: float = 1.0 - t

	# Expanding fiery core flash (bright white-yellow -> deep orange-red)
	if t < 0.65:
		var core_t: float = clampf(t / 0.65, 0.0, 1.0)
		var core_radius: float = lerpf(8.0, blast_radius * 0.62, 1.0 - pow(1.0 - core_t, 2.0))
		var core_alpha: float = (1.0 - core_t) * 0.9
		var outer_fire: Color = Color(1.0, 0.38, 0.08, core_alpha * 0.75)
		draw_circle(Vector2.ZERO, core_radius, outer_fire)

		var inner_radius: float = core_radius * (1.0 - core_t * 0.45)
		var inner_fire: Color = Color(1.0, 0.94, 0.65, (1.0 - core_t) * 0.95)
		draw_circle(Vector2.ZERO, inner_radius, inner_fire)

	# Primary outer orange-red shockwave ring reaching full blast_radius
	var ring_radius: float = lerpf(10.0, blast_radius, ease_out)
	var ring_width: float = maxf(1.5, lerpf(9.0, 1.5, t))
	var ring_color: Color = Color(1.0, lerpf(0.72, 0.22, t), 0.08, fade * 0.92)
	draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 48, ring_color, ring_width, false)

	# Secondary inner hot-yellow pressure ring
	if t < 0.8:
		var inner_ring_t: float = clampf(t / 0.8, 0.0, 1.0)
		var inner_ring_radius: float = lerpf(6.0, blast_radius * 0.78, 1.0 - pow(1.0 - inner_ring_t, 2.5))
		var inner_ring_width: float = maxf(1.0, lerpf(5.0, 1.0, inner_ring_t))
		var inner_ring_color: Color = Color(1.0, 0.9, 0.45, (1.0 - inner_ring_t) * 0.8)
		draw_arc(Vector2.ZERO, inner_ring_radius, 0.0, TAU, 36, inner_ring_color, inner_ring_width, false)
