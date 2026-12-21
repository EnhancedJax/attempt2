class_name DungeonManager extends Node2D

class CorridorEntry extends RefCounted:
	var room_a_id: int = -1
	var room_b_id: int = -1
	var cells: DungeonCorridorDrawer.CorridorCells = null
	var fow: FogOfWar = null
	var is_revealed: bool = false

@export var floor_layer: TileMapLayer
@export var decal_layer: TileMapLayer
@export var wall_layer: TileMapLayer

var rooms : Array[Dungen.Room] = []
var room_scenes : Array[RoomBase] = []
var drawer : DungeonCorridorDrawer = null

var _last_enabled_rooms : Array[RoomBase] = []
var _corridor_entries: Array[CorridorEntry] = []
var _corridor_boundary_body: StaticBody2D = null

func _ready() -> void:
	Main.register_dungeon_manager(self)
	Main.signal_player_room_changed.connect(_on_player_room_changed)
	Main.signal_debug_mode_changed.connect(_on_debug_mode_changed)

func _exit_tree() -> void:
	if Main.signal_player_room_changed.is_connected(_on_player_room_changed):
		Main.signal_player_room_changed.disconnect(_on_player_room_changed)
	if Main.signal_debug_mode_changed.is_connected(_on_debug_mode_changed):
		Main.signal_debug_mode_changed.disconnect(_on_debug_mode_changed)

func _on_debug_mode_changed() -> void:
	for entry: CorridorEntry in _corridor_entries:
		if is_instance_valid(entry.fow):
			entry.fow.set_debug_mode(Main.IS_DEBUG_MODE)

func clear_floor() -> void:
	_last_enabled_rooms.clear()
	_clear_corridor_entries()
	_clear_corridor_boundary_body()
	room_scenes.clear()
	rooms.clear()
	floor_layer.clear()
	decal_layer.clear()
	wall_layer.clear()
	# Main.spawn_node also parents projectiles directly to this layer.
	for child: Node in get_children():
		if child is Bullet:
			child.signal_bullet_removed.emit()
		if child is RoomBase or child is Bullet:
			child.queue_free()

func generate(floor_data: DungeonFloor) -> void:
	floor_layer.tile_set = floor_data.tile_set
	wall_layer.tile_set = floor_data.tile_set
	decal_layer.tile_set = floor_data.tile_set
	drawer = DungeonCorridorDrawer.new(floor_layer, wall_layer, decal_layer)
	rooms = DungeonGraphBuilder.new().generate()
	await get_tree().process_frame
	var placer: DungeonRoomPlacer = DungeonRoomPlacer.new(self, floor_data, 20)
	room_scenes = await placer.place_rooms(rooms)
	_setup_corridor_entries()
	register_all_rooms()
	Main.hud.draw_minimap(rooms)
	Main.hud.setup_full_map(rooms, room_scenes, drawer)

# Implement only showing neighbouring rooms
func _on_player_room_changed(room_scene: RoomBase) -> void:
	var room_data: Dungen.Room = room_scene.room_data
	# Get all scenes to enable
	var scenes_to_enable : Array[RoomBase] = [room_scene]
	for i: int in room_data.get_tlbr_neighbours():
		if i >= 0 and i < room_scenes.size():
			scenes_to_enable.append(room_scenes[i])

	# Find scenes to disable
	for r: RoomBase in _last_enabled_rooms:
		if r not in scenes_to_enable:
			r.disable()

	# Enable scenes that aren't enabled
	drawer._clear_corridors()
	for r: RoomBase in scenes_to_enable:
		if r not in _last_enabled_rooms:
			r.enable()

	for entry: CorridorEntry in _corridor_entries:
		var scene_a: RoomBase = room_scenes[entry.room_a_id]
		var scene_b: RoomBase = room_scenes[entry.room_b_id]
		var is_drawn: bool = (scene_a in scenes_to_enable) or (scene_b in scenes_to_enable)
		if is_drawn:
			drawer.apply_corridor_cells(entry.cells)
		if is_instance_valid(entry.fow):
			entry.fow.set_active(is_drawn and not entry.is_revealed)

	_rebuild_corridor_boundary_body()
	_last_enabled_rooms = scenes_to_enable

func reveal_corridors_for_room(room: RoomBase, entrance_world_pos: Vector2, room_fow: FogOfWar) -> void:
	if room == null or room.room_data == null:
		if room_fow != null:
			room_fow.reveal(room.to_local(entrance_world_pos))
		return

	var room_id: int = room.room_data.id
	var unrevealed_entries: Array[CorridorEntry] = []
	for entry: CorridorEntry in _corridor_entries:
		if entry.is_revealed:
			continue
		if entry.room_a_id == room_id or entry.room_b_id == room_id:
			unrevealed_entries.append(entry)

	var room_local_origin: Vector2 = room.to_local(entrance_world_pos)
	var manager_local_origin: Vector2 = to_local(entrance_world_pos)
	var room_only_radius: float = room_fow.get_max_distance_to_point(room_local_origin) if room_fow != null else 0.0
	var shared_max_radius: float = room_only_radius
	for entry: CorridorEntry in unrevealed_entries:
		if is_instance_valid(entry.fow):
			shared_max_radius = maxf(shared_max_radius, entry.fow.get_max_distance_to_point(manager_local_origin))

	var base_duration: float = room_fow.reveal_duration if room_fow != null else 0.85
	var shared_duration: float = base_duration
	if room_only_radius > 1.0 and shared_max_radius > room_only_radius:
		shared_duration = base_duration * clampf(shared_max_radius / room_only_radius, 1.0, 1.35)

	if room_fow != null:
		room_fow.reveal(room_local_origin, shared_max_radius, shared_duration)

	for entry: CorridorEntry in unrevealed_entries:
		entry.is_revealed = true
		if is_instance_valid(entry.fow):
			entry.fow.visible = true
			entry.fow.reveal(manager_local_origin, shared_max_radius, shared_duration)

