extends RefCounted

class SignalTracker extends RefCounted:
	var count: int = 0
	var last_int_a: int = 0
	var last_int_b: int = 0
	var last_bool: bool = false
	var last_attack: AttackBase = null

	func on_two_ints(a: int, b: int) -> void:
		count += 1
		last_int_a = a
		last_int_b = b

	func on_void() -> void:
		count += 1

	func on_attack(attack: AttackBase) -> void:
		count += 1
		last_attack = attack

	func on_secondary(active: bool, _label: String) -> void:
		count += 1
		last_bool = active


class DummyProjectile extends Node2D:
	var ATTACK: AttackBase = null
	var hit_handled_count: int = 0

	func handle_hit() -> void:
		hit_handled_count += 1


class MockState extends State:
	var enter_count: int = 0
	var exit_count: int = 0

	func enter() -> void:
		enter_count += 1

	func exit() -> void:
		exit_count += 1


func get_tests() -> Array[String]:
	return [
		"test_health_component_damage_heal_deplete",
		"test_hurtbox_routes_attack_and_ignores_parent",
		"test_state_machine_transitions",
		"test_weapon_ammo_and_reload_math",
		"test_utility_charges_refill_and_cooldown",
		"test_arsenal_progress_unlocks_and_loadout",
		"test_dungeon_graph_builder_invariants",
		"test_death_cause_framework_formatting",
		"test_run_stats_and_ad_service_continue",
		"test_game_over_shaders_compile",
		"test_game_over_ui_layout_landscape_and_portrait",
	]


func test_health_component_damage_heal_deplete(ctx: TestContext) -> bool:
	var hc: HealthComponent = HealthComponent.new()
	hc.MAX_HEALTH = 6
	hc.INITIAL_HEALTH = 6
	ctx.tree.root.add_child(hc)
	await ctx.wait_frames(1)

	var deducted: SignalTracker = SignalTracker.new()
	var healed: SignalTracker = SignalTracker.new()
	var depleted: SignalTracker = SignalTracker.new()
	hc.signal_health_deducted.connect(deducted.on_two_ints)
	hc.signal_health_healed.connect(healed.on_two_ints)
	hc.signal_health_depleted.connect(depleted.on_void)

	ctx.assert_eq(hc.health, 6, "initial health matches INITIAL_HEALTH")
	hc.take_damage(2)
	ctx.assert_eq(hc.health, 4, "damage subtracts health")
	ctx.assert_eq(deducted.count, 1, "signal_health_deducted emitted once")
	ctx.assert_eq(depleted.count, 0, "not depleted above 0")

	hc.heal(5)
	ctx.assert_eq(hc.health, 6, "heal caps at MAX_HEALTH")
	ctx.assert_eq(healed.count, 1, "signal_health_healed emitted once")

	hc.take_damage(99)
	ctx.assert_eq(hc.health, 0, "overkill clamps health to 0")
	ctx.assert_eq(depleted.count, 1, "signal_health_depleted emitted on <= 0")

	hc.queue_free()
	await ctx.wait_frames(1)
	return true


