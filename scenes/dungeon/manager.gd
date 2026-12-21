class_name DungeonManager extends Node2D

@export var floor_layer: TileMapLayer
@export var decal_layer: TileMapLayer
@export var wall_layer: TileMapLayer

var rooms : Array[Dungen.Room] = []
var room_scenes : Array[RoomBase] = []
var drawer : DungeonCorridorDrawer = null

var _last_enabled_rooms : Array[RoomBase] = []
var _corridor_boundary_body: StaticBody2D = null

func _ready() -> void:
	Main.register_dungeon_manager(self)
	Main.signal_player_room_changed.connect(_on_player_room_changed)

func clear_floor() -> void:
	_last_enabled_rooms.clear()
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
	register_all_rooms()
	Main.hud.draw_minimap(rooms)
	Main.hud.setup_full_map(rooms, room_scenes, drawer)

# Implement only showing neighbouring rooms
func _on_player_room_changed(room_scene: RoomBase) -> void:
	var room_data: Dungen.Room = room_scene.room_data
	# Get all scenes to enable
	var scenes_to_enable : Array[RoomBase]= [room_scene]
	for i in room_data.get_tlbr_neighbours():
		if i >= 0 and i < room_scenes.size():
			scenes_to_enable.append(room_scenes[i])

	# Find scenes to disable
	for r in _last_enabled_rooms:
		if r not in scenes_to_enable:
			r.disable()
	# Enable scenes that aren't enabled
	drawer._clear_corridors()
	for r in scenes_to_enable:
		if r not in _last_enabled_rooms:
			r.enable()
		drawer.draw_room_corridors(r.room_data, room_scenes)
	_rebuild_corridor_boundary_body()
	_last_enabled_rooms = scenes_to_enable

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
	for i in self.room_scenes.size():
		var scene: RoomBase = self.room_scenes[i]
	
		scene.signal_player_entered.connect(Main._on_player_room_entered.bind(i, scene))
		scene.signal_room_cleared.connect(Main._on_player_room_cleared)
