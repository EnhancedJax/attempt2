extends RefCounted

const ENEMY_SCENE_PATHS: Array[String] = [
	"res://entities/enemies/skeleton/skeleton.tscn",
	"res://entities/enemies/acolyte/acolyte.tscn",
	"res://entities/bosses/golem/golem.tscn",
]

const SKIP_SCRIPT_DIRS: Array[String] = [
	"addons",
	"tests",
]

## Legacy unused template explicitly excluded per AGENTS.md guardrails.
const SKIP_SCRIPT_PATHS: Array[String] = [
	"res://weapons/ally/shotgun/shotgun_bullet.gd",
]


func get_tests() -> Array[String]:
	return [
		"test_all_active_scripts_compile",
		"test_autoloads_and_pickup_scene_valid",
		"test_all_ally_weapons_instantiate",
		"test_all_enemy_weapons_instantiate",
		"test_all_utilities_instantiate",
		"test_all_rooms_instantiate_and_valid",
		"test_all_routes_instantiate",
		"test_enemies_and_bosses_valid",
		"test_collision_layers_contract",
	]


func test_all_active_scripts_compile(ctx: TestContext) -> bool:
	var script_paths: Array[String] = []
	_collect_gd_scripts("res://", script_paths)
	ctx.assert_gt(float(script_paths.size()), 20.0, "discovered active project scripts")

	var loaded_count: int = 0
	for path: String in script_paths:
		if SKIP_SCRIPT_PATHS.has(path):
			continue
		var res: Resource = load(path)
		if res == null or not (res is GDScript):
			ctx.fail("script compiles", "failed to load %s" % path)
		else:
			loaded_count += 1
	ctx.assert_gt(float(loaded_count), 20.0, "all %d active scripts compiled cleanly" % loaded_count)
	return true


func test_autoloads_and_pickup_scene_valid(ctx: TestContext) -> bool:
	ctx.assert_not_null(ctx.main_node, "Main autoload exists")
	ctx.assert_not_null(ctx.lookup_node, "Lookup autoload exists")
	ctx.assert_not_null(ctx.router_node, "Router autoload exists")
	ctx.assert_not_null(ctx.pickup_manager_node, "PickupManager autoload exists")
	ctx.assert_not_null(ctx.dungen_node, "Dungen autoload exists")
	ctx.assert_not_null(ctx.ggs_node, "GGS autoload exists")

	# Regression test: cyclic preload between Main and floor_item.tscn caused an empty PackedScene.
	var floor_item_scene: PackedScene = ctx.pickup_manager_node.floor_item as PackedScene
	ctx.assert_not_null(floor_item_scene, "PickupManager.floor_item is a PackedScene")
	ctx.assert_true(floor_item_scene.can_instantiate(), "PickupManager.floor_item can instantiate")
	var inst: Node = floor_item_scene.instantiate()
	ctx.assert_not_null(inst, "floor_item instantiates non-null")
	ctx.assert_true(inst is InteractionSource, "floor_item root extends InteractionSource")
	if inst != null:
		inst.free()
	return true


func test_all_ally_weapons_instantiate(ctx: TestContext) -> bool:
	var weapon_ids: Array[int] = ctx.lookup_node.get_all_ally_weapon_ids()
	ctx.assert_gt(float(weapon_ids.size()), 0.0, "ally weapon table is non-empty")

	for weapon_id: int in weapon_ids:
		var weapon_data: Object = ctx.lookup_node.get_weapon(weapon_id, true)
		ctx.assert_not_null(weapon_data, "ally weapon %d metadata exists" % weapon_id)
		if weapon_data == null:
			continue
		var label_prefix: String = "ally weapon %d (%s)" % [weapon_id, str(weapon_data.name)]
		var scene: PackedScene = weapon_data.scene as PackedScene
		ctx.assert_not_null(scene, "%s scene loaded" % label_prefix)
		ctx.assert_true(scene != null and scene.can_instantiate(), "%s scene can instantiate" % label_prefix)

		var tex: Texture2D = ctx.lookup_node.get_weapon_texture(weapon_id, weapon_data, true)
		ctx.assert_not_null(tex, "%s static.png texture loads" % label_prefix)

		if scene != null and scene.can_instantiate():
			var node: Node = scene.instantiate()
			ctx.assert_true(node is WeaponBase, "%s extends WeaponBase" % label_prefix)
			if node is WeaponBase:
				var weapon_node: WeaponBase = node as WeaponBase
				ctx.assert_not_null(weapon_node.bullet_spawner, "%s has bullet_spawner wired" % label_prefix)
				ctx.assert_true(weapon_node.mag_size == -1 or weapon_node.mag_size > 0, "%s has valid mag_size" % label_prefix)
			if node != null:
				node.free()
	return true


