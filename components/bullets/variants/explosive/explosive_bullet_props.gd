class_name ExplosiveBulletProps
extends ProjectileBulletProps

@export_group("Explosion")
@export var explosion_radius: float = 52.0
@export var point_blank_radius: float = 28.0
@export var explosion_damage: int = 5
@export var explosion_min_damage: int = 3
@export var explosion_knockback: float = 220.0
@export var camera_shake: float = 10.0
@export var impact_frame_duration: float = 0.0
@export var vfx_intensity: float = 1.0

@export_group("Impact Darkening")
@export var scorch_scale: float = 0.95
@export var darken_radius: float = 60.0
@export var darken_strength: float = 0.68

@export_group("Flight & Trail")
## Optional forward acceleration (e.g. for rockets).
@export var acceleration: float = 0.0
## Maximum speed clamp when acceleration > 0.
@export var max_speed: float = 500.0
@export var has_smoke_trail: bool = true
@export var trail_color_start: Color = Color(1.0, 0.72, 0.25, 0.95)
@export var trail_color_end: Color = Color(0.28, 0.24, 0.26, 0.0)

@export_group("Audio")
@export var explosion_sound_bank: String = ""
@export var explosion_sound_event: String = "explode"


func _init() -> void:
	bullet_scene = load("res://components/bullets/variants/explosive/explosive_bullet.tscn") as PackedScene


func to_explosion_config() -> ExplosionConfig:
	var config: ExplosionConfig = ExplosionConfig.new()
	config.blast_radius = explosion_radius
	config.point_blank_radius = point_blank_radius
	config.max_damage = explosion_damage
	config.min_damage = explosion_min_damage
	config.knockback_strength = explosion_knockback
	config.knockback_damping = 7.5
	config.camera_shake_strength = camera_shake
	config.impact_frame_duration = impact_frame_duration
	config.scorch_scale = scorch_scale
	config.darken_radius = darken_radius
	config.darken_strength = darken_strength
	config.sound_bank = explosion_sound_bank
	config.sound_event = explosion_sound_event
	return config
