extends Node2D

var player : Player
var camera : PlayerCamera
var hud : HUD
var interaction_label : InteractionLabel
var control : Control
var world_root : Node2D = null
var dungeon_manager : DungeonManager = null

var player_autoaim_target : Node2D = null
var player_autoaim_previous_target : Node2D = null
var player_secondary_autoaim_target : Node2D = null
var player_camera_enemy_target : Node2D = null
var interactions: Array[Interaction]
var is_paused: bool = false
const ENEMY_SWITCH_MINIMUM_DISTANCE = 64
var player_room_at: RoomBase = null

var coins: int = 0
var IS_DEBUG_MODE: bool = false
var is_game_over: bool = false
var run_stats: RunStats = RunStats.new()
var ad_service: AdService = AdService.new()
var _base_viewport_size: Vector2i = Vector2i.ZERO
var _last_enemy_fire_time_ms: int = 0
var _last_enemy_shooter_id: int = 0
var _shell_floor_manager: ShellFloorManager = null

signal signal_player_equipped_weapon(node: Node2D)
signal signal_player_landed_hit()
signal signal_interaction_changed(interaction: Interaction)
signal signal_player_entered_room(room: RoomBase)
signal signal_player_room_changed(room: RoomBase)
signal signal_player_room_cleared()

signal signal_r_control()
signal signal_r_hud()

signal signal_reactive_setting_updated(setting: ggsSetting, value: Variant)
signal signal_debug_mode_changed(value: bool)
signal signal_teleport_requested(room_id: int)

func _ready() -> void:
	_base_viewport_size = Vector2i(
		int(ProjectSettings.get_setting("display/window/size/viewport_width")),
		int(ProjectSettings.get_setting("display/window/size/viewport_height"))
	)
	var root_window: Window = get_tree().root
	root_window.size_changed.connect(_on_window_size_changed)
	_on_window_size_changed()

func _process(_delta: float) -> void:
	_update_player_autoaim_target()
	if Input.is_action_just_pressed("menu"):
		if is_game_over or (is_instance_valid(player) and player.is_dead):
			return
		if hud != null and hud.is_full_map_open():
			hud.close_full_map()
		else:
			Router.navigate('pause')
	if Input.is_action_just_pressed("dev") and is_instance_valid(player):
		# PickupManager.spawn_weapon(player.global_position)
		PickupManager.spawn_heart(player.global_position, true, true)
	if Input.is_action_just_pressed("dev_debug"):
		IS_DEBUG_MODE = !IS_DEBUG_MODE
		signal_debug_mode_changed.emit()

# /* ------------ Registers ----------- */

func register_hud(h : HUD) -> void:
	hud = h
	update_health_ui()
	signal_r_hud.emit()

func register_player(p : Player) -> void:
	player = p

func register_camera(c : PlayerCamera) -> void:
	camera = c

func register_interaction_label(l : InteractionLabel) -> void:
	interaction_label = l

func register_control(c : Control) -> void:
	control = c
	signal_r_control.emit()

func register_world_root(w : Node2D) -> void:
	world_root = w

func register_dungeon_manager(dm : DungeonManager) -> void:
	dungeon_manager = dm

func register_boss(boss: BossBase) -> void:
	hud.register_boss(boss)

func deregister_boss(boss: BossBase) -> void:
	camera.focus_boss(boss)
	hud.deregister_boss(boss)
	var bullets = get_tree().get_nodes_in_group("bullet")
	for b in bullets:
		b.handle_hit()

func register_interaction(i: Interaction):
	print('[Interaction] register: "%s" at %s' % [i.label, i.label_position])
	interactions.push_front(i)
	interaction_label.display(i.label, i.label_position, i.price)
	signal_interaction_changed.emit(i)

func reregister_interaction(i: Interaction):
	print('[Interaction] reregister: "%s" at %s' % [i.label, i.label_position])
	interaction_label.remove()
	signal_interaction_changed.emit(i)