func test_hurtbox_routes_attack_and_ignores_parent(ctx: TestContext) -> bool:
	var parent_body: Node2D = Node2D.new()
	var hurtbox: HurtboxComponent = HurtboxComponent.new()
	parent_body.add_child(hurtbox)
	ctx.tree.root.add_child(parent_body)
	await ctx.wait_frames(1)

	var tracker: SignalTracker = SignalTracker.new()
	hurtbox.signal_hit.connect(tracker.on_attack)

	# Parent entering its own hurtbox must be ignored.
	hurtbox._on_body_entered(parent_body)
	ctx.assert_eq(tracker.count, 0, "hurtbox ignores its own parent")

	# Valid projectile with AttackBase triggers signal_hit and projectile.handle_hit().
	var proj: DummyProjectile = DummyProjectile.new()
	var atk: AttackBase = AttackBase.new()
	atk.damage = 3
	atk.damage_tick_interval = -1.0
	atk.knockback_vector = Vector2(10.0, 0.0)
	proj.ATTACK = atk
	ctx.tree.root.add_child(proj)

	hurtbox._on_body_entered(proj)
	ctx.assert_eq(tracker.count, 1, "hurtbox emits signal_hit for ATTACK body")
	ctx.assert_eq(tracker.last_attack, atk, "hurtbox passes exact AttackBase")
	ctx.assert_eq(proj.hit_handled_count, 1, "hurtbox calls projectile.handle_hit()")

	# Zero-damage attack should not emit signal_hit but still calls handle_hit.
	var zero_proj: DummyProjectile = DummyProjectile.new()
	var zero_atk: AttackBase = AttackBase.new()
	zero_atk.damage = 0
	zero_proj.ATTACK = zero_atk
	hurtbox._on_body_entered(zero_proj)
	ctx.assert_eq(tracker.count, 1, "zero-damage attack does not emit signal_hit")
	ctx.assert_eq(zero_proj.hit_handled_count, 1, "zero-damage attack still calls handle_hit")

	zero_proj.free()
	proj.queue_free()
	parent_body.queue_free()
	await ctx.wait_frames(1)
	return true


func test_state_machine_transitions(ctx: TestContext) -> bool:
	var sm: StateMachine = StateMachine.new()
	var idle_state: MockState = MockState.new()
	idle_state.name = "Idle"
	var move_state: MockState = MockState.new()
	move_state.name = "Move"
	sm.add_child(idle_state)
	sm.add_child(move_state)
	sm.initial_state = idle_state

	ctx.tree.root.add_child(sm)
	await ctx.wait_frames(1)

	ctx.assert_eq(sm.current_state, idle_state, "StateMachine enters initial_state on _ready")
	ctx.assert_eq(idle_state.enter_count, 1, "initial_state.enter() called once")

	# Transition from non-active state must be ignored
	sm.on_child_transition(move_state, "Idle")
	ctx.assert_eq(sm.current_state, idle_state, "inactive state cannot trigger transition")

	# Valid transition from active state
	sm.on_child_transition(idle_state, "Move")
	ctx.assert_eq(sm.current_state, move_state, "transitions to target state")
	ctx.assert_eq(idle_state.exit_count, 1, "previous state exit() called")
	ctx.assert_eq(move_state.enter_count, 1, "new state enter() called")

	sm.queue_free()
	await ctx.wait_frames(1)
	return true


func test_weapon_ammo_and_reload_math(ctx: TestContext) -> bool:
	# Finite ammo weapon
	var w: WeaponBase = WeaponBase.new()
	w.mag_size = 10
	w.max_ammo = 35
	ctx.tree.root.add_child(w)
	await ctx.wait_frames(1)

	w.ensure_ammo_initialized()
	ctx.assert_false(w.is_infinite_ammo(), "finite weapon is not infinite")
	ctx.assert_eq(w.mag_count, 10, "initial mag_count equals mag_size")
	ctx.assert_eq(w.reserve_ammo, 25, "initial reserve_ammo equals max_ammo - mag_size")
	ctx.assert_eq(w.get_total_ammo(), 35, "total ammo equals max_ammo")
	ctx.assert_true(w.is_ammo_full(), "initial weapon is ammo full")
	ctx.assert_false(w.can_start_reload(), "cannot reload when mag is full")

	# Fire 4 rounds and reload
	w.mag_count = 6
	ctx.assert_true(w.can_start_reload(), "can reload when mag < mag_size and reserve > 0")
	w.call_reload()
	ctx.assert_true(w.is_reloading, "call_reload sets is_reloading")
	w.call_finish_reload()
	ctx.assert_false(w.is_reloading, "call_finish_reload clears is_reloading")
	ctx.assert_eq(w.mag_count, 10, "reload refills mag to mag_size")
	ctx.assert_eq(w.reserve_ammo, 21, "reload deducts loaded rounds from reserve")

	# Deplete completely and test partial + full refills
	w.mag_count = 0
	w.reserve_ammo = 0
	ctx.assert_true(w.is_out_of_ammo(), "0 mag + 0 reserve is out of ammo")
	ctx.assert_false(w.can_start_reload(), "cannot reload with 0 reserve")

	var added_partial: int = w.refill_ammo_fraction(0.5)
	ctx.assert_eq(added_partial, 18, "50% refill of 35 adds ceil(17.5) = 18")
	ctx.assert_eq(w.mag_count, 10, "partial refill from empty loads magazine first")
	ctx.assert_eq(w.reserve_ammo, 8, "remainder of partial refill goes to reserve")

	var added_full: int = w.refill_ammo_full()
	ctx.assert_eq(added_full, 17, "full refill tops up remaining 17 ammo")
	ctx.assert_eq(w.get_total_ammo(), 35, "full refill restores max_ammo")

	# Infinite ammo weapon
	var inf_w: WeaponBase = WeaponBase.new()
	inf_w.mag_size = 8
	inf_w.max_ammo = -1
	ctx.tree.root.add_child(inf_w)
	await ctx.wait_frames(1)

	inf_w.ensure_ammo_initialized()
	ctx.assert_true(inf_w.is_infinite_ammo(), "max_ammo -1 is infinite")
	ctx.assert_false(inf_w.is_out_of_ammo(), "infinite weapon never out of ammo")
	inf_w.mag_count = 2
	ctx.assert_true(inf_w.can_start_reload(), "infinite weapon can reload with partial mag")
	inf_w.call_finish_reload()
	ctx.assert_eq(inf_w.mag_count, 8, "infinite reload refills full mag")

	w.queue_free()
	inf_w.queue_free()
	await ctx.wait_frames(1)
	return true


