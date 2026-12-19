extends Control

@export_group("Dungeon")
@export var hud: HUD
@export var tile_layer: DungeonManager
@export var floors: Array[DungeonFloor]
@export_group("Transition")
@export var transition: FloorTransition
@export var enemy_layer: Node2D
@export var crosshair_layer: CanvasLayer
@export var player_states: StateMachine

var floor_index: int = 0
var is_transitioning: bool = false

func _ready() -> void:
	MusicManager.play("bgm", "bgm", 1.0, true)
	Main.register_control(self)
	_lock_controls()
	await _load_floor()

func _exit_tree() -> void:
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
	Main.player_room_at = null
	Main.interactions.clear()
	Main.interaction_label.hide()
	Main.signal_interaction_changed.emit(null)
	for child: Node in enemy_layer.get_children():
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
