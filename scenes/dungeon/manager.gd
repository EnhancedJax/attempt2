class_name DungeonManager extends Node2D

@export var floor_layer: TileMapLayer
@export var decal_layer: TileMapLayer
@export var wall_layer: TileMapLayer

var rooms : Array[Dungen.Room] = []
var room_scenes : Array[RoomBase] = []
var drawer : DungeonCorridorDrawer = null

var _last_enabled_rooms : Array[RoomBase] = []

func _ready() -> void:
	Main.signal_player_room_changed.connect(_on_player_room_changed)

func clear_floor() -> void:
	_last_enabled_rooms.clear()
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
	_last_enabled_rooms = scenes_to_enable

# /* --- Registering and deregister --- */

func register_all_rooms() -> void:
	for i in self.room_scenes.size():
		var scene: RoomBase = self.room_scenes[i]
	
		scene.signal_player_entered.connect(Main._on_player_room_entered.bind(i, scene))
		scene.signal_room_cleared.connect(Main._on_player_room_cleared)