func test_utility_charges_refill_and_cooldown(ctx: TestContext) -> bool:
	var util: UtilityBase = UtilityBase.new()
	util.max_charges = 2
	util.refill_time = 2.0
	util.use_cooldown = 0.5
	ctx.tree.root.add_child(util)
	await ctx.wait_frames(1)

	# Without owner_player, cannot use
	ctx.assert_false(util.can_use(), "utility cannot be used without owner_player")

	var fake_player: Player = load("res://entities/player/player.tscn").instantiate() as Player
	util.setup(fake_player)
	ctx.assert_true(util.can_use(), "utility usable after setup with alive player")
	ctx.assert_eq(util.charges, 2, "charges initialized to max_charges")

	util.consume_charge()
	ctx.assert_eq(util.charges, 1, "consume_charge decrements charges")
	ctx.assert_false(util.can_use(), "cannot use during use_cooldown")

	# Tick past cooldown
	util._process(0.6)
	ctx.assert_true(util.can_use(), "usable once cooldown finishes")

	# Tick remaining refill time (already ticked 0.6 of 2.0)
	util._process(1.5)
	ctx.assert_eq(util.charges, 2, "refill_time restores spent charge")

	# Secondary mode blocks normal use until cancelled
	var sec_tracker: SignalTracker = SignalTracker.new()
	util.signal_secondary_mode_changed.connect(sec_tracker.on_secondary)
	util.set_secondary_mode(true, "RECALL")
	ctx.assert_false(util.can_use(), "secondary mode blocks primary use")
	util.cancel_active()
	ctx.assert_false(util.is_secondary_active, "cancel_active exits secondary mode")
	ctx.assert_true(util.can_use(), "primary use restored after cancel_active")

	fake_player.free()
	util.queue_free()
	await ctx.wait_frames(1)
	return true


