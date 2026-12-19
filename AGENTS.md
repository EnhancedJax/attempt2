# Repository instructions

Target **Godot 4.7** / GDScript 4.7 (`project.godot`). Preserve node IDs, UIDs, `.uid`/`.import` sidecars, serialized/state/animation names, and asset casing. Use `PackedScene.instantiate()` and `TileMapLayer` where the dungeon uses it.

## Conventions

- **Folders**: Keep changes inside `weapons/{ally,enemy}/`, `entities/`, `scenes/rooms/{level1,misc}/`, `screens/`, `hud/`, `game_settings/`, `components/`, `tables/`, `shared_assets/`. Keep feature assets beside their scene.
- **Naming**: `snake_case` files/vars/methods; `PascalCase` nodes/`class_name`/enums; `UPPER_SNAKE_CASE` constants/enum members; `_` private prefix; `is_`/`can_` predicates.
- **Typing & data**: Explicitly type vars, constants, params, returns, and `Array[Type]`. Use `null` and `await`. No `:=` or `Dictionary` in gameplay GDScript—use custom classes or typed `Resource` subclasses. Preserve existing JSON/engine schemas.
- **Signals**: Prefix new custom signals with `signal_`, connect with `signal_name.connect(_on_name)`, emit with `signal_name.emit(...)`.
- **Structure**: Tab indentation; declarations above methods; group exports (`@export_group`, `##` for non-obvious fields). Prefer typed `@export` wired in Inspector over `$Node`/`%Node` lookups; use `@onready` only for ready-time init. If a feature doesn't fit cleanly, propose a refactor before implementing.

## Reference templates

Inspect the reference scene, script, and resources before adding content:

- **Weapons**: `weapons/ally/firm/firm.tscn` (ally), `weapons/enemy/pistol/pistol.tscn` (enemy), `components/bullets/bullet_spawner.tscn` (`ProjectileBulletProps`/`LaserBulletProps`, `BulletSpawnPattern`). Register in `tables/player_weapon_data.json` (+ `static.png`; enters drop pool) or `tables/enemy_weapon_data.json` (folder/scene = lowercased `name` with `_`). Hit effect roots: Process Mode **Always**.
- **Entities**: `entities/entity_base.tscn`, `entities/enemies/skeleton/skeleton.tscn` (`is_ally = false`, `enemies` group). One `State` subclass per node under `StateMachine` (`sm.on_child_transition(self, "StateName")`). Add to room `waves_data` via `WaveEnemyProps`; bosses follow `scenes/rooms/level1/boss.tscn`.
- **Rooms / props / UI**: `scenes/rooms/room_base.tscn`, `scenes/rooms/level1/enemy1.tscn` (`tileset_level1.tres`, `tables/room_data.json` with `tlbr`), `scenes/rooms/misc/box.tscn`. Pickups: `PickupManager` + `Main` + `floor_item.tscn` (ref `shop.gd`, spawn before registering interaction). Screens: `tables/routes/` + `Router`. Settings: GGS in `game_settings/`.
- **Art / audio**: `.aseprite`/`.ase` beside feature with **No Import**; import via Aseprite panel on `AnimatedSprite2D` (`aseprite/general/command_path`), preserving Wizard metadata and sidecars. PNG atlas ref: `hud/heart_full_color.tres`. Audio: Resonate banks/events.
- **Collision layers**: `1` Environment, `2` Player (player body, enemy projectiles), `3` Enemy (enemy bodies, player projectiles), `4` Environment hurtables (`Box`). Route damage via `AttackBase` → `HurtboxComponent.signal_hit`, separate from wall collision.

## Guardrails

- No parallel registries, routers, event buses, or duplicate base classes—use `Lookup`, `Router`, `Main`, `PickupManager`.
- Do not copy unused/legacy templates: `tables/pickups_data.json`, `weapons/ally/shotgun/shotgun_bullet.tscn`.
- Do not bypass exports with hardcoded paths, edit vendored addons, fabricate UIDs, or commit `.godot/`.

## Verification

- Check changed `.tscn`/`.tres` (`res://` paths, UIDs, exports, signal targets) and table JSON; run `python3 .agents/skills/godot-nodes-scenes/scripts/check_godot_project.py .` when available.
- With Godot 4.7 (inspect logs for errors even on exit 0):
  - `godot --headless --path . --import` (fresh checkout / changed assets)
  - `godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd` (script changes)
  - `godot --headless --path . --quit-after 120` (startup)
- Exercise changed behavior through the normal game route and report any checks you could not run.
