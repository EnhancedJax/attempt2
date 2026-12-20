class_name GrenadeScorchDecal extends Sprite2D

const MAX_ACTIVE_DECALS: int = 48
const DECAL_GROUP: StringName = &"explosion_scorch_decals"

@export_group("Variation")
@export var min_scale: float = 0.92
@export var max_scale: float = 1.16

@export_group("Surrounding Darkening")
@export var darken_halo_sprite: Sprite2D

var _scale_multiplier: float = 1.0
var _darken_radius: float = 84.0
var _darken_strength: float = 0.68


func configure(p_scale_multiplier: float, p_darken_radius: float, p_darken_strength: float) -> void:
	_scale_multiplier = maxf(0.4, p_scale_multiplier)
	_darken_radius = maxf(24.0, p_darken_radius)
	_darken_strength = clampf(p_darken_strength, 0.15, 0.92)
	if is_node_ready():
		_apply_visuals()


func _ready() -> void:
	add_to_group(DECAL_GROUP)
	_enforce_decal_budget()
	z_index = 0
	rotation = randf_range(0.0, TAU)
	_apply_visuals()


func _apply_visuals() -> void:
	var chosen_scale: float = randf_range(min_scale, max_scale) * _scale_multiplier
	scale = Vector2(chosen_scale, chosen_scale)

	if darken_halo_sprite != null:
		# darken_halo.png is 128x128 (radius = 64px at scale 1.0); counter-scale parent scale so radius is exact in world px.
		var halo_scale: float = (_darken_radius / 64.0) / maxf(0.01, chosen_scale)
		darken_halo_sprite.scale = Vector2(halo_scale, halo_scale)
		darken_halo_sprite.modulate = Color(1.0, 1.0, 1.0, _darken_strength)


func _enforce_decal_budget() -> void:
	if not is_inside_tree():
		return
	var existing: Array[Node] = get_tree().get_nodes_in_group(DECAL_GROUP)
	var excess: int = existing.size() - MAX_ACTIVE_DECALS
	for idx: int in range(maxi(0, excess)):
		var old_decal: Node = existing[idx]
		if old_decal != self and is_instance_valid(old_decal):
			old_decal.queue_free()
