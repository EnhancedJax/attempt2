class_name GrenadeScorchDecal extends Sprite2D

@export_group("Variation")
@export var min_scale: float = 0.92
@export var max_scale: float = 1.16


func _ready() -> void:
	z_index = 0
	rotation = randf_range(0.0, TAU)
	var chosen_scale: float = randf_range(min_scale, max_scale)
	scale = Vector2(chosen_scale, chosen_scale)