func deregister_interaction(i: Interaction):
	print('[Interaction] deregister: "%s" at %s' % [i.label, i.label_position])
	var index = 0
	for interaction in interactions:
		if interaction == i:
			break
		index += 1
	interactions.pop_at(index)
	if interactions.size() > 0:
		signal_interaction_changed.emit(interactions[0])
		interaction_label.display(interactions[0].label, interactions[0].label_position)
	else:
		interaction_label.visible = false
		signal_interaction_changed.emit(null)

func call_topmost_interaction() -> void:
	var i = interactions[0]
	if i.price != -1:
		if coins < i.price:
			interaction_label.shake()
			return
		update_coins(-i.price)
	assert(i.callable.get_argument_count() == 2, "Interaction callable must have a InteractionSource argument and an integer params argument.")
	i.callable.call(i.source, i.source.i_params)

# /* ------------- Methods ------------ */

func update_health_ui() -> void:
	if player:
		var health_component = player._health
		hud.update_health(health_component.health, health_component.MAX_HEALTH)

func update_equipped_weapon_ui(weapon: Lookup.WeaponType) -> void:
	if player and weapon and hud:
		hud.update_equipped_weapon(weapon)

func update_equipped_utility_ui(utility: Lookup.UtilityType) -> void:
	if player and utility and hud:
		hud.update_equipped_utility(utility)

func update_utility_charges_ui(current: int, maximum: int, refill_progress: float) -> void:
	if hud:
		hud.update_utility_charges(current, maximum, refill_progress)

func update_utility_secondary_ui(is_secondary: bool, action_label: String) -> void:
	if hud:
		hud.update_utility_secondary(is_secondary, action_label)

func update_utility_cooldown_ui(remaining: float, duration: float) -> void:
	if hud:
		hud.update_utility_cooldown(remaining, duration)

func show_title_ui(str: String):
	hud.show_title(str)

func update_coins(amount: int) -> void:
	coins += amount
	if amount > 0:
		run_stats.record_coins_gained(amount)
	if hud != null:
		hud.update_coins(coins)


func record_enemy_killed() -> void:
	run_stats.record_enemy_killed()


func record_bullet_shot(count: int = 1) -> void:
	run_stats.record_bullet_shot(count)


func record_player_death_cause(cause: DeathCause) -> void:
	run_stats.set_death_cause(cause)


func tick_run_time(delta: float) -> void:
	if is_paused or is_game_over:
		return
	if is_instance_valid(player) and player.is_dead:
		return
	run_stats.tick_time(delta)

func update_shield_ui(is_active: bool) -> void:
	hud.update_shield(is_active)

func update_ammo_ui(count: int, max_mag: int, reserve: int = -1, max_ammo: int = -1) -> void:
	if hud:
		hud.update_ammo(count, max_mag, reserve, max_ammo)

func _on_player_room_entered(id: int, room: RoomBase) -> void:
	if room != player_room_at:
		signal_player_room_changed.emit(room)
	player_room_at = room
	signal_player_entered_room.emit(room)
	if hud:
		hud.update_minimap(id)

func _on_player_room_cleared() -> void:
	signal_player_room_cleared.emit()

func is_in_battle() -> bool:
	if player_room_at != null and player_room_at.room_state == 1:
		return true
	if not is_inside_tree():
		return false
	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	for enemy: Node in enemies:
		if not is_instance_valid(enemy):
			continue
		if enemy is EntityBase and (enemy as EntityBase).is_dead:
			continue
		return true
	return false

func request_teleport_to_room(room_id: int) -> bool:
	if is_paused or is_in_battle():
		return false
	if not is_instance_valid(player) or player.is_dead:
		return false
	signal_teleport_requested.emit(room_id)
	return true

# /* ------------- Helpers ------------ */

func impact_frame(duration: float):
	Engine.time_scale = 0
	await get_tree().create_timer(duration, true, false, true).timeout
	Engine.time_scale = 1

