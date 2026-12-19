class_name GrenadeUtilityBase extends UtilityBase

@export_group("Grenade Settings")
@export var projectile_scene: PackedScene
@export var min_throw_distance: float = 16.0
@export var flight_duration_min: float = 0.22
@export var flight_duration_max: float = 0.52
@export var arc_height_max: float = 34.0


func _ready() -> void:
	aim_mode = AimMode.RANGE_VECTOR
	super._ready()


func on_aim_released(aim_vector: Vector2) -> void:
	super.on_aim_released(aim_vector)
	if not can_use():
		return
	var pull_magnitude: float = clampf(aim_vector.length(), 0.0, 1.0)
	if pull_magnitude < min_aim_deadzone:
		return
	if projectile_scene == null:
		push_error("GrenadeUtilityBase missing projectile_scene on %s" % utility_name)
		return

	var throw_dir: Vector2 = aim_vector.normalized()
	var throw_distance: float = maxf(min_throw_distance, max_throw_distance * pull_magnitude)
	var start_pos: Vector2 = owner_player.global_position
	var target_pos: Vector2 = start_pos + throw_dir * throw_distance
	var flight_time: float = lerpf(flight_duration_min, flight_duration_max, pull_magnitude)
	var arc_height: float = maxf(10.0, arc_height_max * pull_magnitude)

	consume_charge()
	_spawn_grenade_projectile(start_pos, target_pos, flight_time, arc_height)


func _spawn_grenade_projectile(start_pos: Vector2, target_pos: Vector2, flight_time: float, arc_height: float) -> void:
	var proj: Node = projectile_scene.instantiate()
	Main.spawn_node(proj, start_pos, 3)
	if proj is GrenadeProjectileBase:
		var grenade_proj: GrenadeProjectileBase = proj as GrenadeProjectileBase
		grenade_proj.launch(start_pos, target_pos, flight_time, arc_height, owner_player)
	_on_grenade_thrown(start_pos, target_pos)


func _on_grenade_thrown(_start_pos: Vector2, _target_pos: Vector2) -> void:
	pass
