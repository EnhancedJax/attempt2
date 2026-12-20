class_name RepulseProjectile extends GrenadeProjectileBase

@export_group("Repulse Settings")
@export var vfx_scene: PackedScene
@export var blast_radius: float = 128.0
@export var min_pull_strength: float = 200.0
@export var max_pull_strength: float = 680.0
@export var pull_distance_multiplier: float = 7.8
@export var pull_damping: float = 5.8
@export var camera_shake_strength: float = 10.0
@export var sound_bank_label: String = "repulse_grenade"

@export_group("Visual References")
@export var core_sprite: AnimatedSprite2D
@export var trail_particles: CPUParticles2D


func _ready() -> void:
	if core_sprite != null and core_sprite.sprite_frames != null and core_sprite.sprite_frames.has_animation(&"pulse"):
		core_sprite.play(&"pulse")


func _on_landed() -> void:
	if trail_particles != null:
		trail_particles.emitting = false
	if core_sprite != null:
		core_sprite.speed_scale = 2.8

	SoundManager.play_at_position_varied(sound_bank_label, "charge", global_position, randf_range(0.95, 1.08), 1.0)

	if visual_root != null:
		var tween: Tween = create_tween()
		tween.tween_property(visual_root, "scale", Vector2(1.22, 0.82), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tween.tween_property(visual_root, "scale", Vector2(0.88, 1.18), maxf(0.05, post_land_fuse - 0.05)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _on_detonate() -> void:
	SoundManager.play_at_position_varied(sound_bank_label, "implode", global_position, randf_range(0.92, 1.08), 1.5)

	if vfx_scene != null:
		var vfx: Node = vfx_scene.instantiate()
		Main.spawn_node(vfx, global_position, 3)

	if Main.camera != null:
		Main.camera.apply_shake(camera_shake_strength)

	_apply_inward_pull()
	queue_free()


func _apply_inward_pull() -> void:
	var targets: Array[EntityBase] = _collect_pull_targets()
	for entity: EntityBase in targets:
		var to_center: Vector2 = global_position - entity.global_position
		var dist: float = to_center.length()
		if dist > blast_radius or dist <= 1.5:
			continue
		var dir_to_center: Vector2 = to_center / dist
		var pull_strength: float = clampf(dist * pull_distance_multiplier, min_pull_strength, max_pull_strength)
		entity.apply_impulse(dir_to_center * pull_strength, pull_damping)


func _collect_pull_targets() -> Array[EntityBase]:
	var targets: Array[EntityBase] = []

	if Main.player != null and is_instance_valid(Main.player) and not Main.player.is_dead:
		targets.append(Main.player)

	var enemy_nodes: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for node: Node in enemy_nodes:
		if not is_instance_valid(node):
			continue
		if node is EntityBase:
			var enemy: EntityBase = node as EntityBase
			if not enemy.is_dead and not targets.has(enemy):
				targets.append(enemy)

	return targets