func spawn_node(node : Node, position_global : Vector2, layer: int = 0) -> void:
	node.global_position = position_global
	var parent_root: Node = world_root if is_instance_valid(world_root) else control
	var safe_layer: int = clampi(layer, 0, maxi(0, parent_root.get_child_count() - 1))
	parent_root.get_child(safe_layer).add_child(node)

func world_to_ui_position(world_pos: Vector2) -> Vector2:
	if not is_instance_valid(player):
		return Vector2.ZERO
	var game_vp: Viewport = player.get_viewport()
	var root_vp: Viewport = get_viewport()
	if game_vp == null or root_vp == null:
		return Vector2.ZERO
	var game_size: Vector2 = game_vp.get_visible_rect().size
	if game_size.x <= 0.0 or game_size.y <= 0.0:
		return Vector2.ZERO
	var vp_pos: Vector2 = game_vp.get_canvas_transform() * world_pos
	var ui_size: Vector2 = root_vp.get_visible_rect().size
	return Vector2(vp_pos.x * (ui_size.x / game_size.x), vp_pos.y * (ui_size.y / game_size.y))
# /* ------------ Internals ------------ */

func _on_window_size_changed() -> void:
	var root_window: Window = get_tree().root
	var window_size: Vector2i = root_window.size
	if window_size.x <= 0 or window_size.y <= 0:
		return
	var target_size: Vector2i = _base_viewport_size
	if window_size.y > window_size.x:
		target_size = Vector2i(_base_viewport_size.y, _base_viewport_size.x)
	if root_window.content_scale_size != target_size:
		root_window.content_scale_size = target_size

func set_paused(paused: bool) -> void:
	is_paused = paused
	if is_inside_tree():
		get_tree().paused = paused

func reset_game_state() -> void:
	set_paused(false)
	Engine.time_scale = 1.0
	coins = 0
	is_game_over = false
	run_stats.reset()
	interactions.clear()
	player = null
	camera = null
	hud = null
	interaction_label = null
	control = null
	world_root = null
	dungeon_manager = null
	player_room_at = null
	player_autoaim_target = null
	player_autoaim_previous_target = null
	player_secondary_autoaim_target = null
	player_camera_enemy_target = null
	_last_enemy_fire_time_ms = 0
	_last_enemy_shooter_id = 0
	_shell_floor_manager = null
	set_process(true)


func spawn_shell_casing(world_pos: Vector2, eject_dir: Vector2, shell_type: int, inherit_vel: Vector2 = Vector2.ZERO) -> void:
	if not is_instance_valid(world_root):
		return
	if not is_instance_valid(_shell_floor_manager):
		var ground_layer: Node = world_root.get_node_or_null("GroundLayer")
		if ground_layer == null:
			ground_layer = world_root.get_child(mini(1, world_root.get_child_count() - 1))
		_shell_floor_manager = ShellFloorManager.new()
		_shell_floor_manager.name = "ShellFloorManager"
		ground_layer.add_child(_shell_floor_manager)
	_shell_floor_manager.spawn_shell(world_pos, eject_dir, shell_type, inherit_vel)


func request_enemy_fire_slot(enemy: EntityBase, min_global_gap_sec: float = 0.34) -> bool:
	if enemy == null or not is_instance_valid(enemy):
		return false
	var now_ms: int = Time.get_ticks_msec()
	var gap_ms: int = int(min_global_gap_sec * 1000.0)
	if _last_enemy_fire_time_ms == 0 or (now_ms - _last_enemy_fire_time_ms) >= gap_ms:
		_last_enemy_fire_time_ms = now_ms
		_last_enemy_shooter_id = enemy.get_instance_id()
		return true
	return false

func _toggle_pause() -> void:
	set_paused(!is_paused)