func reveal_corridors_immediate_for_room(room: RoomBase) -> void:
	if room == null or room.room_data == null:
		return
	var room_id: int = room.room_data.id
	for entry: CorridorEntry in _corridor_entries:
		if entry.room_a_id == room_id or entry.room_b_id == room_id:
			entry.is_revealed = true
			if is_instance_valid(entry.fow):
				entry.fow.reveal_immediate()

func is_world_point_in_bounds(world_pos: Vector2) -> bool:
	var corridor_cell: Vector2i = floor_layer.local_to_map(floor_layer.to_local(world_pos))
	if floor_layer.get_cell_source_id(corridor_cell) != -1:
		return true
	for room: RoomBase in _last_enabled_rooms:
		if is_instance_valid(room) and room.is_world_point_inside_bounds(world_pos):
			return true
	return false

func is_world_point_on_playable_floor(world_pos: Vector2) -> bool:
	var corridor_cell: Vector2i = floor_layer.local_to_map(floor_layer.to_local(world_pos))
	if floor_layer.get_cell_source_id(corridor_cell) != -1 and wall_layer.get_cell_source_id(corridor_cell) == -1:
		return true
	for room: RoomBase in _last_enabled_rooms:
		if is_instance_valid(room) and room.is_world_point_on_floor(world_pos):
			return true
	return false

# /* ------------ Internals ----------- */

func _setup_corridor_entries() -> void:
	_clear_corridor_entries()
	if drawer == null:
		return
	var tile_px: int = floor_layer.tile_set.tile_size.x
	for idx: int in range(rooms.size()):
		var room_a: Dungen.Room = rooms[idx]
		var scene_a: RoomBase = room_scenes[idx]
		for neighbour_idx: int in room_a.get_tlbr_neighbours():
			if neighbour_idx < 0 or neighbour_idx >= rooms.size() or idx >= neighbour_idx:
				continue
			var room_b: Dungen.Room = rooms[neighbour_idx]
			var scene_b: RoomBase = room_scenes[neighbour_idx]
			var cells: DungeonCorridorDrawer.CorridorCells = drawer.compute_corridor_cells(room_a, scene_a, room_b, scene_b)
			var entry: CorridorEntry = CorridorEntry.new()
			entry.room_a_id = idx
			entry.room_b_id = neighbour_idx
			entry.cells = cells

			var discovered_initially: bool = (
				room_a.room_type == Dungen.RoomType.ENTRANCE
				or room_b.room_type == Dungen.RoomType.ENTRANCE
				or scene_a.room_state > 0
				or scene_b.room_state > 0
			)
			entry.is_revealed = discovered_initially
			if not discovered_initially:
				var corridor_fow: FogOfWar = FogOfWar.new()
				corridor_fow.name = "CorridorFog_%d_%d" % [idx, neighbour_idx]
				add_child(corridor_fow)
				corridor_fow.setup(null, cells.wall_cells, cells.floor_cells, tile_px, true)
				corridor_fow.set_debug_mode(Main.IS_DEBUG_MODE)
				entry.fow = corridor_fow

			_corridor_entries.append(entry)

func _clear_corridor_entries() -> void:
	for entry: CorridorEntry in _corridor_entries:
		if is_instance_valid(entry.fow):
			entry.fow.queue_free()
	_corridor_entries.clear()

func _clear_corridor_boundary_body() -> void:
	if is_instance_valid(_corridor_boundary_body):
		_corridor_boundary_body.queue_free()
	_corridor_boundary_body = null

func _rebuild_corridor_boundary_body() -> void:
	_clear_corridor_boundary_body()
	var used_walls: Array[Vector2i] = wall_layer.get_used_cells()
	if used_walls.is_empty():
		return

	var tile_px: int = wall_layer.tile_set.tile_size.x
	var tile_shape: RectangleShape2D = RectangleShape2D.new()
	tile_shape.size = Vector2(float(tile_px), float(tile_px))

	_corridor_boundary_body = StaticBody2D.new()
	_corridor_boundary_body.name = "CorridorBoundaryBody"
	_corridor_boundary_body.collision_layer = 16
	_corridor_boundary_body.collision_mask = 0
	add_child(_corridor_boundary_body)

	for cell: Vector2i in used_walls:
		var col: CollisionShape2D = CollisionShape2D.new()
		col.shape = tile_shape
		# Matches tileset_level1.tres wall polygon (-8,-12)..(8,4) relative to tile center (+8,+8) => offset (0,-4)
		col.position = wall_layer.map_to_local(cell) + Vector2(0.0, -4.0)
		_corridor_boundary_body.add_child(col)

# /* --- Registering and deregister --- */

func register_all_rooms() -> void:
	for i: int in self.room_scenes.size():
		var scene: RoomBase = self.room_scenes[i]

		scene.signal_player_entered.connect(Main._on_player_room_entered.bind(i, scene))
		scene.signal_room_cleared.connect(Main._on_player_room_cleared)
