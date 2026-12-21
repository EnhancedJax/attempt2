extends Control

@export_group("Dungeon")
@export var hud: HUD
@export var world_root: Node2D
@export var game_viewport: SubViewport
@export var tile_layer: DungeonManager
## Listener in the root viewport so SoundManager's 2D pool tracks the SubViewport camera.
@export var audio_listener: AudioListener2D
@export var floors: Array[DungeonFloor]
@export_group("Transition")
@export var transition: FloorTransition
@export var enemy_layer: Node2D
@export var crosshair_layer: CanvasLayer
@export var player_states: StateMachine
@export var game_over_overlay: GameOverOverlay

const TELEPORT_BEAM_SCENE: PackedScene = preload("res://scenes/misc/teleport_beam.tscn")
const TELEPORT_DIGITALIZE_SHADER: Shader = preload("res://entities/player/teleport_digitalize.gdshader")
const REVIVE_KNOCKBACK_RADIUS: float = 136.0
const REVIVE_KNOCKBACK_IMPULSE: float = 340.0
const REVIVE_INVINCIBILITY_DURATION: float = 2.5

var floor_index: int = 0
var is_transitioning: bool = false

func _ready() -> void:
	MusicManager.play("bgm", "bgm", 1.0, true)
	Main.register_world_root(world_root)
	Main.register_control(self)
	Main.signal_teleport_requested.connect(_on_teleport_requested)
	if is_instance_valid(Main.player) and not Main.player.signal_player_death.is_connected(_on_player_death):
		Main.player.signal_player_death.connect(_on_player_death)
	if game_over_overlay != null:
		game_over_overlay.signal_revive_commit.connect(_on_revive_commit)
		game_over_overlay.signal_replay_requested.connect(_on_replay_requested)
		game_over_overlay.signal_main_menu_requested.connect(_on_main_menu_requested)
	if audio_listener != null:
		audio_listener.make_current()
		_sync_audio_listener()
	_lock_controls()
	await _load_floor()

func _process(delta: float) -> void:
	_sync_audio_listener()
	if not is_transitioning:
		Main.tick_run_time(delta)

func _sync_audio_listener() -> void:
	if audio_listener == null:
		return
	if is_instance_valid(Main.camera):
		audio_listener.global_position = Main.camera.get_screen_center_position()
	elif is_instance_valid(Main.player):
		audio_listener.global_position = Main.player.global_position

func _exit_tree() -> void:
	if Main.signal_teleport_requested.is_connected(_on_teleport_requested):
		Main.signal_teleport_requested.disconnect(_on_teleport_requested)
	if is_instance_valid(Main.player) and Main.player.signal_player_death.is_connected(_on_player_death):
		Main.player.signal_player_death.disconnect(_on_player_death)
	if Main.control == self:
		Main.reset_game_state()

func _lock_controls() -> void:
	is_transitioning = true
	Main.set_process(false)
	crosshair_layer.hide()
	var player: Player = Main.player
	player_states.on_child_transition(player_states.current_state, "Idle")
	player_states.process_mode = Node.PROCESS_MODE_DISABLED
	player.set_process(false)
	player.velocity = Vector2.ZERO
	player.extra_velocity = Vector2.ZERO
	player.impulse_velocity = Vector2.ZERO
	player.cancel_active_utility()
	player.is_just_pressed_fire = false
	player.is_holding_down_fire = false
	for weapon: WeaponBase in player.weapon_nodes:
		if weapon and weapon.bullet_spawner:
			weapon.bullet_spawner.cancel_pending_shots()
	player.weapon_node.hide()
	player._hurtbox.set_deferred("monitoring", false)
	Main.camera.set_process(false)
	Main.camera.focusing_boss = null
	Main.camera.current_enemy_offset = Vector2.ZERO
	Main.camera.shake_strength = 0.0
	Main.camera.offset = Vector2.ZERO
	Main.player_autoaim_target = null
	Main.player_autoaim_previous_target = null
	Main.player_secondary_autoaim_target = null
	Main.player_camera_enemy_target = null

func _restore_controls() -> void:
	Main.player.weapon_node.show()
	Main.player._hurtbox.monitoring = true
	Main.player.set_process(true)
	player_states.process_mode = Node.PROCESS_MODE_INHERIT
	Main.camera.set_process(true)
	crosshair_layer.show()
	Main.set_process(true)
	is_transitioning = false

func _walk_to(target: Vector2, duration: float) -> void:
	Main.player.animatedSprite2D.play("walk")
	var tween: Tween = create_tween()
	tween.tween_property(Main.player, "global_position", target, duration)
	await tween.finished
	Main.player.animatedSprite2D.play("idle")

