class_name ImpulseVfx extends Node2D

@export_group("VFX Settings")
@export var ripple_quad: ColorRect
@export var core_flash: Polygon2D
@export var spark_particles: CPUParticles2D
@export var ripple_duration: float = 0.42
@export var total_lifetime: float = 0.58


func _ready() -> void:
	if ripple_quad != null and ripple_quad.material is ShaderMaterial:
		var mat: ShaderMaterial = ripple_quad.material.duplicate() as ShaderMaterial
		ripple_quad.material = mat
		mat.set_shader_parameter(&"progress", 0.0)
		var ripple_tween: Tween = create_tween()
		ripple_tween.tween_method(_set_ripple_progress.bind(mat), 0.0, 1.0, ripple_duration)

	if core_flash != null:
		core_flash.scale = Vector2(0.35, 0.35)
		core_flash.modulate = Color(0.85, 0.98, 1.0, 0.95)
		var flash_tween: Tween = create_tween()
		flash_tween.set_parallel(true)
		flash_tween.tween_property(core_flash, "scale", Vector2(1.45, 1.45), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		flash_tween.tween_property(core_flash, "modulate:a", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	if spark_particles != null:
		spark_particles.emitting = true

	var cleanup_timer: SceneTreeTimer = get_tree().create_timer(total_lifetime, true)
	cleanup_timer.timeout.connect(queue_free)


func _set_ripple_progress(value: float, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"progress", value)
