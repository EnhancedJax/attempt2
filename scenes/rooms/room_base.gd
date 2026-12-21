class_name RoomBase
extends Node2D

signal signal_room_cleared()
signal signal_player_entered()

@export var elevator: Elevator
@export var id: String
@export var dimension : Vector2i
@export var entrances_top : Vector2i
@export var entrances_left : Vector2i
@export var entrances_bottom : Vector2i
@export var entrances_right : Vector2i
@export var is_peaceful_room : bool = false
@export var waves_data : Waves
@export var door_vertical : PackedScene
@export var door_horizontal : PackedScene
@export var enemy_spawner : PackedScene

@export var reward_coins_min : int = 1
@export var reward_coins_max : int = 3

@export var wall_tilemap : TileMapLayer
@export var floor_tilemap : TileMapLayer
@onready var tilemap_px : int = wall_tilemap.tile_set.tile_size.x

@export var fog_of_war : FogOfWar
@export var should_fow: bool = true

#region Customizable constants
## Amount of tiles away from the player that the enemy must not be randomly spawned at
const spawn_player_margin : int = 3
## Amount of tiles away from walls that the enemy must not be randomly spawned at
const spawn_room_margin : int = 1

const ENTRANCE_WIDTH: int = 2  # tiles wide. Changing this requires a refactor of the whole project!
const door_entrance_distance: float = 1.5

const coin_scene = preload("res://scenes/coin/coin_spawner.tscn")
const entrance_detector_scene = preload("res://scenes/rooms/entrance_detector.tscn")

#region Internals
var _enemy_remaining: int = 0
var _room_enemies : Array[EntityBase] = []
var _current_wave_index : int = 0
var _total_enemy_in_waves : int = 0

var _boss_counter : int = 0
var total_bosses : int = 0
var _room_bosses : Array[EntityBase] = []

var _shuffled_used_cells : Array[Vector2i] = []
var _current_doors: Array[Door] = []
var _cached_wall_cells : Array[Vector2i] = []
var _boundary_body: StaticBody2D = null
var _bounds_rect: Rect2i = Rect2i()
var _exterior_mask: PackedByteArray = PackedByteArray()
var navigation: RoomNavigation = null

#region Values set by generator
var room_state : int = 0 # 0: unvisited, 1: visited, 2: cleared
var door_config : Array[bool] =  [true, true, true, true]
var room_data : Dungen.Room = null

const ENTRANCES : Dictionary[int, String] = {
	0: "top",
	1: "left",
	2: "bottom",
	3: "right"
}

func _ready() -> void:
	randomize()
	if not door_config:
		door_config = [true, true, true, true]
	_shuffled_used_cells = floor_tilemap.get_used_cells()
	if elevator:
		elevator.fit_to_wall(wall_tilemap)
	_cached_wall_cells = wall_tilemap.get_used_cells()

	if fog_of_war != null:
		fog_of_war.setup(self, _cached_wall_cells, floor_tilemap.get_used_cells(), tilemap_px, should_fow)
	_setup_entrance_detection()
	_calculate_total_enemies()
	_setup_doors_and_entrances()
	_build_outer_boundary_body()
	navigation = RoomNavigation.new()
	navigation.setup(self)

	Main.signal_debug_mode_changed.connect(_on_debug_mode_changed)
	_on_debug_mode_changed()

func _on_debug_mode_changed() -> void:
	if fog_of_war != null:
		fog_of_war.set_debug_mode(Main.IS_DEBUG_MODE)

func _calculate_total_enemies() -> void:
	if not waves_data or waves_data.waves.is_empty() or Main.IS_DEBUG_MODE:
		_total_enemy_in_waves = 0
		total_bosses = 0
		return
	for wave in waves_data.waves:
		for enemy in wave.wave_enemies:
			_total_enemy_in_waves += enemy.spawn_count
			if enemy.enemy_is_boss:
				total_bosses += enemy.spawn_count