func _on_boarded(lift: Elevator) -> void:
	if is_transitioning or Main.player.is_dead:
		return
	_lock_controls()
	await _walk_to(lift.cabin_center, 0.18)
	await lift.close()
	Main.player.hide()
	await lift.drop()
	await transition.fade(1.0)
	floor_index += 1
	await _load_floor()

func _load_floor() -> void:
	transition.set_loading(true)
	Main.player.hide()
	Main.player.process_mode = Node.PROCESS_MODE_DISABLED
	_clear_floor()
	await get_tree().process_frame
	var floor_data: DungeonFloor = floors[floor_index % floors.size()]
	await tile_layer.generate(floor_data)
	await _setup_rooms(floor_data)

func _clear_floor() -> void:
	hud.minimap_generator.clear_floor()
	hud.clear_full_map()
	Main.player_room_at = null
	Main.interactions.clear()
	Main.interaction_label.hide()
	Main.signal_interaction_changed.emit(null)
	for child: Node in enemy_layer.get_children():
		child.queue_free()
	var ground_layer: Node = world_root.get_node_or_null("GroundLayer")
	if ground_layer != null:
		for child: Node in ground_layer.get_children():
			child.queue_free()
	tile_layer.clear_floor()

func _setup_rooms(floor_data: DungeonFloor) -> void:
	var entrance: RoomBase = tile_layer.room_scenes[0]
	var boss: RoomBase
	var exit_lift: Elevator
	for room: RoomBase in tile_layer.room_scenes:
		match room.room_data.room_type:
			Dungen.RoomType.BOSS:
				boss = room
			Dungen.RoomType.EXIT:
				exit_lift = room.elevator
	boss.signal_room_cleared.connect(exit_lift.open_for_boarding, CONNECT_ONE_SHOT)
	exit_lift.signal_boarded.connect(_on_boarded)
	await _arrive(entrance, floor_data.floor_name)

func _arrive(entrance: RoomBase, floor_name: String) -> void:
	Main.player.process_mode = Node.PROCESS_MODE_INHERIT
	Main.player.global_position = entrance.elevator.cabin_center
	Main.camera.reset_smoothing()
	entrance.room_state = 2
	Main._on_player_room_entered(0, entrance)
	transition.set_loading(false)
	entrance.elevator.prepare_arrival()
	await transition.fade(0.0)
	await entrance.elevator.arrive()
	Main.player.show()
	await entrance.elevator.open()
	Main.show_title_ui(floor_name)
	await _walk_to(entrance.elevator.cabin_center + Vector2.DOWN * 36, 0.48)
	await entrance.elevator.close()
	_restore_controls()

