extends RefCounted

var _root_instance: Node = null


func get_tests() -> Array[String]:
	return [
		"test_boot_and_start_run_flow",
		"test_pickup_manager_spawns_all_pickup_types",
		"test_player_weapon_pickup_and_ammo_refill",
		"test_player_damage_shield_and_heal",
		"test_player_death_game_over_and_continue_revive",
		"test_pause_and_return_to_menu_resets_state",
	]


func test_boot_and_start_run_flow(ctx: TestContext) -> bool:
	var root_scene: PackedScene = load("res://root.tscn") as PackedScene
	ctx.assert_not_null(root_scene, "root.tscn loads")
	if root_scene == null:
		return true

	_root_instance = root_scene.instantiate()
	ctx.tree.root.add_child(_root_instance)

	# Wait for root.gd to route to main_menu
	var menu_ready: bool = await ctx.wait_until(func() -> bool:
		return ctx.router_node.history.size() > 0 and ctx.router_node.history[ctx.router_node.history.size() - 1].name == "main_menu"
	, 60)
	ctx.assert_true(menu_ready, "root routes to main_menu on boot")

	# Start run (exact action triggered by StartRunButton in GameStart)
	var nav_ok: bool = ctx.router_node.navigate("/game")
	ctx.assert_true(nav_ok, "Router.navigate('/game') succeeds")

	# Wait until dungeon finishes generating and player is placed in entrance room
	var run_ready: bool = await ctx.wait_until(func() -> bool:
		var m: Node = ctx.main_node
		if m.player == null or not is_instance_valid(m.player):
			return false
		if m.dungeon_manager == null or not is_instance_valid(m.dungeon_manager):
			return false
		return m.dungeon_manager.room_scenes.size() > 0 and m.player_room_at != null
	, 240)
	ctx.assert_true(run_ready, "dungeon generates and places player in entrance room")
	if not run_ready:
		return true

	var main_node: Node = ctx.main_node
	var player: Player = main_node.player as Player
	var dm: DungeonManager = main_node.dungeon_manager as DungeonManager

	ctx.assert_not_null(player, "Main.player registered")
	ctx.assert_false(player.is_dead, "player starts alive")
	ctx.assert_not_null(player.weapon_node, "player starts with equipped weapon")
	ctx.assert_not_null(main_node.camera, "Main.camera registered")
	ctx.assert_not_null(main_node.hud, "Main.hud registered")
	ctx.assert_not_null(main_node.interaction_label, "Main.interaction_label registered")

	ctx.assert_eq(main_node.player_room_at, dm.room_scenes[0], "player starts in entrance room 0")
	var teleport_pos: Vector2 = main_node.player_room_at.get_teleport_position()
	ctx.assert_true(dm.is_world_point_on_playable_floor(teleport_pos), "entrance teleport position is on playable floor")

	# Verify shop room spawned real InteractionSource pickups cleanly (regression check)
	var enemy_layer: Node = main_node.world_root.get_node_or_null("EnemyLayer")
	ctx.assert_not_null(enemy_layer, "World/EnemyLayer exists")
	if enemy_layer != null:
		var floor_item_count: int = 0
		for child: Node in enemy_layer.get_children():
			if child is InteractionSource:
				floor_item_count += 1
		ctx.assert_ge(float(floor_item_count), 5.0, "shop spawned at least 5 floor item pickups")

	return true


func test_pickup_manager_spawns_all_pickup_types(ctx: TestContext) -> bool:
	var main_node: Node = ctx.main_node
	var pm: Node = ctx.pickup_manager_node
	if main_node.world_root == null or not is_instance_valid(main_node.world_root):
		ctx.fail("active game world required for pickup spawn test")
		return true

	var enemy_layer: Node = main_node.world_root.get_node_or_null("EnemyLayer")
	ctx.assert_not_null(enemy_layer, "EnemyLayer present for pickup spawn")
	if enemy_layer == null:
		return true

	var before_count: int = enemy_layer.get_child_count()
	var origin: Vector2 = main_node.player.global_position + Vector2(64.0, 0.0)

	pm.spawn_heart(origin, true, false)
	pm.spawn_ammo(origin + Vector2(16.0, 0.0), false, false)
	pm.spawn_weapon(origin + Vector2(32.0, 0.0), 0, false)
	pm.spawn_utility(origin + Vector2(48.0, 0.0), 0, false)

	var after_count: int = enemy_layer.get_child_count()
	ctx.assert_eq(after_count - before_count, 4, "4 pickup types spawned into EnemyLayer")

	var spawned: Array[Node] = []
	for idx: int in range(before_count, after_count):
		var node: Node = enemy_layer.get_child(idx)
		spawned.append(node)
		ctx.assert_true(node is InteractionSource, "spawned pickup %d is InteractionSource" % idx)
		if node is InteractionSource:
			var src: InteractionSource = node as InteractionSource
			ctx.assert_not_null(src.i, "spawned pickup %d registered Interaction" % idx)
			if src.i != null:
				ctx.assert_true(not src.i.label.is_empty(), "spawned pickup %d has label" % idx)

	for node: Node in spawned:
		node.queue_free()
	await ctx.wait_frames(1)
	return true