func _on_player_entered(entrance_index: int) -> void:
	print("Player entered through entrance: ", entrance_index)
	signal_player_entered.emit()
	_play_fow_animation(entrance_index)
	if is_peaceful_room:
		room_state = 2
	elif room_state == 0:
		room_state = 1
		_close_doors()
		start_wave()

func clear_room() -> void:
	room_state = 2
	_open_doors()
	signal_room_cleared.emit()
	handle_clear_room_rewards()

func handle_clear_room_rewards():
	# Spawn random number of coins at each enemy's position
	for enemy in _room_enemies:	
		var coin_count = randi_range(reward_coins_min, reward_coins_max)
		var coin = coin_scene.instantiate()
		coin.count = coin_count
		Main.spawn_node(coin, enemy.global_position, 3)

	# Gungeon-style room-clear ammo drop chance (higher when player ammo is low)
	if not is_peaceful_room and Main.player != null and is_instance_valid(Main.player):
		var drop_chance: float = 0.32
		var lowest_ratio: float = Main.player.get_lowest_ammo_ratio()
		if lowest_ratio < 0.5:
			drop_chance = 0.65
		elif lowest_ratio < 0.8:
			drop_chance = 0.45
		if randf() < drop_chance:
			var is_full_box: bool = randf() < 0.28
			PickupManager.spawn_ammo(get_teleport_position(), is_full_box, false)

func start_wave() -> void:
	if not waves_data or waves_data.waves.is_empty() or Main.IS_DEBUG_MODE:
		clear_room()
		return
		
	var current_wave: Wave = waves_data.waves[_current_wave_index]
	_enemy_remaining = 0    # initialize enemy count for current wave
	for enemy_props in current_wave.wave_enemies:
		_enemy_remaining += enemy_props.spawn_count
	for enemy_props in current_wave.wave_enemies:
		for i in range(enemy_props.spawn_count):
			var enemy: EntityBase = enemy_props.enemy.instantiate()
			
			if enemy_props.enemy_is_boss:
				enemy.connect("signal_death", _on_boss_died)
				_room_bosses.append(enemy)
				
				if enemy_props.splash_scene:
					# Show boss splash screen
					var splash = enemy_props.splash_scene.instantiate()
					get_tree().root.add_child(splash)
					splash.play()
					Main.control.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
					await splash.signal_splash_finished
					Main.control.process_mode = Node.PROCESS_MODE_INHERIT
				
				# Play boss music
				MusicManager.play("bgm", enemy_props.boss_bgm, 1.0, true)
			
			enemy.connect("signal_death", _on_spawned_enemy_died)
			
			var spawn_position: Vector2
			if enemy_props.spawn_at_center:
				spawn_position = _get_room_center() + enemy_props.spawn_center_offset
			else:
				spawn_position = _pick_random_spawn_point()
			
			var new_enemy_spawner : EnemySpawner = enemy_spawner.instantiate()
			new_enemy_spawner.node = enemy
			Main.spawn_node(new_enemy_spawner, spawn_position, 3)
			_room_enemies.append(enemy)
			
			if enemy_props.spawn_delay > 0:
				await get_tree().create_timer(enemy_props.spawn_delay).timeout

func _on_spawned_enemy_died() -> void:
	_enemy_remaining -= 1
	if _enemy_remaining <= 0:
		if _current_wave_index < waves_data.waves.size() - 1:
			_current_wave_index += 1
			start_wave()
		else:
			clear_room()

func _on_boss_died() -> void:
	_boss_counter += 1
	if _boss_counter == total_bosses:
		MusicManager.play("bgm", "bgm", 1.0, true)

func enable() -> void:
	self.visible = true
	self.process_mode = Node2D.PROCESS_MODE_INHERIT
	self.wall_tilemap.enabled = true
	self.floor_tilemap.enabled = true
	if _boundary_body != null:
		_boundary_body.collision_layer = 16
	if fog_of_war != null:
		fog_of_war.set_active(true)

