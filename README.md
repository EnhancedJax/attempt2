# attempt2

A Godot 4.7 2D dungeon shooter with procedural rooms, enemy waves, and collectible weapons. Open `project.godot` in Godot 4.7, press **F5**, and choose **Start game**.

- **Entry**: [root.tscn](root.tscn) → `Router` → `/game` ([scenes/game_scene.tscn](scenes/game_scene.tscn))
- **Controls**: WASD move, Space fire/interact, R reload, Q switch weapons (touch controls in HUD)
- **Rules for contributors/agents**: [AGENTS.md](AGENTS.md)

## Project layout

| Path | Contents |
| --- | --- |
| `weapons/ally/`, `weapons/enemy/` | Weapon scenes, scripts, local art/audio; shared base in `weapons/`. |
| `entities/` | `EntityBase`, player, enemies, bosses, and state scripts. |
| `components/` | Reusable health, hurtbox, interaction, state machine, and bullet scenes/resources. |
| `scenes/` | Game composition, dungeon gen, rooms, props, pickups, spawners, shaders. |
| `tables/`, `managers/` | JSON registries, `Route` resources, lookup/router/pickup managers. |
| `hud/`, `screens/`, `game_settings/` | HUD/minimap, menus, GGS settings resources. |
| `shared_assets/`, `addons/` | Shared assets and vendored plugins. |
| `test.tscn`, `scenes/test_scene.tscn` | Standalone test scenes. |

## Runtime systems

| Autoload | Role |
| --- | --- |
| [Main](main.gd) | Registers player, camera, HUD, game control; owns interactions, signals, spawning. |
| [Lookup](tables/lookup.gd) | Loads weapon/room tables; serves weapon scenes, pickup data, room lists. |
| [Router](managers/router/router.gd) | Scene navigation and history using `Route` resources in [tables/routes/](tables/routes/). |
| [Dungen](scenes/dungeon/types.gd) | Room/direction types used by [dungeon manager](scenes/dungeon/manager.gd). |
| [PickupManager](managers/pickup_manager.gd) | Spawns/handles heart and weapon pickups and swaps. |
| `SoundManager`, `MusicManager` | Resonate autoloads for SFX/music banks. |
| `GGS` | Godot Game Settings autoload bound to `game_settings/*.tres`. |

Entity behavior runs through [StateMachine](components/state_machine.gd) and [State](components/state.gd) child nodes (see [player states](entities/player/states/), [Skeleton states](entities/enemies/skeleton/states/)).

## Addons & art import

[project.godot](project.godot) enables Aseprite Wizard 9.0.0, Godot Game Settings 3.2.3, and Resonate 2.4.0. Virtual Joystick 1.0 is vendored with its editor plugin disabled.

- Keep `.aseprite`/`.ase` sources beside the feature with **No Import** (`aseprite_wizard.plugin.noop`).
- On the saved scene's `AnimatedSprite2D`, import via the **Aseprite** panel matching the reference's layers, tags, visibility, and embedding (e.g., [Firm](weapons/ally/firm/firm.tscn) external PNG; [player](entities/player/player.tscn) and doors embedded).
- Keep Wizard metadata, `.import` sidecars, and referenced PNG sheets. PNG atlas example: [heart_full_color.tres](hud/heart_full_color.tres).

## Content workflows

- **Weapon / projectile**: Follow [firm.tscn](weapons/ally/firm/firm.tscn) (ally) or [pistol.tscn](weapons/enemy/pistol/pistol.tscn) (enemy), extending [WeaponBase](weapons/weapon_base.gd) with [bullet_spawner.tscn](components/bullets/bullet_spawner.tscn) (`ProjectileBulletProps` / `LaserBulletProps` + `BulletSpawnPattern`). Register allied weapons in [player_weapon_data.json](tables/player_weapon_data.json) (include `static.png`; enters drop pool) or enemy weapons in [enemy_weapon_data.json](tables/enemy_weapon_data.json) (folder/scene = lowercased `name` with `_`).
- **Entity / encounter**: Inherit [entity_base.tscn](entities/entity_base.tscn) (ref [skeleton.tscn](entities/enemies/skeleton/skeleton.tscn)), add `State` children under `StateMachine`, keep `signal_death` working. Add to room `waves_data` via `WaveEnemyProps` (bosses: [boss.tscn](scenes/rooms/level1/boss.tscn)).
- **Room / prop / screen**: Inherit [room_base.tscn](scenes/rooms/room_base.tscn) (ref [enemy1.tscn](scenes/rooms/level1/enemy1.tscn)), register in [room_data.json](tables/room_data.json) with `tlbr` mask. Breakable props follow [box.tscn](scenes/rooms/misc/box.tscn). Screens go in `screens/` with a `Route` in [tables/routes/](tables/routes/).
- **Pickup**: Use [PickupManager](managers/pickup_manager.gd), `Main.spawn_node`, and [floor_item.tscn](scenes/interactions/floor_item/floor_item.tscn) (ref [chest.gd](scenes/chest/chest.gd), [shop.gd](scenes/rooms/level1/shop.gd)). `tables/pickups_data.json` is unused.

## Collision & damage

| Layer | Label | Use |
| --- | --- | --- |
| 1 | Environment | Walls and doors (projectile physical collision). |
| 2 | Player | Player body, enemy projectiles (player hurtbox mask). |
| 3 | Enemy | Enemy bodies, player projectiles (enemy hurtbox mask). |
| 4 | Environment hurtables | Breakables like `Box` (hurtbox scans 2 & 3). |

Projectiles expose `ATTACK` (`AttackBase`), read by [HurtboxComponent](components/hurtbox/_hurtbox.gd) before emitting `signal_hit`. Keep wall collision separate from hurtbox damage, and keep hit effect roots in **Process Mode → Always**.

See [LICENSE](LICENSE).