func test_player_weapon_pickup_and_ammo_refill(ctx: TestContext) -> bool:
	var player: Player = ctx.main_node.player as Player
	ctx.assert_not_null(player, "player exists for weapon/ammo test")
	if player == null:
		return true

	# Pick up a finite-ammo weapon (shotgun id = 1)
	var dropped_id: int = player.pickup_weapon(1)
	ctx.assert_true(dropped_id >= -1, "pickup_weapon returns valid dropped id or -1")
	var active_weapon: WeaponBase = player.weapon_node as WeaponBase
	ctx.assert_not_null(active_weapon, "active weapon exists after pickup")
	if active_weapon == null:
		return true

	active_weapon.ensure_ammo_initialized()
	if not active_weapon.is_infinite_ammo():
		# When full, pickup_ammo should return false
		for w: WeaponBase in player.weapon_nodes:
			if w != null and not w.is_infinite_ammo():
				w.refill_ammo_full()
		ctx.assert_false(player.pickup_ammo(false), "pickup_ammo returns false when all weapons full")

		# Deplete active weapon and test spread + full refill
		active_weapon.mag_count = 0
		active_weapon.reserve_ammo = 0
		ctx.assert_true(player.can_pickup_ammo(), "can_pickup_ammo is true when depleted")
		ctx.assert_true(player.pickup_ammo(false), "spread ammo box refills depleted weapon")
		ctx.assert_gt(float(active_weapon.get_total_ammo()), 0.0, "total ammo increased after spread refill")

		if not active_weapon.is_ammo_full():
			ctx.assert_true(player.pickup_ammo(true), "full ammo box tops off active weapon")
			ctx.assert_true(active_weapon.is_ammo_full(), "active weapon is full after full ammo box")
	return true


func test_player_damage_shield_and_heal(ctx: TestContext) -> bool:
	var player: Player = ctx.main_node.player as Player
	ctx.assert_not_null(player, "player exists for combat test")
	if player == null:
		return true

	# Reset player combat state cleanly
	player.is_invincible = false
	player.is_shield_active = true
	player._health.health = player._health.MAX_HEALTH
	var start_hp: int = player._health.health

	var atk: AttackBase = AttackBase.new()
	atk.damage = 2
	atk.knockback_vector = Vector2.ZERO

	# First hit cracks shield without losing HP and grants invincibility
	player._on_hitbox_hit(atk)
	ctx.assert_false(player.is_shield_active, "first hit cracks player shield")
	ctx.assert_eq(player._health.health, start_hp, "shield absorbs first hit HP damage")
	ctx.assert_true(player.is_invincible, "hit grants brief invincibility")

	# Second hit while invincible is ignored
	player._on_hitbox_hit(atk)
	ctx.assert_eq(player._health.health, start_hp, "invincibility blocks follow-up hit")

	# After invincibility clears with shield down, player takes HP damage
	player.is_invincible = false
	player._on_hitbox_hit(atk)
	ctx.assert_eq(player._health.health, start_hp - 2, "unshielded hit deducts HP")

	# Full heart heals 2 HP
	player.pickup_heart(true)
	ctx.assert_eq(player._health.health, start_hp, "full heart restores 2 HP")
	player.is_invincible = false
	return true