func disable() -> void:
	self.visible = false
	self.process_mode = Node2D.PROCESS_MODE_DISABLED
	self.wall_tilemap.enabled = false
	self.floor_tilemap.enabled = false
	if _boundary_body != null:
		_boundary_body.collision_layer = 0
	if fog_of_war != null:
		fog_of_war.set_active(false)

func ensure_revealed_immediate() -> void:
	if fog_of_war != null:
		fog_of_war.reveal_immediate()
	if Main.dungeon_manager != null:
		Main.dungeon_manager.reveal_corridors_immediate_for_room(self)

func get_teleport_position() -> Vector2:
	var used_floor: Array[Vector2i] = floor_tilemap.get_used_cells()
	if used_floor.is_empty():
		return _get_room_center()

	var sum_tiles: Vector2 = Vector2.ZERO
	for cell: Vector2i in used_floor:
		sum_tiles += Vector2(cell) + Vector2(0.5, 0.5)
	var target_tile: Vector2 = sum_tiles / float(used_floor.size())

	if room_data != null and room_data.room_type == Dungen.RoomType.SHOP:
		target_tile.y += 2.5

	var best_safe_cell: Vector2i = used_floor[0]
	var best_safe_dist: float = INF
	var has_safe_cell: bool = false

	var best_fallback_cell: Vector2i = used_floor[0]
	var best_fallback_dist: float = INF

	for cell: Vector2i in used_floor:
		if wall_tilemap.get_cell_source_id(cell) != -1:
			continue
		var cell_center_tile: Vector2 = Vector2(cell) + Vector2(0.5, 0.5)
		var dist_sq: float = cell_center_tile.distance_squared_to(target_tile)
		if dist_sq < best_fallback_dist:
			best_fallback_dist = dist_sq
			best_fallback_cell = cell

		if _is_near_wall(cell):
			continue

		var candidate_world: Vector2 = to_global(cell_center_tile * float(tilemap_px))
		if dist_sq >= best_safe_dist:
			continue
		if is_inside_tree() and not _is_clear_of_cover(candidate_world):
			continue

		best_safe_dist = dist_sq
		best_safe_cell = cell
		has_safe_cell = true

	var chosen_cell: Vector2i = best_safe_cell if has_safe_cell else best_fallback_cell
	return to_global((Vector2(chosen_cell) + Vector2(0.5, 0.5)) * float(tilemap_px))

func _build_outer_boundary_body() -> void:
	var used_walls: Array[Vector2i] = wall_tilemap.get_used_cells()
	if used_walls.is_empty():
		return

	var min_x: int = used_walls[0].x
	var max_x: int = used_walls[0].x
	var min_y: int = used_walls[0].y
	var max_y: int = used_walls[0].y
	for cell: Vector2i in used_walls:
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)
	for cell: Vector2i in floor_tilemap.get_used_cells():
		min_x = mini(min_x, cell.x)
		max_x = maxi(max_x, cell.x)
		min_y = mini(min_y, cell.y)
		max_y = maxi(max_y, cell.y)

	# Flood-fill exterior void from a 1-cell border around the room bounding box.
	var pad_min_x: int = min_x - 1
	var pad_max_x: int = max_x + 1
	var pad_min_y: int = min_y - 1
	var pad_max_y: int = max_y + 1
	var width: int = pad_max_x - pad_min_x + 1
	var height: int = pad_max_y - pad_min_y + 1
	var visited: PackedByteArray = PackedByteArray()
	visited.resize(width * height)

	var queue: Array[Vector2i] = [Vector2i(pad_min_x, pad_min_y)]
	visited[0] = 1
	var head: int = 0
	var dirs_4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		for d: Vector2i in dirs_4:
			var nxt: Vector2i = cur + d
			if nxt.x < pad_min_x or nxt.x > pad_max_x or nxt.y < pad_min_y or nxt.y > pad_max_y:
				continue
			var idx: int = (nxt.y - pad_min_y) * width + (nxt.x - pad_min_x)
			if visited[idx] == 1:
				continue
			var is_occupied: bool = wall_tilemap.get_cell_source_id(nxt) != -1 or floor_tilemap.get_cell_source_id(nxt) != -1
			if not is_occupied:
				visited[idx] = 1
				queue.append(nxt)

	_bounds_rect = Rect2i(pad_min_x, pad_min_y, width, height)
	_exterior_mask = visited

	_boundary_body = StaticBody2D.new()
	_boundary_body.name = "BoundaryBody"
	_boundary_body.collision_layer = 16 if visible else 0
	_boundary_body.collision_mask = 0
	add_child(_boundary_body)

	var tile_shape: RectangleShape2D = RectangleShape2D.new()
	tile_shape.size = Vector2(float(tilemap_px), float(tilemap_px))

	var dirs_8: Array[Vector2i] = [
		Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)
	]
	for cell: Vector2i in used_walls:
		var touches_exterior: bool = false
		for d: Vector2i in dirs_8:
			var nb: Vector2i = cell + d
			if nb.x < pad_min_x or nb.x > pad_max_x or nb.y < pad_min_y or nb.y > pad_max_y:
				touches_exterior = true
				break
			var idx: int = (nb.y - pad_min_y) * width + (nb.x - pad_min_x)
			if visited[idx] == 1:
				touches_exterior = true
				break
		if touches_exterior:
			var col: CollisionShape2D = CollisionShape2D.new()
			col.shape = tile_shape
			# Matches tileset_level1.tres wall polygon (-8,-12)..(8,4) relative to tile center (+8,+8) => offset (0,-4)
			col.position = wall_tilemap.map_to_local(cell) + Vector2(0.0, -4.0)
			_boundary_body.add_child(col)


