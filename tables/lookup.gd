extends Node

const ALLY_WEAPONS_DATA_PATH = "res://tables/player_weapon_data.json"
const ENEMY_WEAPONS_DATA_PATH = "res://tables/enemy_weapon_data.json"
const UTILITIES_DATA_PATH: String = "res://tables/utility_data.json"
const ROOM_DATA_PATH = "res://tables/room_data.json"
var _ally_weapons: Dictionary = {}
var _enemy_weapons: Dictionary = {}
var _utilities: Array[UtilityType] = []
var _texture_cache: Dictionary = {}
var _room_pools: Array[RoomScenesList] = []
var arsenal: ArsenalProgress = ArsenalProgress.new()

class SpecialEnemyRoom:
	var scene: PackedScene
	var tlbr: String

	func _init(p_scene: PackedScene, p_tlbr: String) -> void:
		scene = p_scene
		tlbr = p_tlbr

class WeaponType:
	var id: int
	var name: String
	var player_tooltip: String
	var scene: PackedScene
	var rarity: int
	var static_image: String # we only create texture when needed

class UtilityType:
	var id: int
	var name: String
	var player_tooltip: String
	var scene: PackedScene
	var rarity: int
	var static_image: String
	var code_name: String

class RoomScenesList:
	var pool_id: String
	var special: Array[SpecialEnemyRoom] = []
	var entrance: Array[PackedScene] = []
	var shop: Array[PackedScene] = []
	var enemy: Array[PackedScene] = []
	var boss: Array[PackedScene] = []
	var boss_prep : Array[PackedScene] = []
	var loot: Array[PackedScene] = []
	var exit: Array[PackedScene] = []

enum PICKUPS {
	HEART,
	HALF_HEART,
	AMMO_PARTIAL,
	AMMO_FULL,
}

func _ready() -> void:
	_load_ally_weapons()
	_load_enemy_weapons()
	_load_utilities()
	_load_rooms()
	_init_arsenal()


func _init_arsenal() -> void:
	var weapon_ids: Array[int] = get_all_ally_weapon_ids()
	var utility_ids: Array[int] = get_droppable_utilities()
	arsenal.initialize(weapon_ids, utility_ids)


func get_all_ally_weapon_ids() -> Array[int]:
	var ids: Array[int] = []
	for k: Variant in _ally_weapons.keys():
		ids.append(int(k))
	ids.sort()
	return ids


func record_weapon_find(weapon_id: int) -> ArsenalProgress.FindRecordResult:
	return arsenal.record_weapon_find(weapon_id)


func record_utility_find(utility_id: int) -> ArsenalProgress.FindRecordResult:
	return arsenal.record_utility_find(utility_id)


func get_selected_loadout_weapons() -> Array[int]:
	return arsenal.get_loadout_weapons()


func get_selected_loadout_utility() -> int:
	return arsenal.get_loadout_utility()

func _load_ally_weapons() -> void:
	if FileAccess.file_exists(ALLY_WEAPONS_DATA_PATH):
		var file = FileAccess.open(ALLY_WEAPONS_DATA_PATH, FileAccess.READ)
		var json_object = JSON.parse_string(file.get_as_text())
		if json_object:
			for key in json_object:
				var weapon = json_object[key]
				var new_weapon = WeaponType.new()
				new_weapon.id = int(key)
				new_weapon.name = weapon.name
				var path_name = weapon.code_name
				new_weapon.player_tooltip = weapon.desc
				var scene_path = "res://weapons/ally/%s/%s.tscn" % [path_name, path_name]
				print(scene_path)
				new_weapon.scene = load(scene_path)
				new_weapon.rarity = weapon.rarity
				new_weapon.static_image = "res://weapons/ally/%s/static.png" % [path_name]
				_ally_weapons[int(key)] = new_weapon

func _load_enemy_weapons() -> void:
	if FileAccess.file_exists(ENEMY_WEAPONS_DATA_PATH):
		var file = FileAccess.open(ENEMY_WEAPONS_DATA_PATH, FileAccess.READ)
		var json_object = JSON.parse_string(file.get_as_text())
		if json_object:
			for key in json_object:
				var weapon = json_object[key]
				var new_weapon = WeaponType.new()
				new_weapon.id = int(key)
				new_weapon.name = weapon.name
				var scene_path = "res://weapons/enemy/%s/%s.tscn" % [weapon.name.to_lower().replace(" ", "_"), weapon.name.to_lower().replace(" ", "_")]
				print(scene_path)
				new_weapon.scene = load(scene_path)
				_enemy_weapons[int(key)] = new_weapon

func _load_utilities() -> void:
	_utilities.clear()
	if not FileAccess.file_exists(UTILITIES_DATA_PATH):
		return
	var file: FileAccess = FileAccess.open(UTILITIES_DATA_PATH, FileAccess.READ)
	var json_object: Variant = JSON.parse_string(file.get_as_text())
	if json_object == null:
		push_error("Failed to parse utility data JSON")
		return
	for key: String in json_object:
		var utility_entry: Variant = json_object[key]
		var new_utility: UtilityType = UtilityType.new()
		new_utility.id = int(key)
		new_utility.name = String(utility_entry["name"])
		new_utility.player_tooltip = String(utility_entry["desc"])
		new_utility.rarity = int(utility_entry["rarity"])
		new_utility.code_name = String(utility_entry["code_name"])
		var scene_path: String = "res://weapons/utilities/%s/%s.tscn" % [new_utility.code_name, new_utility.code_name]
		if ResourceLoader.exists(scene_path):
			new_utility.scene = load(scene_path) as PackedScene
		new_utility.static_image = "res://weapons/utilities/%s/static.png" % [new_utility.code_name]
		_utilities.append(new_utility)