func test_all_enemy_weapons_instantiate(ctx: TestContext) -> bool:
	var raw_file: FileAccess = FileAccess.open("res://tables/enemy_weapon_data.json", FileAccess.READ)
	ctx.assert_not_null(raw_file, "enemy_weapon_data.json opens")
	if raw_file == null:
		return true
	var parsed: Variant = JSON.parse_string(raw_file.get_as_text())
	raw_file.close()
	ctx.assert_true(parsed is Dictionary, "enemy_weapon_data.json parses cleanly")
	if not (parsed is Dictionary):
		return true

	var keys: Array = parsed.keys()
	ctx.assert_gt(float(keys.size()), 0.0, "enemy weapon table is non-empty")
	for key_val: Variant in keys:
		var weapon_id: int = int(key_val)
		var weapon_data: Object = ctx.lookup_node.get_weapon(weapon_id, false)
		ctx.assert_not_null(weapon_data, "enemy weapon %d metadata exists" % weapon_id)
		if weapon_data == null:
			continue
		var label_prefix: String = "enemy weapon %d (%s)" % [weapon_id, str(weapon_data.name)]
		var scene: PackedScene = weapon_data.scene as PackedScene
		ctx.assert_not_null(scene, "%s scene loaded" % label_prefix)
		ctx.assert_true(scene != null and scene.can_instantiate(), "%s scene can instantiate" % label_prefix)
		if scene != null and scene.can_instantiate():
			var node: Node = scene.instantiate()
			ctx.assert_true(node is WeaponBase, "%s extends WeaponBase" % label_prefix)
			if node is WeaponBase:
				var weapon_node: WeaponBase = node as WeaponBase
				ctx.assert_not_null(weapon_node.bullet_spawner, "%s has bullet_spawner wired" % label_prefix)
			if node != null:
				node.free()
	return true


func test_all_utilities_instantiate(ctx: TestContext) -> bool:
	var utility_ids: Array[int] = ctx.lookup_node.get_droppable_utilities()
	ctx.assert_gt(float(utility_ids.size()), 0.0, "utility table has droppable utilities")

	for utility_id: int in utility_ids:
		var utility_data: Object = ctx.lookup_node.get_utility(utility_id)
		ctx.assert_not_null(utility_data, "utility %d metadata exists" % utility_id)
		if utility_data == null:
			continue
		var label_prefix: String = "utility %d (%s)" % [utility_id, str(utility_data.name)]
		var scene: PackedScene = utility_data.scene as PackedScene
		ctx.assert_not_null(scene, "%s scene loaded" % label_prefix)
		ctx.assert_true(scene != null and scene.can_instantiate(), "%s scene can instantiate" % label_prefix)

		var tex: Texture2D = ctx.lookup_node.get_utility_texture(utility_id, utility_data)
		ctx.assert_not_null(tex, "%s static.png texture loads" % label_prefix)

		if scene != null and scene.can_instantiate():
			var node: Node = scene.instantiate()
			ctx.assert_true(node is UtilityBase, "%s extends UtilityBase" % label_prefix)
			if node is UtilityBase:
				var util_node: UtilityBase = node as UtilityBase
				ctx.assert_gt(float(util_node.max_charges), 0.0, "%s has max_charges > 0" % label_prefix)
			if node != null:
				node.free()
	return true