func is_world_point_inside_bounds(world_pos: Vector2) -> bool:
	if _exterior_mask.is_empty():
		return false
	var cell: Vector2i = floor_tilemap.local_to_map(floor_tilemap.to_local(world_pos))
	if not _bounds_rect.has_point(cell):
		return false
	var idx: int = (cell.y - _bounds_rect.position.y) * _bounds_rect.size.x + (cell.x - _bounds_rect.position.x)
	return _exterior_mask[idx] == 0


func is_world_point_on_floor(world_pos: Vector2) -> bool:
	var cell: Vector2i = floor_tilemap.local_to_map(floor_tilemap.to_local(world_pos))
	return floor_tilemap.get_cell_source_id(cell) != -1 and wall_tilemap.get_cell_source_id(cell) == -1

# /* ------------ Internals ----------- */

func _pick_random_spawn_point() -> Vector2:
	_shuffled_used_cells.shuffle()
	for cell: Vector2i in _shuffled_used_cells:
		var candidate: Vector2 = floor_tilemap.to_global(floor_tilemap.map_to_local(cell))
		if candidate.distance_to(Main.player.global_position) < spawn_player_margin * tilemap_px:
			continue
		if not _is_near_wall(cell) and _is_clear_of_cover(candidate):
			return candidate
	return get_teleport_position()

func _is_clear_of_cover(candidate: Vector2) -> bool:
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = Vector2(14, 14)
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, candidate)
	query.collision_mask = 1 | 8
	return get_world_2d().direct_space_state.intersect_shape(query, 1).is_empty()

func _is_near_wall(cell_pos: Vector2i) -> bool:
	# Check surrounding cells in a square pattern
	for x in range(-spawn_room_margin, spawn_room_margin + 1):
		for y in range(-spawn_room_margin, spawn_room_margin + 1):
			var check_pos := cell_pos + Vector2i(x, y)
			# If any surrounding cell is a wall or outside the floor, position is invalid
			if not floor_tilemap.get_cell_source_id(check_pos) == 0:
				return true
	return false

func _get_room_center() -> Vector2:
	var local: Vector2 = Vector2(dimension.x / 2, dimension.y / 2) * tilemap_px
	return local * global_scale + self.global_position