func is_position_on_screen(world_pos: Vector2) -> bool:
	var viewport: Viewport = player.get_viewport() if player else get_viewport()
	if viewport == null:
		return false
	var screen_pos: Vector2 = viewport.get_canvas_transform() * world_pos
	return viewport.get_visible_rect().has_point(screen_pos)

func _is_breakable_prop(collider: Object) -> bool:
	if collider is CollisionObject2D:
		return (collider as CollisionObject2D).get_collision_layer_value(4)
	return false

func _has_clear_line_of_sight(space_state: PhysicsDirectSpaceState2D, from_pos: Vector2, enemy: Node2D) -> bool:
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from_pos, enemy.global_position, 1 | 8)
	var exclude_rids: Array[RID] = []
	if is_instance_valid(player):
		exclude_rids.append(player.get_rid())
	if enemy is CollisionObject2D:
		exclude_rids.append((enemy as CollisionObject2D).get_rid())
	query.exclude = exclude_rids
	var result: Variant = space_state.intersect_ray(query)
	return result.is_empty() or result.collider == enemy

func _has_line_of_sight(space_state: PhysicsDirectSpaceState2D, from_pos: Vector2, enemy: Node2D) -> bool:
	var exclude_rids: Array[RID] = []
	if is_instance_valid(player):
		exclude_rids.append(player.get_rid())
	if enemy is CollisionObject2D:
		exclude_rids.append((enemy as CollisionObject2D).get_rid())

	for _step: int in range(12):
		var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(from_pos, enemy.global_position, 1)
		query.exclude = exclude_rids
		var result: Variant = space_state.intersect_ray(query)
		if result.is_empty() or result.collider == enemy:
			return true
		var hit_collider: Object = result.collider
		if _is_breakable_prop(hit_collider):
			exclude_rids.append((hit_collider as CollisionObject2D).get_rid())
			continue
		return false
	return false