func test_all_rooms_instantiate_and_valid(ctx: TestContext) -> bool:
	var pool: Object = ctx.lookup_node.get_room_pool("1")
	ctx.assert_not_null(pool, "level 1 room pool exists")
	if pool == null:
		return true

	_validate_room_list(ctx, "entrance", pool.entrance, true, false)
	_validate_room_list(ctx, "exit", pool.exit, true, false)
	_validate_room_list(ctx, "boss_prep", pool.boss_prep, false, false)
	_validate_room_list(ctx, "loot", pool.loot, false, false)
	_validate_room_list(ctx, "shop", pool.shop, false, false)
	_validate_room_list(ctx, "enemy", pool.enemy, false, true)
	_validate_room_list(ctx, "boss", pool.boss, false, true)

	var special_scenes: Array[PackedScene] = []
	for special_entry: Object in pool.special:
		if special_entry.scene is PackedScene:
			special_scenes.append(special_entry.scene as PackedScene)
	if not special_scenes.is_empty():
		_validate_room_list(ctx, "special_enemy", special_scenes, false, true)
	return true


func test_all_routes_instantiate(ctx: TestContext) -> bool:
	var root_route: Route = ctx.router_node.routes as Route
	ctx.assert_not_null(root_route, "Router.routes resource loaded")
	if root_route == null:
		return true

	var visited_paths: Array[String] = []
	_validate_route_recursive(ctx, root_route, visited_paths)
	ctx.assert_ge(float(visited_paths.size()), 4.0, "at least 4 distinct route scenes validated")
	return true


func test_enemies_and_bosses_valid(ctx: TestContext) -> bool:
	for path: String in ENEMY_SCENE_PATHS:
		var scene: PackedScene = load(path) as PackedScene
		ctx.assert_not_null(scene, "%s loads" % path)
		if scene == null:
			continue
		ctx.assert_true(scene.can_instantiate(), "%s can instantiate" % path)
		var inst: Node = scene.instantiate()
		ctx.assert_true(inst is EntityBase, "%s extends EntityBase" % path)
		if inst is EntityBase:
			var entity: EntityBase = inst as EntityBase
			ctx.assert_false(entity.is_ally, "%s has is_ally == false" % path)
			ctx.assert_true(entity.is_in_group("enemies"), "%s is in 'enemies' group" % path)
			ctx.assert_not_null(entity.get_node_or_null("HealthComponent"), "%s has HealthComponent" % path)
			ctx.assert_not_null(entity.get_node_or_null("HurtboxComponent"), "%s has HurtboxComponent" % path)
			ctx.assert_not_null(entity.get_node_or_null("StateMachine"), "%s has StateMachine" % path)
		if inst != null:
			inst.free()
	return true


func test_collision_layers_contract(ctx: TestContext) -> bool:
	# Layer 2: Player body & enemy projectiles
	var player_scene: PackedScene = load("res://entities/player/player.tscn") as PackedScene
	ctx.assert_not_null(player_scene, "player.tscn loads")
	if player_scene != null:
		var player: CharacterBody2D = player_scene.instantiate() as CharacterBody2D
		ctx.assert_true(player.get_collision_layer_value(2), "player body is on collision layer 2")
		var p_hurtbox: Area2D = player.get_node_or_null("HurtboxComponent") as Area2D
		ctx.assert_not_null(p_hurtbox, "player has HurtboxComponent")
		if p_hurtbox != null:
			ctx.assert_true(p_hurtbox.get_collision_mask_value(2), "player hurtbox masks layer 2")
		player.free()

	# Layer 3: Enemy bodies & player projectiles
	for path: String in ENEMY_SCENE_PATHS:
		var enemy_scene: PackedScene = load(path) as PackedScene
		if enemy_scene == null:
			continue
		var enemy: CharacterBody2D = enemy_scene.instantiate() as CharacterBody2D
		ctx.assert_true(enemy.get_collision_layer_value(3), "%s body is on collision layer 3" % path)
		var e_hurtbox: Area2D = enemy.get_node_or_null("HurtboxComponent") as Area2D
		if e_hurtbox != null:
			ctx.assert_true(e_hurtbox.get_collision_mask_value(3), "%s hurtbox masks layer 3" % path)
		enemy.free()

	# Layer 4: Environment hurtables (Box)
	var box_scene: PackedScene = load("res://scenes/rooms/misc/box.tscn") as PackedScene
	ctx.assert_not_null(box_scene, "box.tscn loads")
	if box_scene != null:
		var box: StaticBody2D = box_scene.instantiate() as StaticBody2D
		ctx.assert_true(box.get_collision_layer_value(4), "box is on collision layer 4")
		var b_hurtbox: Area2D = box.get_node_or_null("HurtboxComponent") as Area2D
		ctx.assert_not_null(b_hurtbox, "box has HurtboxComponent")
		if b_hurtbox != null:
			ctx.assert_true(b_hurtbox.get_collision_mask_value(2), "box hurtbox masks layer 2")
			ctx.assert_true(b_hurtbox.get_collision_mask_value(3), "box hurtbox masks layer 3")
		box.free()
	return true


