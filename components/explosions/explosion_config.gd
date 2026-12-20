class_name ExplosionConfig extends Resource

@export_group("Blast")
@export var blast_radius: float = 80.0
@export var point_blank_radius: float = 16.0
@export var max_damage: int = 20
@export var min_damage: int = 10
@export var knockback_strength: float = 260.0
@export var knockback_damping: float = 7.5

@export_group("Juice & Impact")
@export var camera_shake_strength: float = 14.0
@export var impact_frame_duration: float = 0.03
@export var scorch_scale: float = 1.0
@export var darken_radius: float = 84.0
@export var darken_strength: float = 0.68

@export_group("Effects & Audio")
@export var vfx_scene: PackedScene = null
@export var scorch_decal_scene: PackedScene = null
@export var sound_bank: String = ""
@export var sound_event: String = "explode"
@export var secondary_sound_event: String = ""
@export var secondary_sound_volume_db: float = -2.0
