class_name RepulseVfx extends Node2D

@export_group("VFX Nodes")
@export var ripple_rect: ColorRect
@export var inward_sparks: CPUParticles2D
@export var core_flash: CPUParticles2D

@export_group("Timing")
@export var ripple_duration: float = 0.45
@export var core_flash_delay: float = 0.14
@export var total_lifetime: float = 0.58

var _ripple_material: ShaderMaterial = null
var _elapsed: float = 0.0
var _core_triggered: bool = false


func _ready() -> void:
	if ripple_rect != null and ripple_rect.material is ShaderMaterial:
		var source_mat: ShaderMaterial = ripple_rect.material as ShaderMaterial
		_ripple_material = source_mat.duplicate() as ShaderMaterial
		ripple_rect.material = _ripple_material
		_ripple_material.set_shader_parameter(&"progress", 0.0)

	if inward_sparks != null:
		inward_sparks.restart()
		inward_sparks.emitting = true


func _process(delta: float) -> void:
	_elapsed += delta

	if _ripple_material != null:
		var t: float = clampf(_elapsed / maxf(0.01, ripple_duration), 0.0, 1.0)
		_ripple_material.set_shader_parameter(&"progress", t)

	if not _core_triggered and _elapsed >= core_flash_delay:
		_core_triggered = true
		if core_flash != null:
			core_flash.restart()
			core_flash.emitting = true

	if _elapsed >= total_lifetime:
		queue_free()