func test_arsenal_progress_unlocks_and_loadout(ctx: TestContext) -> bool:
	# Back up user://arsenal_save.json so unit tests never mutate real player save data.
	var save_existed: bool = FileAccess.file_exists(ArsenalProgress.SAVE_PATH)
	var save_backup: String = ""
	if save_existed:
		var read_file: FileAccess = FileAccess.open(ArsenalProgress.SAVE_PATH, FileAccess.READ)
		if read_file != null:
			save_backup = read_file.get_as_text()
			read_file.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ArsenalProgress.SAVE_PATH))

	var progress: ArsenalProgress = ArsenalProgress.new()
	var w_ids: Array[int] = [0, 1, 2, 3]
	var u_ids: Array[int] = [0, 4]
	progress.initialize(w_ids, u_ids)

	ctx.assert_true(progress.is_weapon_unlocked(0), "starter weapon 0 unlocked")
	ctx.assert_true(progress.is_weapon_unlocked(3), "starter weapon 3 unlocked")
	ctx.assert_false(progress.is_weapon_unlocked(1), "non-starter weapon 1 starts locked")
	ctx.assert_true(progress.is_utility_unlocked(4), "starter utility 4 unlocked")
	ctx.assert_false(progress.is_utility_unlocked(0), "non-starter utility 0 starts locked")

	# Cannot equip locked weapon
	ctx.assert_false(progress.set_weapon_slot(0, 1), "locked weapon cannot be equipped in slot 1")
	# Cannot duplicate slot 1 into slot 2
	ctx.assert_false(progress.set_weapon_slot(1, progress.selected_weapon_slot_1), "cannot equip same weapon in both slots")

	# 4 finds -> still locked; 5th find -> unlocks
	for i: int in range(ArsenalProgress.UNLOCK_FINDS_REQUIRED - 1):
		var res_before: ArsenalProgress.FindRecordResult = progress.record_weapon_find(1)
		ctx.assert_false(res_before.just_unlocked, "weapon 1 not unlocked at find %d" % (i + 1))
	var res_unlock: ArsenalProgress.FindRecordResult = progress.record_weapon_find(1)
	ctx.assert_true(res_unlock.just_unlocked, "weapon 1 unlocks on 5th find")
	ctx.assert_true(progress.is_weapon_unlocked(1), "weapon 1 is now unlocked")
	ctx.assert_true(progress.set_weapon_slot(1, 1), "unlocked weapon 1 can be equipped in slot 2")

	var loadout: Array[int] = progress.get_loadout_weapons()
	ctx.assert_eq(loadout.size(), 2, "loadout has 2 equipped weapons")
	ctx.assert_eq(loadout[1], 1, "slot 2 reflects newly equipped weapon")

	# Restore user save file state
	if save_existed:
		var write_file: FileAccess = FileAccess.open(ArsenalProgress.SAVE_PATH, FileAccess.WRITE)
		if write_file != null:
			write_file.store_string(save_backup)
			write_file.close()
	elif FileAccess.file_exists(ArsenalProgress.SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ArsenalProgress.SAVE_PATH))
	return true


