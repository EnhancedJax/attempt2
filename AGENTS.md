# Repository instructions

Target **Godot 4.7** / GDScript 4.7 (`project.godot`). 

Always build code cleanly, modularly, and with proper architecture and separation of concerns. Never simply bolt on a feature because I asked for it. If you can't find an easy way to build it naturally, and you'd recommend a refactor to make the whole thing cleanly, stop your work ahead of time and say so.

## Workflow

- **Always use the `router` skill** (`.agents/skills/router/SKILL.md`) before starting any game-development task to identify and read the relevant specialist skills.
- **Always read relevant documentation** in `docs/` before implementing, modifying, or reviewing related work, and must be enforced:
  - [`docs/ally_weapon_checklist.md`](docs/ally_weapon_checklist.md): creating, modifying, reviewing, or completing an ally/player weapon
  - [`docs/bullet_hell.md`](docs/bullet_hell.md): creating or modifying bullets, projectiles, weapons, enemy attacks, or combat readability and color coding.
  - [`docs/sfx.md`](docs/sfx.md): implementing or completing any feature, weapon, or audio/SFX work.
  - [`docs/floor_standards.md`](docs/floor_standards.md): creating, editing, or restyling floors, rooms, tilesets, props, destructible cover, kinetic physics props, lighting, particles, or combat pacing.
- Verification:
  - Check changed `.tscn`/`.tres` (`res://` paths, UIDs, exports, signal targets) and table JSON; run `python3 .agents/skills/godot-nodes-scenes/scripts/check_godot_project.py .` when available.
  - With Godot 4.7 (inspect logs for errors even on exit 0):
    - `godot --headless --path . --import` (fresh checkout / changed assets)
    - `godot --headless --path . --script res://.agents/skills/godot-gdscript/assets/check_scripts_compile.gd` (script changes)
    - `godot --headless --path . --quit-after 120` (startup)
  - Exercise changed behavior through the normal game route and report any checks you could not run.


## Conventions

- **Naming**: `snake_case` files/vars/methods; `PascalCase` nodes/`class_name`/enums; `UPPER_SNAKE_CASE` constants/enum members; `_` private prefix; `is_`/`can_` predicates.
- **Typing & data**: Explicitly type vars, constants, params, returns, and `Array[Type]`. Use `null` and `await`. No `:=` or `Dictionary` in gameplay GDScript—use custom classes or typed `Resource` subclasses. Preserve existing JSON/engine schemas.
- **Structure**: Tab indentation; declarations above methods; group exports (`@export_group`, `##` for non-obvious fields). Prefer typed `@export` wired in Inspector over `$Node`/`%Node` lookups; use `@onready` only for ready-time init. If a feature doesn't fit cleanly, you must propose a refactor before implementing.

## Guardrails

- Do not bypass exports with hardcoded paths, edit vendored addons, fabricate UIDs, or commit `.godot/`.