func _update_player_autoaim_target() -> void:
	if is_instance_valid(player):
		var pos: Vector2 = player.global_position
		var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
		var closest_clear_autoaim_enemy: Node2D = null
		var closest_clear_autoaim_distance: float = INF
		var closest_breakable_autoaim_enemy: Node2D = null
		var closest_breakable_autoaim_distance: float = INF
		var closest_clear_los_enemy: Node2D = null
		var closest_clear_los_distance: float = INF
		var closest_breakable_los_enemy: Node2D = null
		var closest_breakable_los_distance: float = INF
		var fallback_enemy: Node2D = null
		var fallback_distance: float = INF
		var space_state: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
		var viewport: Viewport = player.get_viewport()
		var viewport_rect: Rect2 = viewport.get_visible_rect()
		var canvas_transform: Transform2D = viewport.get_canvas_transform()

		if enemies.size() == 0:
			player_autoaim_previous_target = player_autoaim_target
			player_autoaim_target = null
			player_secondary_autoaim_target = null
			player_camera_enemy_target = null
			return

		# Check if previous/current targets are still valid
		if player_autoaim_previous_target and not enemies.has(player_autoaim_previous_target):
			player_autoaim_previous_target = null
		if player_autoaim_target and not enemies.has(player_autoaim_target):
			player_autoaim_target = null
		if player_secondary_autoaim_target and not enemies.has(player_secondary_autoaim_target):
			player_secondary_autoaim_target = null
		if player_camera_enemy_target and not enemies.has(player_camera_enemy_target):
			player_camera_enemy_target = null

		var valid_clear_onscreen_enemies: Array[Node2D] = []
		var valid_breakable_onscreen_enemies: Array[Node2D] = []
		for enemy: Node in enemies:
			if enemy is CharacterBody2D:
				if enemy is EntityBase and (enemy as EntityBase).is_dead:
					continue
				var enemy_node: Node2D = enemy as Node2D
				var dist: float = pos.distance_squared_to(enemy_node.global_position)
				# Store as fallback for camera in case no enemies are in line of sight
				if dist < fallback_distance:
					fallback_distance = dist
					fallback_enemy = enemy_node
				var screen_pos: Vector2 = canvas_transform * enemy_node.global_position
				var is_on_screen: bool = viewport_rect.has_point(screen_pos)
				# Prefer unobstructed LOS; allow through-breakable LOS as fallback tier
				if _has_clear_line_of_sight(space_state, pos, enemy_node):
					if dist < closest_clear_los_distance:
						closest_clear_los_distance = dist
						closest_clear_los_enemy = enemy_node
					if is_on_screen:
						valid_clear_onscreen_enemies.append(enemy_node)
						if dist < closest_clear_autoaim_distance:
							closest_clear_autoaim_distance = dist
							closest_clear_autoaim_enemy = enemy_node
				elif _has_line_of_sight(space_state, pos, enemy_node):
					if dist < closest_breakable_los_distance:
						closest_breakable_los_distance = dist
						closest_breakable_los_enemy = enemy_node
					if is_on_screen:
						valid_breakable_onscreen_enemies.append(enemy_node)
						if dist < closest_breakable_autoaim_distance:
							closest_breakable_autoaim_distance = dist
							closest_breakable_autoaim_enemy = enemy_node

		# Store previous auto-aim target before updating current target
		player_autoaim_previous_target = player_autoaim_target

		# Handle auto-aim target switching logic (prefer unobstructed on-screen enemies;
		# fall back to breakable-occluded on-screen enemies when no unobstructed enemy is visible)
		var using_clear_tier: bool = closest_clear_autoaim_enemy != null
		var chosen_autoaim_enemy: Node2D = closest_clear_autoaim_enemy if using_clear_tier else closest_breakable_autoaim_enemy
		var chosen_autoaim_distance: float = closest_clear_autoaim_distance if using_clear_tier else closest_breakable_autoaim_distance

		if chosen_autoaim_enemy:
			if player_autoaim_target and player_autoaim_target != chosen_autoaim_enemy:
				var current_screen_pos: Vector2 = canvas_transform * player_autoaim_target.global_position
				var current_has_tier_los: bool = (
					_has_clear_line_of_sight(space_state, pos, player_autoaim_target)
					if using_clear_tier
					else _has_line_of_sight(space_state, pos, player_autoaim_target)
				)
				var is_current_valid: bool = viewport_rect.has_point(current_screen_pos) and current_has_tier_los
				if is_current_valid:
					var current_distance: float = pos.distance_squared_to(player_autoaim_target.global_position)
					if chosen_autoaim_distance < current_distance - ENEMY_SWITCH_MINIMUM_DISTANCE * ENEMY_SWITCH_MINIMUM_DISTANCE:
						player_autoaim_target = chosen_autoaim_enemy
				else:
					player_autoaim_target = chosen_autoaim_enemy
			else:
				player_autoaim_target = chosen_autoaim_enemy
		else:
			player_autoaim_target = null

		# Pick a distinct secondary target on screen (prefer unobstructed first, then through-breakables)
		var best_secondary: Node2D = null
		var best_secondary_dist: float = INF
		for candidate: Node2D in valid_clear_onscreen_enemies:
			if candidate == player_autoaim_target:
				continue
			var c_dist: float = pos.distance_squared_to(candidate.global_position)
			if c_dist < best_secondary_dist:
				best_secondary_dist = c_dist
				best_secondary = candidate
		if best_secondary == null:
			for candidate: Node2D in valid_breakable_onscreen_enemies:
				if candidate == player_autoaim_target:
					continue
				var c_dist: float = pos.distance_squared_to(candidate.global_position)
				if c_dist < best_secondary_dist:
					best_secondary_dist = c_dist
					best_secondary = candidate
		player_secondary_autoaim_target = best_secondary

		# Handle camera target switching logic (unobstructed > through-breakables > fallback)
		var cam_using_clear: bool = closest_clear_los_enemy != null
		var closest_los_enemy: Node2D = closest_clear_los_enemy if cam_using_clear else closest_breakable_los_enemy
		var closest_los_distance: float = closest_clear_los_distance if cam_using_clear else closest_breakable_los_distance
		if closest_los_enemy:
			if player_camera_enemy_target and player_camera_enemy_target != closest_los_enemy:
				var current_cam_los: bool = (
					_has_clear_line_of_sight(space_state, pos, player_camera_enemy_target)
					if cam_using_clear
					else _has_line_of_sight(space_state, pos, player_camera_enemy_target)
				)
				if current_cam_los:
					var current_cam_distance: float = pos.distance_squared_to(player_camera_enemy_target.global_position)
					if closest_los_distance < current_cam_distance - ENEMY_SWITCH_MINIMUM_DISTANCE * ENEMY_SWITCH_MINIMUM_DISTANCE:
						player_camera_enemy_target = closest_los_enemy
				else:
					player_camera_enemy_target = closest_los_enemy
			else:
				player_camera_enemy_target = closest_los_enemy
		else:
			player_camera_enemy_target = fallback_enemy


