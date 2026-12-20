extends Node

const floor_item = preload("res://scenes/interactions/floor_item/floor_item.tscn")
const heart_full = preload("res://tables/pickups/heart/heart.png")
const heart_half = preload("res://tables/pickups/heart/heart_half.png")
const ammo_full_tex: Texture2D = preload("res://tables/pickups/ammo/ammo_full.png")
const ammo_partial_tex: Texture2D = preload("res://tables/pickups/ammo/ammo_partial.png")
const ammo_pickup_sfx: AudioStream = preload("res://tables/pickups/ammo/ammo_pickup.wav")

var _ammo_sfx_player: AudioStreamPlayer = null

# All actions should have first parameter as InteractionSource, and params as Array[int]
# InteractionSource will store the passed array of parameters. If an interaction needs to be registered, you can update the InteractionSource's parameters, and call 
#region Heart pickup

func spawn_heart(global_position: Vector2, is_full_heart: bool = true, have_price: bool = false) -> void:
	var price: int = -1
	var heart_texture: Texture2D = heart_full
	var heart_label: String = "Heart"
	if not is_full_heart:
		heart_texture = heart_half
		heart_label = "Half a heart"
	if have_price:
		price = Lookup.get_pickups_cost(Lookup.PICKUPS.HEART if is_full_heart else Lookup.PICKUPS.HALF_HEART)
	var full_flag: int = 1 if is_full_heart else 0
	var params: Array[int] = [full_flag]
	_spawn_pickup(_action_pickup_heart, params, global_position, heart_label, heart_texture, price)

func _action_pickup_heart(ref: InteractionSource, params: Array[int]) -> void:
	var is_full_heart: bool = params[0] == 1
	Main.player.pickup_heart(is_full_heart)
	Main.deregister_interaction(ref.i)
	ref.queue_free()

#region Ammo pickup

func spawn_ammo(global_position: Vector2, is_full_ammo: bool = false, have_price: bool = false) -> void:
	var price: int = -1
	var tex: Texture2D = ammo_full_tex if is_full_ammo else ammo_partial_tex
	var label_text: String = "Full Ammo Box" if is_full_ammo else "Ammo Spread Box"
	if have_price:
		price = Lookup.get_pickups_cost(Lookup.PICKUPS.AMMO_FULL if is_full_ammo else Lookup.PICKUPS.AMMO_PARTIAL)
	var full_flag: int = 1 if is_full_ammo else 0
	_spawn_pickup(_action_pickup_ammo, [full_flag], global_position, label_text, tex, price)

func _action_pickup_ammo(ref: InteractionSource, params: Array[int]) -> void:
	var is_full_ammo: bool = params[0] == 1
	if Main.player == null or not is_instance_valid(Main.player):
		return
	var refilled: bool = Main.player.pickup_ammo(is_full_ammo)
	if not refilled:
		if ref.i != null and ref.i.price > 0:
			Main.update_coins(ref.i.price)
		if Main.interaction_label != null:
			Main.interaction_label.shake()
		Main.player.show_status_label("AMMO FULL")
		return
	_play_ammo_pickup_sfx()
	Main.deregister_interaction(ref.i)
	ref.queue_free()

func _play_ammo_pickup_sfx() -> void:
	if _ammo_sfx_player == null:
		_ammo_sfx_player = AudioStreamPlayer.new()
		_ammo_sfx_player.stream = ammo_pickup_sfx
		_ammo_sfx_player.bus = "Sound"
		_ammo_sfx_player.volume_db = -4.0
		add_child(_ammo_sfx_player)
	_ammo_sfx_player.pitch_scale = randf_range(0.95, 1.08)
	_ammo_sfx_player.play()

#region Weapon pickup

func spawn_weapon(global_position: Vector2, weapon_id: int = -1, have_price: bool = false) -> void:
	var price = -1
	if weapon_id == -1:
		var weapons = Lookup.get_droppable_items()
		weapon_id = weapons[randi() % weapons.size()]
	if have_price:
		price = Lookup.get_item_cost(weapon_id)
	
	var l = Lookup.get_weapon(weapon_id).name
	var t = Lookup.get_weapon_texture(weapon_id)
	_spawn_pickup(_action_pickup_weapon, [weapon_id], global_position, l, t, price)