func _collect_gd_scripts(dir_path: String, out: Array[String]) -> void:
	var dir: DirAccess = DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while not entry.is_empty():
		if not entry.begins_with("."):
			var full_path: String = dir_path.path_join(entry)
			if dir.current_is_dir():
				if not SKIP_SCRIPT_DIRS.has(entry):
					_collect_gd_scripts(full_path, out)
			elif entry.ends_with(".gd"):
				out.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _validate_room_list(
	ctx: TestContext,
	category: String,
	scenes: Array[PackedScene],
	require_elevator: bool,
	require_waves: bool
) -> void:
	ctx.assert_gt(float(scenes.size()), 0.0, "room pool '%s' is non-empty" % category)
	for scene: PackedScene in scenes:
		var path: String = scene.resource_path
		ctx.assert_true(scene.can_instantiate(), "room %s can instantiate" % path)
		if not scene.can_instantiate():
			continue
		var inst: Node = scene.instantiate()
		ctx.assert_true(inst is RoomBase, "room %s extends RoomBase" % path)
		if inst is RoomBase:
			var room: RoomBase = inst as RoomBase
			ctx.assert_not_null(room.wall_tilemap, "room %s has wall_tilemap" % path)
			ctx.assert_not_null(room.floor_tilemap, "room %s has floor_tilemap" % path)
			ctx.assert_true(room.dimension.x > 0 and room.dimension.y > 0, "room %s has positive dimension" % path)
			if room.floor_tilemap != null:
				ctx.assert_gt(float(room.floor_tilemap.get_used_cells().size()), 0.0, "room %s has floor tiles" % path)
			if require_elevator:
				ctx.assert_not_null(room.elevator, "room %s has elevator wired" % path)
			if require_waves:
				ctx.assert_not_null(room.waves_data, "room %s has waves_data" % path)
				if room.waves_data != null:
					ctx.assert_gt(float(room.waves_data.waves.size()), 0.0, "room %s has at least 1 wave" % path)
					for wave: Wave in room.waves_data.waves:
						for enemy_props: WaveEnemyProps in wave.wave_enemies:
							ctx.assert_not_null(enemy_props.enemy, "room %s wave enemy PackedScene is set" % path)
							ctx.assert_true(
								enemy_props.enemy != null and enemy_props.enemy.can_instantiate(),
								"room %s wave enemy can instantiate" % path
							)
							ctx.assert_gt(float(enemy_props.spawn_count), 0.0, "room %s wave enemy spawn_count > 0" % path)
		if inst != null:
			inst.free()


func _validate_route_recursive(ctx: TestContext, route: Route, visited_paths: Array[String]) -> void:
	ctx.assert_true(not route.name.is_empty(), "route has non-empty name")
	ctx.assert_not_null(route.scene, "route '%s' has PackedScene" % route.name)
	if route.scene != null:
		var path: String = route.scene.resource_path
		if not visited_paths.has(path):
			visited_paths.append(path)
			ctx.assert_true(route.scene.can_instantiate(), "route '%s' (%s) can instantiate" % [route.name, path])
			var inst: Node = route.scene.instantiate()
			ctx.assert_not_null(inst, "route '%s' instantiated" % route.name)
			if inst != null:
				inst.free()
	for sub: Route in route.subroutes:
		_validate_route_recursive(ctx, sub, visited_paths)