func get_secondary_target_for_aim(primary_aim_pos: Vector2, primary_target: Node2D = null) -> Node2D:
	if not is_instance_valid(player):
		return null
	if primary_target != null and is_instance_valid(player_secondary_autoaim_target) and player_secondary_autoaim_target != primary_target:
		return player_secondary_autoaim_target
	if primary_target == null and is_instance_valid(player_secondary_autoaim_target):
		return player_secondary_autoaim_target

	# Self-aim or fallback: find a distinct on-screen enemy (prefer unobstructed, then through-breakables)
	var origin: Vector2 = player.global_position
	var primary_dir: Vector2 = (primary_aim_pos - origin).normalized()
	var space_state: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var viewport: Viewport = player.get_viewport()
	if viewport == null:
		return null
	var viewport_rect: Rect2 = viewport.get_visible_rect()
	var canvas_transform: Transform2D = viewport.get_canvas_transform()

	var enemies: Array[Node] = get_tree().get_nodes_in_group("enemies")
	var best_clear_enemy: Node2D = null
	var best_clear_dist: float = INF
	var best_breakable_enemy: Node2D = null
	var best_breakable_dist: float = INF
	var nearest_on_ray: Node2D = primary_target

	if nearest_on_ray == null and primary_dir.length_squared() > 0.01:
		var best_ray_angle: float = deg_to_rad(18.0)
		for node: Node in enemies:
			if not (node is CharacterBody2D):
				continue
			var enemy_node: Node2D = node as Node2D
			var to_e: Vector2 = enemy_node.global_position - origin
			if to_e.length_squared() < 16.0:
				continue
			var ang: float = absf(primary_dir.angle_to(to_e.normalized()))
			if ang < best_ray_angle and _has_line_of_sight(space_state, origin, enemy_node):
				best_ray_angle = ang
				nearest_on_ray = enemy_node

	for node: Node in enemies:
		if not (node is CharacterBody2D):
			continue
		var enemy_node: Node2D = node as Node2D
		if enemy_node == nearest_on_ray:
			continue
		if enemy_node is EntityBase and (enemy_node as EntityBase).is_dead:
			continue
		var screen_pos: Vector2 = canvas_transform * enemy_node.global_position
		if not viewport_rect.has_point(screen_pos):
			continue
		var dist_sq: float = origin.distance_squared_to(enemy_node.global_position)
		if _has_clear_line_of_sight(space_state, origin, enemy_node):
			if dist_sq < best_clear_dist:
				best_clear_dist = dist_sq
				best_clear_enemy = enemy_node
		elif _has_line_of_sight(space_state, origin, enemy_node):
			if dist_sq < best_breakable_dist:
				best_breakable_dist = dist_sq
				best_breakable_enemy = enemy_node

	return best_clear_enemy if best_clear_enemy != null else best_breakable_enemy
		
