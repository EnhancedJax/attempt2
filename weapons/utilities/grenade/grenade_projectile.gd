class_name FragGrenadeProjectile extends GrenadeProjectileBase

@export_group("Explosion Settings")
@export var blast_radius: float = 80.0
@export var point_blank_radius: float = 16.0
@export var max_damage: int = 20
@export var min_damage: int = 10
@export var knockback_strength: float = 260.0
@export var camera_shake_strength: float = 14.0
@export var impact_frame_duration: float = 0.03

@export_group("Effects")
@export var vfx_scene: PackedScene
@export var scorch_decal_scene: PackedScene
@export var sprite_node: Sprite2D

var _flash_accum: float = 0.0


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _has_landed and not _has_detonated and sprite_node != null:
		_flash_accum += delta
		var pulse: float = 0.5 + 0.5 * sin(_flash_accum * 55.0)
		sprite_node.modulate = Color(1.0 + pulse * 1.4, 1.0 - pulse * 0.45, 1.0 - pulse * 0.45, 1.0)


func _on_landed() -> void:
	if visual_root != null:
		visual_root.scale = Vector2(1.18, 0.82)
		var tween: Tween = create_tween()
		tween.tween_property(visual_root, "scale", Vector2.ONE, 0.1)


func _on_detonate() -> void:
	var config: ExplosionConfig = ExplosionConfig.new()
	config.blast_radius = blast_radius
	config.point_blank_radius = point_blank_radius
	config.max_damage = max_damage
	config.min_damage = min_damage
	config.knockback_strength = knockback_strength
	config.knockback_damping = 7.5
	config.camera_shake_strength = camera_shake_strength
	config.impact_frame_duration = impact_frame_duration
	config.scorch_scale = 1.0
	config.darken_radius = blast_radius * 1.08
	config.darken_strength = 0.68
	config.vfx_scene = vfx_scene
	config.scorch_decal_scene = scorch_decal_scene
	config.sound_bank = "grenade"
	config.sound_event = "explode"
	config.secondary_sound_event = "debris"
	config.secondary_sound_volume_db = -2.0

	ExplosionSystem.detonate(self, global_position, config, owner_player, Vector2.RIGHT)
	queue_free()