func test_dungeon_graph_builder_invariants(ctx: TestContext) -> bool:
	var dungen: Node = ctx.dungen_node
	var type_entrance: int = dungen.RoomType.ENTRANCE
	var type_boss_prep: int = dungen.RoomType.BOSS_PREP
	var type_boss: int = dungen.RoomType.BOSS
	var type_exit: int = dungen.RoomType.EXIT
	var type_shop: int = dungen.RoomType.SHOP
	var type_loot: int = dungen.RoomType.LOOT

	for run_idx: int in range(8):
		var rooms: Array[Dungen.Room] = DungeonGraphBuilder.new().generate()
		ctx.assert_ge(float(rooms.size()), 8.0, "seed %d generates at least 8 rooms" % run_idx)
		if rooms.is_empty():
			continue

		ctx.assert_eq(rooms[0].room_type, type_entrance, "seed %d room 0 is ENTRANCE" % run_idx)
		ctx.assert_eq(rooms[0].grid_position, Vector2i.ZERO, "seed %d entrance at (0,0)" % run_idx)

		var entrance_count: int = 0
		var boss_prep_count: int = 0
		var boss_count: int = 0
		var exit_count: int = 0
		var shop_count: int = 0
		var loot_count: int = 0
		var positions: Array[Vector2i] = []
		var positions_unique: bool = true
		var links_symmetric: bool = true
		var elevator_top_clear: bool = true

		for idx: int in range(rooms.size()):
			var r: Dungen.Room = rooms[idx]
			if positions.has(r.grid_position):
				positions_unique = false
			else:
				positions.append(r.grid_position)

			match r.room_type:
				type_entrance:
					entrance_count += 1
					if r.neighbours.top != -1:
						elevator_top_clear = false
				type_boss_prep:
					boss_prep_count += 1
				type_boss:
					boss_count += 1
				type_exit:
					exit_count += 1
					if r.neighbours.top != -1:
						elevator_top_clear = false
				type_shop:
					shop_count += 1
				type_loot:
					loot_count += 1

			# Verify symmetric neighbour pointers
			if r.neighbours.top != -1 and rooms[r.neighbours.top].neighbours.bottom != idx:
				links_symmetric = false
			if r.neighbours.bottom != -1 and rooms[r.neighbours.bottom].neighbours.top != idx:
				links_symmetric = false
			if r.neighbours.left != -1 and rooms[r.neighbours.left].neighbours.right != idx:
				links_symmetric = false
			if r.neighbours.right != -1 and rooms[r.neighbours.right].neighbours.left != idx:
				links_symmetric = false

		# Verify graph connectivity via BFS from room 0
		var visited: Array[int] = [0]
		var head: int = 0
		while head < visited.size():
			var cur_id: int = visited[head]
			head += 1
			for nb: int in rooms[cur_id].get_tlbr_neighbours():
				if nb != -1 and not visited.has(nb):
					visited.append(nb)

		ctx.assert_eq(entrance_count, 1, "seed %d has exactly 1 ENTRANCE" % run_idx)
		ctx.assert_eq(boss_prep_count, 1, "seed %d has exactly 1 BOSS_PREP" % run_idx)
		ctx.assert_eq(boss_count, 1, "seed %d has exactly 1 BOSS" % run_idx)
		ctx.assert_eq(exit_count, 1, "seed %d has exactly 1 EXIT" % run_idx)
		ctx.assert_ge(float(shop_count), 1.0, "seed %d has at least 1 SHOP" % run_idx)
		ctx.assert_ge(float(loot_count), 1.0, "seed %d has at least 1 LOOT" % run_idx)
		ctx.assert_true(positions_unique, "seed %d room grid positions are unique" % run_idx)
		ctx.assert_true(links_symmetric, "seed %d neighbour links are symmetric" % run_idx)
		ctx.assert_true(elevator_top_clear, "seed %d ENTRANCE/EXIT have no TOP door" % run_idx)
		ctx.assert_eq(visited.size(), rooms.size(), "seed %d all rooms reachable from entrance" % run_idx)
	return true


func test_death_cause_framework_formatting(ctx: TestContext) -> bool:
	var bullet_cause: DeathCause = DeathCause.create("Skeleton", "Pistol", DeathCause.Category.BULLET)
	ctx.assert_eq(bullet_cause.get_display_text(), "Shot down by Skeleton (Pistol)", "bullet death cause formats source + attack")

	var laser_cause: DeathCause = DeathCause.create("Golem", "Beam Laser", DeathCause.Category.LASER)
	ctx.assert_eq(laser_cause.get_display_text(), "Vaporized by Golem (Beam Laser)", "laser death cause formats cleanly")

	var contact_cause: DeathCause = DeathCause.create("Golem", "", DeathCause.Category.CONTACT)
	ctx.assert_eq(contact_cause.get_display_text(), "Crushed by Golem", "contact death cause without attack name")

	var custom_cause: DeathCause = DeathCause.create("Firewall", "Spike", DeathCause.Category.HAZARD, null, "Fried by Server Rack")
	ctx.assert_eq(custom_cause.get_display_text(), "Fried by Server Rack", "custom_message overrides default formatting")

	var unknown_cause: DeathCause = DeathCause.create_unknown()
	ctx.assert_eq(unknown_cause.get_display_text(), "Eliminated in the Datacenter", "unknown death cause uses fallback copy")

	var cloned: DeathCause = bullet_cause.duplicate_cause()
	cloned.source_name = "Modified"
	ctx.assert_eq(bullet_cause.source_name, "Skeleton", "duplicate_cause isolates copies")
	return true