func _action_pickup_weapon(ref: InteractionSource, params: Array[int]) -> void:
	var weapon_id: int = params[0]
	if not ref.has_counted_find:
		ref.has_counted_find = true
		var find_result: ArsenalProgress.FindRecordResult = Lookup.record_weapon_find(weapon_id)
		var picked_weapon: Lookup.WeaponType = Lookup.get_weapon(weapon_id)
		if picked_weapon != null:
			_notify_arsenal_find(picked_weapon.name, find_result)
	var dropped_weapon_id: int = Main.player.pickup_weapon(weapon_id)
	if dropped_weapon_id != -1:
		ref.i_params = [dropped_weapon_id]
		ref.has_counted_find = true
		ref.update_item_meta(Lookup.get_weapon(dropped_weapon_id).name, Lookup.get_weapon_texture(dropped_weapon_id))
		ref.i.price = -1
		Main.reregister_interaction(ref.i)
	else:
		Main.deregister_interaction(ref.i)
		ref.queue_free()

#region Utility pickup

func spawn_utility(global_position: Vector2, utility_id: int = -1, have_price: bool = false) -> void:
	var price: int = -1
	if utility_id == -1:
		var utilities: Array[int] = Lookup.get_droppable_utilities()
		if utilities.is_empty():
			return
		utility_id = utilities[randi() % utilities.size()]
	var utility: Lookup.UtilityType = Lookup.get_utility(utility_id)
	if utility == null or utility.scene == null:
		return
	if have_price:
		price = Lookup.get_utility_cost(utility_id)
	var label_text: String = utility.name
	var tex: Texture2D = Lookup.get_utility_texture(utility_id, utility)
	_spawn_pickup(_action_pickup_utility, [utility_id], global_position, label_text, tex, price)

func _action_pickup_utility(ref: InteractionSource, params: Array[int]) -> void:
	var utility_id: int = params[0]
	if not ref.has_counted_find:
		ref.has_counted_find = true
		var find_result: ArsenalProgress.FindRecordResult = Lookup.record_utility_find(utility_id)
		var picked_util: Lookup.UtilityType = Lookup.get_utility(utility_id)
		if picked_util != null:
			_notify_arsenal_find(picked_util.name, find_result)
	var dropped_utility_id: int = Main.player.pickup_utility(utility_id)
	if dropped_utility_id != -1:
		var dropped: Lookup.UtilityType = Lookup.get_utility(dropped_utility_id)
		ref.i_params = [dropped_utility_id]
		ref.has_counted_find = true
		ref.update_item_meta(dropped.name, Lookup.get_utility_texture(dropped_utility_id, dropped))
		ref.i.price = -1
		Main.reregister_interaction(ref.i)
	else:
		Main.deregister_interaction(ref.i)
		ref.queue_free()


func _notify_arsenal_find(item_name: String, result: ArsenalProgress.FindRecordResult) -> void:
	if result.just_unlocked:
		_play_ammo_pickup_sfx()
		if Main.hud != null:
			Main.show_title_ui("ARSENAL UNLOCKED: %s" % [item_name.to_upper()])
		if Main.player != null and is_instance_valid(Main.player):
			Main.player.show_status_label("UNLOCKED: %s!" % [item_name])
	elif not result.was_already_unlocked and Main.player != null and is_instance_valid(Main.player):
		Main.player.show_status_label("%s (%d/%d)" % [item_name, result.new_count, ArsenalProgress.UNLOCK_FINDS_REQUIRED])

#region Internals

func _spawn_pickup(callable: Callable, params : Array[int], _pos: Vector2, label: String, texture: Texture2D, price: int) -> void:
	var ref = floor_item.instantiate()
	Main.spawn_node(ref, _pos, 3)
	ref.register(callable, params, price) # register after adding to tree for label position to update.
	ref.update_item_meta(label, texture)