func _setup_doors_and_entrances() -> void:
	for dir in range(4):
		var door_used = door_config[dir]
		if door_used:
			var entrance: Vector2i = get("entrances_" + ENTRANCES[dir])

			# remove wall tile
			for i in range(2):
				var pos = Vector2i(
					entrance.x + (i if dir in [0, 2] else 0),
					entrance.y + (i if dir in [1, 3] else 0)
				)
				floor_tilemap.set_cell(pos, 0, Vector2i(3, 1))
				wall_tilemap.erase_cell(pos)
			
			# spawn doors if not peaceful
			if is_peaceful_room:
				continue
			# Choose door type based on direction
			var door_scene = door_horizontal if dir in [1, 3] else door_vertical
			var door_instance = door_scene.instantiate()
			add_child(door_instance)
			
			# Calculate door position (2 tiles back from entrance)
			var door_pos = Vector2(entrance) * tilemap_px
			match dir:
				0: # top
					door_pos.y -= tilemap_px * door_entrance_distance
				1: # left
					door_pos.x -= tilemap_px * door_entrance_distance
				2: # bottom
					door_pos.y += tilemap_px * door_entrance_distance
				3: # right
					door_pos.x += tilemap_px * door_entrance_distance
			
			door_instance.position = door_pos
			_current_doors.append(door_instance)

func _open_doors() -> void:
	for d in _current_doors:
		d.call_unlock_door()
		d.call_open_door()

func _close_doors() -> void:
	for d in _current_doors:
		d.call_lock_door()
		d.call_close_door()

func _setup_entrance_detection() -> void:
	for dir in range(4):
		if not door_config[dir]:
			continue
			
		var detector = entrance_detector_scene.instantiate()
		detector.connect('signal_player_entered', _on_player_entered.bind(dir))
		var shape = RectangleShape2D.new()
		var collision = CollisionShape2D.new()
		collision.shape = shape
		
		# Get entrance position based on direction
		var entrance: Vector2i = get("entrances_" + ENTRANCES[dir])
		var pos = Vector2(entrance) * tilemap_px
		
		# Configure shape size and position based on direction
		if dir in [0, 2]:  # top or bottom
			shape.size = Vector2(ENTRANCE_WIDTH * tilemap_px, tilemap_px)
			pos.x = (pos.x + (ENTRANCE_WIDTH * tilemap_px) / 2)
			pos.y = pos.y + (tilemap_px / 2)
			# Adjust top and bottom positions
			if dir == 0:  # top
				pos.y += tilemap_px
			else:  # bottom
				pos.y -= tilemap_px
		else:  # left or right
			shape.size = Vector2(tilemap_px, ENTRANCE_WIDTH * tilemap_px)
			pos.x = pos.x + (tilemap_px / 2)
			pos.y = (pos.y + (ENTRANCE_WIDTH * tilemap_px) / 2)
			# Adjust left and right positions
			if dir == 1:  # left
				pos.x += tilemap_px
			else:  # right
				pos.x -= tilemap_px
			
		collision.position = pos
		detector.add_child(collision)
		self.add_child(detector)

func _play_fow_animation(entrance_index: int) -> void:
	if room_state != 0:
		return
	var entrance: Vector2i = get("entrances_" + ENTRANCES[entrance_index])
	var entrance_center: Vector2
	if entrance_index in [0, 2]:
		entrance_center = Vector2(
			float(entrance.x) + float(ENTRANCE_WIDTH) * 0.5,
			float(entrance.y) + 0.5
		) * float(tilemap_px)
	else:
		entrance_center = Vector2(
			float(entrance.x) + 0.5,
			float(entrance.y) + float(ENTRANCE_WIDTH) * 0.5
		) * float(tilemap_px)

	var entrance_world_pos: Vector2 = to_global(entrance_center)
	if Main.dungeon_manager != null:
		var active_room_fow: FogOfWar = fog_of_war if should_fow else null
		Main.dungeon_manager.reveal_corridors_for_room(self, entrance_world_pos, active_room_fow)
	elif should_fow and fog_of_war != null:
		fog_of_war.reveal(entrance_center)