func test_run_stats_and_ad_service_continue(ctx: TestContext) -> bool:
	var stats: RunStats = RunStats.new()
	stats.tick_time(125.7)
	stats.record_coins_gained(10)
	stats.record_coins_gained(-5) # spending must not reduce coins_gained
	stats.record_enemy_killed()
	stats.record_enemy_killed()
	stats.record_bullet_shot(14)

	ctx.assert_eq(stats.format_time_played(), "02:05", "time_played formats MM:SS")
	ctx.assert_eq(stats.coins_gained, 10, "coins_gained tracks positive gains only")
	ctx.assert_eq(stats.enemies_killed, 2, "enemies_killed increments")
	ctx.assert_eq(stats.bullets_shot, 14, "bullets_shot increments")
	ctx.assert_true(stats.can_continue(), "player can continue once per run initially")

	var ad_service: AdService = AdService.new()
	var tracker: SignalTracker = SignalTracker.new()
	ad_service.request_continue_ad(func(rewarded: bool) -> void:
		tracker.count += 1
		tracker.last_bool = rewarded
	)
	ctx.assert_eq(tracker.count, 1, "AdService stub resolves callback synchronously")
	ctx.assert_true(tracker.last_bool, "AdService stub grants continue reward")

	stats.mark_continue_used()
	ctx.assert_false(stats.can_continue(), "second continue blocked after 1 continue used")

	stats.reset()
	ctx.assert_eq(stats.coins_gained, 0, "reset clears coins_gained")
	ctx.assert_eq(stats.enemies_killed, 0, "reset clears enemies_killed")
	ctx.assert_eq(stats.bullets_shot, 0, "reset clears bullets_shot")
	ctx.assert_true(stats.can_continue(), "reset restores continue availability")
	return true


func test_game_over_shaders_compile(ctx: TestContext) -> bool:
	var shader_paths: Array[String] = [
		"res://screens/game_over/death_digitalize_screen.gdshader",
		"res://screens/game_over/revive_shimmer.gdshader",
	]
	for path: String in shader_paths:
		var shader: Shader = load(path) as Shader
		ctx.assert_not_null(shader, "shader loads: %s" % path)
		if shader != null:
			var uniforms: Array = shader.get_shader_uniform_list()
			ctx.assert_gt(float(uniforms.size()), 0.0, "shader compiles with uniforms: %s" % path)
	return true


func test_game_over_ui_layout_landscape_and_portrait(ctx: TestContext) -> bool:
	var overlay_scene: PackedScene = load("res://screens/game_over/game_over_overlay.tscn") as PackedScene
	ctx.assert_not_null(overlay_scene, "game_over_overlay.tscn loads")
	if overlay_scene == null:
		return true

	var sizes: Array[Vector2i] = [Vector2i(448, 238), Vector2i(238, 448)]
	var stats: RunStats = RunStats.new()
	stats.tick_time(95.0)
	stats.record_coins_gained(24)
	stats.record_enemy_killed()
	stats.record_bullet_shot(42)
	stats.set_death_cause(DeathCause.create("Golem", "Beam Laser", DeathCause.Category.LASER))

	for vp_size: Vector2i in sizes:
		var vp: SubViewport = SubViewport.new()
		vp.size = vp_size
		ctx.tree.root.add_child(vp)

		var overlay: GameOverOverlay = overlay_scene.instantiate() as GameOverOverlay
		vp.add_child(overlay)
		overlay.visible = true
		overlay.ui_root.visible = true
		overlay.ui_root.modulate.a = 1.0
		overlay._populate_ui(stats)
		overlay._update_responsive_layout()
		await ctx.wait_frames(2)

		var screen_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(vp_size))
		for node: Node in overlay.ui_root.find_children("*", "Control", true, false):
			var ctrl: Control = node as Control
			if ctrl.is_visible_in_tree():
				ctx.assert_true(
					screen_rect.encloses(ctrl.get_global_rect()),
					"GameOver control %s fits inside %s (rect=%s)" % [overlay.ui_root.get_path_to(ctrl), vp_size, ctrl.get_global_rect()]
				)

		overlay._focus_primary_button()
		ctx.assert_not_null(vp.gui_get_focus_owner(), "GameOver primary button grabs focus at %s" % vp_size)

		vp.queue_free()
		await ctx.wait_frames(1)

	return true