func test_player_death_game_over_and_continue_revive(ctx: TestContext) -> bool:
	var main_node: Node = ctx.main_node
	var player: Player = main_node.player as Player
	var game_ctrl: Node = main_node.control
	ctx.assert_not_null(player, "player exists for death/revive test")
	ctx.assert_not_null(game_ctrl, "game controller exists for death/revive test")
	if player == null or game_ctrl == null:
		return true

	var overlay: GameOverOverlay = game_ctrl.get("game_over_overlay") as GameOverOverlay
	ctx.assert_not_null(overlay, "GameOverOverlay wired on GameLevel")
	if overlay == null:
		return true

	# Seed run stats and coins so drop items & stats panel have realistic data.
	main_node.update_coins(7)
	main_node.record_enemy_killed()
	main_node.record_bullet_shot(19)
	main_node.run_stats.tick_time(63.0)

	# Deal lethal damage with an explicit DeathCause (shield off, not invincible).
	player.is_invincible = false
	player.is_shield_active = false
	var lethal: AttackBase = AttackBase.new()
	lethal.damage = player._health.MAX_HEALTH + 2
	lethal.knockback_vector = Vector2.ZERO
	lethal.death_cause = DeathCause.create("Golem", "Beam Laser", DeathCause.Category.LASER)
	player._on_hitbox_hit(lethal)

	ctx.assert_true(player.is_dead, "lethal hit marks player is_dead")
	ctx.assert_true(main_node.is_game_over, "Main.is_game_over set on death")
	ctx.assert_false(main_node.hud.visible, "HUD hidden immediately on player death")
	ctx.assert_true(main_node.is_paused, "world paused during death sequence")

	# Wait for death sequence (digitalize + drop + corpse glide + UI reveal) to reach SHOWN.
	var shown: bool = await ctx.wait_until(func() -> bool:
		return overlay.phase == GameOverOverlay.Phase.SHOWN
	, 240)
	ctx.assert_true(shown, "GameOverOverlay completes death sequence and reaches SHOWN")
	if not shown:
		return true

	ctx.assert_eq(overlay.cause_label.text, "Vaporized by Golem (Beam Laser)", "GameOver shows exact death cause")
	ctx.assert_eq(overlay.coins_value_label.text, str(main_node.run_stats.coins_gained), "GameOver shows coins gained")
	ctx.assert_eq(overlay.kills_value_label.text, str(main_node.run_stats.enemies_killed), "GameOver shows enemies killed")
	ctx.assert_eq(overlay.bullets_value_label.text, str(main_node.run_stats.bullets_shot), "GameOver shows bullets shot")
	ctx.assert_false(overlay.continue_button.disabled, "Continue button enabled on first death")

	# Press Continue (Ad) -> stub resolves immediately -> plays revive animation -> restores live gameplay.
	overlay.continue_button.pressed.emit()
	var revived: bool = await ctx.wait_until(func() -> bool:
		return overlay.phase == GameOverOverlay.Phase.HIDDEN and not player.is_dead
	, 240)
	ctx.assert_true(revived, "Continue completes revive sequence and returns player to live combat")
	if not revived:
		return true

	ctx.assert_false(main_node.is_game_over, "Main.is_game_over cleared after revive")
	ctx.assert_false(main_node.is_paused, "world unpaused after revive")
	ctx.assert_true(main_node.hud.visible, "HUD restored after revive")
	ctx.assert_eq(player._health.health, player._health.MAX_HEALTH, "player revived with full HP")
	ctx.assert_true(player.is_shield_active, "player revived with active shield")
	ctx.assert_true(player.is_invincible, "player revived with post-revive invincibility")
	ctx.assert_not_null(player.weapon_node, "player retains weapon after revive")
	ctx.assert_true(player.weapon_node.visible, "player weapon visible after revive")
	ctx.assert_false(main_node.run_stats.can_continue(), "1 continue limit enforced after revive")

	# Second death should disable Continue button.
	player.is_invincible = false
	player.is_shield_active = false
	player._on_hitbox_hit(lethal)
	var second_shown: bool = await ctx.wait_until(func() -> bool:
		return overlay.phase == GameOverOverlay.Phase.SHOWN
	, 240)
	ctx.assert_true(second_shown, "second death shows GameOverOverlay")
	ctx.assert_true(overlay.continue_button.disabled, "Continue button disabled on second death")

	# Cleanly test Replay reloads run and resets stats.
	overlay.replay_button.pressed.emit()
	var reloaded: bool = await ctx.wait_until(func() -> bool:
		return main_node.player != null and is_instance_valid(main_node.player) and not main_node.player.is_dead and main_node.player_room_at != null and not main_node.is_game_over
	, 240)
	ctx.assert_true(reloaded, "Replay reloads fresh game run")
	ctx.assert_eq(main_node.run_stats.enemies_killed, 0, "Replay resets run stats")
	ctx.assert_true(main_node.run_stats.can_continue(), "Replay restores continue availability")
	return true


func test_pause_and_return_to_menu_resets_state(ctx: TestContext) -> bool:
	var router: Node = ctx.router_node
	var main_node: Node = ctx.main_node

	var pause_ok: bool = router.navigate("pause")
	ctx.assert_true(pause_ok, "Router.navigate('pause') succeeds from game")
	await ctx.wait_frames(2)
	ctx.assert_true(main_node.is_paused, "pause screen pauses game via Main.set_paused(true)")

	# Go back to game and verify unpause
	var back_ok: bool = router.go_back()
	ctx.assert_true(back_ok, "Router.go_back() closes pause screen")
	await ctx.wait_frames(2)
	ctx.assert_false(main_node.is_paused, "closing pause screen unpauses game")

	# Quit to main menu and verify Main.reset_game_state() cleaned up references
	var menu_ok: bool = router.navigate("/main_menu")
	ctx.assert_true(menu_ok, "Router.navigate('/main_menu') succeeds")
	await ctx.wait_frames(3)
	ctx.assert_null(main_node.player, "Main.player reset to null on leaving game")
	ctx.assert_null(main_node.control, "Main.control reset to null on leaving game")
	ctx.assert_false(main_node.is_paused, "Main.is_paused is false after returning to menu")
	ctx.assert_approx(Engine.time_scale, 1.0, 0.001, "Engine.time_scale reset to 1.0")

	# Clean up router scene stack and root instance before runner exits
	router._clear_history_scenes()
	if _root_instance != null and is_instance_valid(_root_instance):
		_root_instance.queue_free()
		_root_instance = null
	await ctx.wait_frames(3)
	return true