func _load_rooms():
	if not FileAccess.file_exists(ROOM_DATA_PATH):
		push_error("Room data file not found")
		return
		
	var file = FileAccess.open(ROOM_DATA_PATH, FileAccess.READ)
	var json_object = JSON.parse_string(file.get_as_text())
	if not json_object:
		push_error("Failed to parse room data JSON")
		return
		
	for pool_id: String in json_object:
		var pool: RoomScenesList = RoomScenesList.new()
		pool.pool_id = pool_id
		_room_pools.append(pool)
		var level_data: Variant = json_object[pool_id]
		for room_type in level_data:
			var scenes: Array[PackedScene]
			match room_type:
				"entrance": scenes = pool.entrance
				"shop": scenes = pool.shop
				"enemy": scenes = pool.enemy
				"boss": scenes = pool.boss
				"boss_prep": scenes = pool.boss_prep
				"loot": scenes = pool.loot
				"exit": scenes = pool.exit

			for room in level_data[room_type]:
				var path: String
				if room_type == "enemy" and room.has("id"):
					path = "res://scenes/rooms/level%s/%s.tscn" % [pool_id, room["id"]]
					var scene: PackedScene = load(path)
					if scene:
						if room.has("tlbr") and room["tlbr"] != "1111":
							pool.special.append(SpecialEnemyRoom.new(scene, room["tlbr"]))
						else:
							scenes.append(scene)
				else:
					path = "res://scenes/rooms/level%s/%s.tscn" % [pool_id, room]
					var scene: PackedScene = load(path)
					if scene:
						scenes.append(scene)

func get_room_pool(pool_id: String) -> RoomScenesList:
	for pool: RoomScenesList in _room_pools:
		if pool.pool_id == pool_id:
			return pool
	push_error("Unknown room pool " + pool_id)
	return null

func get_droppable_items() -> Array[Variant]:
	return _ally_weapons.keys()

func get_droppable_utilities() -> Array[int]:
	var ids: Array[int] = []
	for utility: UtilityType in _utilities:
		if utility.scene != null:
			ids.append(utility.id)
	return ids

func get_utility(id: int) -> UtilityType:
	for utility: UtilityType in _utilities:
		if utility.id == id:
			return utility
	push_error("Utility with id %d not found" % id)
	return null

func get_utility_texture(id: int, _utility: UtilityType = null) -> Texture2D:
	var utility: UtilityType = _utility
	if utility == null:
		utility = get_utility(id)
	if utility != null:
		if utility.static_image in _texture_cache:
			return _texture_cache[utility.static_image] as Texture2D
		if ResourceLoader.exists(utility.static_image):
			var texture: Texture2D = ResourceLoader.load(utility.static_image) as Texture2D
			_texture_cache[utility.static_image] = texture
			return texture
	return null

func get_utility_cost(utility_id: int, _rarity: int = -1, level: int = 1) -> int:
	var rarity: int = _rarity
	if rarity == -1:
		var utility: UtilityType = get_utility(utility_id)
		if utility != null:
			rarity = utility.rarity
		else:
			rarity = 0
	var price: int = int(15.0 * float(rarity + 1) * 1.1 * float(level))
	return price

func get_weapon(id: int, is_ally: bool = true) -> WeaponType:
	var weapons_dict = _ally_weapons if is_ally else _enemy_weapons
	if weapons_dict.has(id):
		return weapons_dict[id]
	push_error("Weapon with id %d not found" % id)
	return null

func get_weapon_texture(id: int, _weapon: WeaponType = null, is_ally: bool = true) -> CompressedTexture2D:
	var weapon = _weapon
	if not weapon:
		weapon = get_weapon(id, is_ally)
	if weapon:
		if weapon.static_image in _texture_cache:
			return _texture_cache[weapon.static_image]
		var texture = ResourceLoader.load(weapon.static_image)
		_texture_cache[weapon.static_image] = texture
		return texture
	return null

func clear_texture_cache() -> void:
	_texture_cache.clear()

func get_room_list(room_type: Dungen.RoomType, pool_id: String = "1") -> Array[PackedScene]:
	var pool: RoomScenesList = get_room_pool(pool_id)
	match room_type:
		Dungen.RoomType.ENTRANCE:
			return pool.entrance
		Dungen.RoomType.SHOP:
			return pool.shop
		Dungen.RoomType.BOSS:
			return pool.boss
		Dungen.RoomType.BOSS_PREP:
			return pool.boss_prep
		Dungen.RoomType.LOOT:
			return pool.loot
		Dungen.RoomType.ENEMY:
			return pool.enemy
		Dungen.RoomType.EXIT:
			return pool.exit
	return []

func get_item_cost(weapon_id: int, _rarity: int = -1, level: int = 1) -> int:
	var rarity = _rarity
	if rarity == -1:
		var weapon = get_weapon(weapon_id)
		rarity = weapon.rarity
		
	var price =  15 * (rarity + 1) * 1.1 * level
	return price

func get_pickups_cost(pickup_type: PICKUPS) -> int:
	match pickup_type:
		PICKUPS.HEART: return 10
		PICKUPS.HALF_HEART: return 5
		PICKUPS.AMMO_PARTIAL: return 12
		PICKUPS.AMMO_FULL: return 20
		_: return 0

func get_special_enemy_room_list() -> Array[SpecialEnemyRoom]:
	return get_room_pool("1").special
