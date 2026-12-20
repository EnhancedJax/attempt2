class_name DungeonRoomPlacer

var _floor: DungeonFloor
var tile_size : int
var gap_size : int
var room_parent : Node2D
var room_scenes : Array[RoomBase] = []
var _room_positions : Dictionary[int, Vector2] = {}
var _rooms : Array[Dungen.Room] = []
var _shuffled_room_lists: Dictionary = {}
var _current_indices: Dictionary = {}
var _used_special_rooms: Array[PackedScene] = []

func _init(_room_parent: Node2D, floor_data: DungeonFloor, _gap_size: int) -> void:
	room_parent = _room_parent
	_floor = floor_data
	tile_size = _floor.tile_set.tile_size.x
	gap_size = _gap_size * tile_size

func place_rooms(rooms : Array[Dungen.Room]) -> Array[RoomBase]:
	_rooms = rooms
	_pick_room_scenes()
	_calculate_positions()
	await _spawn_rooms()
	return room_scenes

func _pick_room_scenes() -> void:
	_used_special_rooms.clear()
	for i in range(_rooms.size()):
		var room_type: Dungen.RoomType = _rooms[i].room_type
		
		# For enemy rooms, check if we can use a special room based on TLBR
		if room_type == Dungen.RoomType.ENEMY:
			var tlbr_string = _get_tlbr_string(_rooms[i])
			var special_room = _try_get_special_room(tlbr_string)
			
			if special_room:
				room_scenes.append(special_room.instantiate())
				continue
		
		# Initialize shuffled list if needed
		if not _shuffled_room_lists.has(room_type):
			var room_scenes_list = Lookup.get_room_list(room_type, _floor.room_pool)
			_shuffled_room_lists[room_type] = room_scenes_list.duplicate()
			_shuffled_room_lists[room_type].shuffle()
			_current_indices[room_type] = 0
		
		# Reset and reshuffle if we've used all scenes
		if _current_indices[room_type] >= _shuffled_room_lists[room_type].size():
			_shuffled_room_lists[room_type].shuffle()
			_current_indices[room_type] = 0
		
		# Get next scene from shuffled list
		var picked_scene = _shuffled_room_lists[room_type][_current_indices[room_type]]
		_current_indices[room_type] += 1
		room_scenes.append(picked_scene.instantiate())

func _calculate_positions() -> void:
	# Shared row and column centers keep the two paths around the loop
	# aligned even when a small airlock and a wide boss room share a row.
	var origin: Vector2i = _rooms[0].grid_position
	var limit: Vector2i = origin
	for room: Dungen.Room in _rooms:
		origin = origin.min(room.grid_position)
		limit = limit.max(room.grid_position)
	var widths: Array[int] = []
	var heights: Array[int] = []
	widths.resize(limit.x - origin.x + 1)
	heights.resize(limit.y - origin.y + 1)
	for room: Dungen.Room in _rooms:
		var slot: Vector2i = room.grid_position - origin
		var size: Vector2i = room_scenes[room.id].dimension
		widths[slot.x] = maxi(widths[slot.x], size.x)
		heights[slot.y] = maxi(heights[slot.y], size.y)
	var columns: Array[int] = _axis_centers(widths)
	var rows: Array[int] = _axis_centers(heights)
	var start: Vector2i = Vector2i.ZERO
	for room: Dungen.Room in _rooms:
		var slot: Vector2i = room.grid_position - origin
		var center: Vector2i = Vector2i(columns[slot.x], rows[slot.y])
		var corner: Vector2i = center - room_scenes[room.id].dimension / 2
		if room.id == 0:
			start = corner
		_room_positions[room.id] = Vector2((corner - start) * tile_size)

func _axis_centers(sizes: Array[int]) -> Array[int]:
	var centers: Array[int] = []
	var edge: int = 0
	for size: int in sizes:
		centers.append(edge + size / 2)
		# Gap measures door to door, including one of the wall cells.
		edge += size - 1 + gap_size / tile_size
	return centers

func _spawn_rooms() -> void:
	# Now that all room positions are computed, place the instanced room scenes.
	# The computed position represents the room's top-left corner in world space (in pixels).
	for i in range(_rooms.size()):
		var scene_instance = room_scenes[i]
		scene_instance.room_data = _rooms[i]
		
		# Configure door settings based on connections from the matrix.
		var door_config: Array[bool] = [false, false, false, false]  # [top, left, bottom, right]
		var room = _rooms[i]
		if room.neighbours.top != -1:
			door_config[0] = true
		if room.neighbours.left != -1:
			door_config[1] = true
		if room.neighbours.bottom != -1:
			door_config[2] = true
		if room.neighbours.right != -1:
			door_config[3] = true
		
		# Apply door configuration (for door placement/dimension data) and open all doors.
		scene_instance.door_config = door_config

		# Compute world position relative to the parent Node2D.
		var world_position = _room_positions[i]
		scene_instance.position = world_position

		# Disable and hide all rooms by default
		scene_instance.disable()
		
		scene_instance.wall_tilemap.tile_set = _floor.tile_set
		scene_instance.floor_tilemap.tile_set = _floor.tile_set
		room_parent.add_child(scene_instance)
		await room_parent.get_tree().process_frame
	
func _get_tlbr_string(room: Dungen.Room) -> String:
	# Convert the room's neighbor connections to a TLBR string (1 for connection, 0 for no connection)
	var tlbr = ""
	tlbr += "1" if room.neighbours.top != -1 else "0"
	tlbr += "1" if room.neighbours.left != -1 else "0"
	tlbr += "1" if room.neighbours.bottom != -1 else "0"
	tlbr += "1" if room.neighbours.right != -1 else "0"
	return tlbr

func _try_get_special_room(tlbr_string: String) -> PackedScene:
	# Get all special enemy rooms
	var special_rooms = Lookup.get_room_pool(_floor.room_pool).special
	
	# Filter rooms that match the TLBR pattern and haven't been used yet
	var matching_rooms: Array[Lookup.SpecialEnemyRoom] = []
	for special_room in special_rooms:
		if special_room.tlbr == tlbr_string and not _used_special_rooms.has(special_room.scene):
			matching_rooms.append(special_room)
	
	# If we have matching rooms, pick one randomly and mark it as used
	if matching_rooms.size() > 0:
		var random_index = randi() % matching_rooms.size()
		var selected_room = matching_rooms[random_index]
		_used_special_rooms.append(selected_room.scene)
		return selected_room.scene
	
	return null