func _on_teleport_requested(room_id: int) -> void:
	if is_transitioning or Main.is_paused or Main.is_in_battle():
		return
	if not is_instance_valid(Main.player) or Main.player.is_dead:
		return
	if room_id < 0 or room_id >= tile_layer.room_scenes.size():
		return
	var target_room: RoomBase = tile_layer.room_scenes[room_id]
	if not is_instance_valid(target_room) or target_room.room_state != 2 or target_room == Main.player_room_at:
		return

	hud.close_full_map()
	_lock_controls()
	Main.interactions.clear()
	if is_instance_valid(Main.interaction_label):
		Main.interaction_label.hide()
	Main.signal_interaction_changed.emit(null)

	var player: Player = Main.player
	var sprite: AnimatedSprite2D = player.animatedSprite2D
	var original_material: Material = sprite.material
	var digi_material: ShaderMaterial = ShaderMaterial.new()
	digi_material.shader = TELEPORT_DIGITALIZE_SHADER
	digi_material.set_shader_parameter("progress", 0.0)
	digi_material.set_shader_parameter("direction", 1.0)
	sprite.material = digi_material
	sprite.play("idle")

	# Phase 1: Depart beam + digitalize dissolve
	var depart_beam: TeleportBeam = TELEPORT_BEAM_SCENE.instantiate() as TeleportBeam
	enemy_layer.add_child(depart_beam)
	depart_beam.global_position = player.global_position
	depart_beam.play_depart(0.28)
	Main.camera.apply_shake(5.0)

	var depart_tween: Tween = create_tween()
	depart_tween.tween_property(digi_material, "shader_parameter/progress", 1.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	await depart_tween.finished

	if not is_instance_valid(player) or not is_instance_valid(target_room):
		return
	sprite.visible = false
	await get_tree().create_timer(0.10).timeout
	if not is_instance_valid(player) or not is_instance_valid(target_room):
		return

	# Phase 2: Switch active room, place player on safe tile, snap camera
	Main._on_player_room_entered(room_id, target_room)
	target_room.ensure_revealed_immediate()
	var dest_pos: Vector2 = target_room.get_teleport_position()
	player.global_position = dest_pos
	Main.camera.reset_smoothing()

	# Phase 3: Arrive beam + rematerialize
	var arrive_beam: TeleportBeam = TELEPORT_BEAM_SCENE.instantiate() as TeleportBeam
	enemy_layer.add_child(arrive_beam)
	arrive_beam.global_position = dest_pos
	arrive_beam.play_arrive(0.28)

	await get_tree().create_timer(0.06).timeout
	if not is_instance_valid(player):
		return
	digi_material.set_shader_parameter("direction", -1.0)
	digi_material.set_shader_parameter("progress", 1.0)
	sprite.visible = true

	var arrive_tween: Tween = create_tween()
	arrive_tween.tween_property(digi_material, "shader_parameter/progress", 0.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await arrive_tween.finished

	if not is_instance_valid(player):
		return
	Main.camera.apply_shake(4.0)
	await get_tree().create_timer(0.08).timeout
	if not is_instance_valid(player):
		return

	sprite.material = original_material
	_restore_controls()


func _on_player_death() -> void:
	if Main.is_game_over or game_over_overlay == null or not is_instance_valid(Main.player):
		return
	Main.is_game_over = true

	# Immediately hide all HUD elements, touch controls, crosshair, and world interaction label.
	if hud != null:
		hud.close_full_map()
		hud.reset_touch_controls()
		hud.visible = false
	if crosshair_layer != null:
		crosshair_layer.visible = false
	if is_instance_valid(Main.interaction_label):
		Main.interaction_label.visible = false

	var drop_items: Array[DeathDropItem] = Main.player.collect_death_drop_items()

	# Freeze the arena immediately with a brief dramatic hit-stop before starting the digitalize wipe.
	Main.set_paused(true)
	if MusicManager.is_playing():
		MusicManager.stop(0.85)

	await get_tree().create_timer(0.08, true, false, true).timeout
	if not is_instance_valid(self) or not is_instance_valid(Main.player):
		return

	# Hide world player sprite so GameOverOverlay's crisp corpse proxy owns the spotlight stage.
	if Main.player.animatedSprite2D != null:
		Main.player.animatedSprite2D.visible = false

	game_over_overlay.start_death_sequence(Main.player, Main.run_stats, drop_items)


func _on_revive_commit() -> void:
	if not is_instance_valid(Main.player):
		return

	_clear_active_enemy_bullets()
	_knockback_nearby_enemies(Main.player.global_position)

	var shockwave: ReviveShockwave = ReviveShockwave.new()
	if is_instance_valid(enemy_layer):
		enemy_layer.add_child(shockwave)
	else:
		world_root.add_child(shockwave)
	shockwave.global_position = Main.player.global_position
	shockwave.play(REVIVE_KNOCKBACK_RADIUS * 0.9, 0.72)

	Main.player.revive(REVIVE_INVINCIBILITY_DURATION)
	Main.set_paused(false)
	Main.is_game_over = false

	if hud != null:
		hud.visible = true
	if crosshair_layer != null:
		crosshair_layer.visible = true
	if is_instance_valid(Main.camera):
		Main.camera.apply_shake(10.0)

	_resume_bgm_after_revive()


func _clear_active_enemy_bullets() -> void:
	var enemy_bullets: Array[Node] = get_tree().get_nodes_in_group("enemy_bullet")
	for bullet_node: Node in enemy_bullets:
		if not is_instance_valid(bullet_node):
			continue
		if bullet_node is Bullet:
			(bullet_node as Bullet).force_clear()
		else:
			bullet_node.queue_free()


func _knockback_nearby_enemies(origin: Vector2) -> void:
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for node: Node in enemies:
		if not is_instance_valid(node) or not (node is EntityBase):
			continue
		var enemy: EntityBase = node as EntityBase
		if enemy.is_dead:
			continue
		var offset: Vector2 = enemy.global_position - origin
		var dist: float = offset.length()
		if dist > REVIVE_KNOCKBACK_RADIUS:
			continue
		var dir: Vector2 = offset.normalized() if dist > 0.001 else Vector2.RIGHT
		var falloff: float = lerpf(1.0, 0.45, clampf(dist / REVIVE_KNOCKBACK_RADIUS, 0.0, 1.0))
		enemy.apply_impulse(dir * REVIVE_KNOCKBACK_IMPULSE * falloff, 7.5)


func _resume_bgm_after_revive() -> void:
	var has_living_boss: bool = false
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for node: Node in enemies:
		if is_instance_valid(node) and node is BossBase and not (node as BossBase).is_dead:
			has_living_boss = true
			break
	var track_name: String = "boss" if has_living_boss else "bgm"
	MusicManager.play("bgm", track_name, 0.9, true)


func _on_replay_requested() -> void:
	Main.set_paused(false)
	Main.is_game_over = false
	Router.reload_game()


func _on_main_menu_requested() -> void:
	Main.set_paused(false)
	Main.is_game_over = false
	if MusicManager.is_playing():
		MusicManager.stop(0.35)
	Router.navigate("/main_menu")
