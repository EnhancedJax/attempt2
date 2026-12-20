class_name PatternCircle
extends BulletSpawnPattern

@export_group("Circle pattern")
## Radial distance from the spawner center where each ring bullet spawns.
@export var spawn_radius: float = 0.0
## Base angular offset in degrees applied to the ring.
@export var angle_offset_deg: float = 0.0
## Alternate half-step angular offset on consecutive casts so rings weave.
@export var alternate_half_step: bool = true
