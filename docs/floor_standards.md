# Design Rules - Floor Standards

Authoritative **art and gameplay design rules** that apply to **every floor**, regardless of theme. Floor-specific specs (palettes, tileset motifs, prop rosters, and room layouts) should implement these rules without breaking them.

---

## 1. Core Gameplay Decisions

- **Destroyed cover becomes walkable:** Large and medium destructible cover must collapse into **fully walkable flat rubble/debris decals** so destroying cover dynamically opens sightlines and flank lanes mid-fight.
- **Zero-repeat floors:** Cap per-floor room generation so every combat room on a floor is unique against that floor's room pool (no duplicate layouts on a single floor).
- **Kinetic physics props never block bullets:** Pushable/rolling set-dressing props (e.g., chairs, stools, carts) let bullets **pass through** while imparting directional impulse and spin.
- **Balanced combat pacing split:** Split each floor's combat room pool evenly (**50/50**) between **Open / Bullet-Hell** rooms and **Close-Quarters Combat (CQC)** rooms.

---

## 2. Technical & Spatial Rules

| Rule | Constraint | Rationale |
| :--- | :--- | :--- |
| **Virtual Viewport** | `448 × 238 px` (`28 × ~14.9` tiles) | Medium rooms (`22–28 × 16–22`) must read clearly in 1–1.5 screens. |
| **Tile Grid** | `16×16` floor (`y_sort_origin = -8`); `16×32` walls | Walls are 2 tiles tall (3/4 front-facing), collision `16×16` offset `(0, -4)`. |
| **3/4 Perspective Math** | `canvas_height = footprint_height_px + vertical_extrusion_px` | Ground collision covers **only the floor footprint** so entities y-sort cleanly behind tall props. |
| **Scale vs. Player** | Player capsule `r=5, h=12` (`~10×12 px`, `~1–1.3` tiles) | `1.5`-tile props read as chest cover; `2.0+`-tile props tower overhead. |
| **Entrances & Aprons** | `ENTRANCE_WIDTH = 2` tiles (fixed); doors `1.5` tiles out | Every room **must keep a `≥2×2` clear apron** inside every active door. |
| **Outer Silhouettes** | Strictly **90° rectangular** outer boundaries | Required for clean alignment with `RoomBase._build_outer_boundary_body()` flood-fill and FOW math. |
| **Collision Layers** | `1` Env · `2` Player · `3` Enemy · `4` Hurtables · `5` Boundary | Solid destructible cover = layers `1+4`, `HurtboxComponent` mask `6` (takes hits from both teams). |
| **Room Pool Routing** | Register all standard combat rooms with exact `"tlbr": "1111"` | `Lookup._load_rooms()` routes any `tlbr != "1111"` into `pool.special`; `"1111"` ensures uniform zero-repeat draws. |
| **Particle Process Mode** | `CPUParticles2D` with `process_mode = 3` (Always) | Hit/destroy particles must keep animating cleanly across hitstop and pause frames. |

---

## 3. Art Direction: 10/90 Contrast & Readability Rule

Each floor defines its own palette and material language, but must obey the same value and saturation budget so projectiles, enemies, and interactive props always read clearly:

| Layer | Screen Budget | Rule |
| :--- | :---: | :--- |
| **Floor Base** | 60% | Low-saturation base tones; **≤10% luminance swing** between adjacent floor tiles so bullets pop. |
| **Props & Cover** | 25% | Mid-dark matte structural tones distinct from floor values. |
| **Walls & Caps** | 5% | Clear 3/4 separation between walkable floor, wall face, lighter top cap, and dark outer void. |
| **Functional Accents** | **10%** | Desaturated small-scale highlights (1–3 px indicators, caution edges, glass glints, subtle status cues) reserved for interaction, state, and wayfinding. |
| **Global `CanvasModulate`** | — | Slightly darkens ambient atmosphere to match the floor's mood without crushing floor seams or projectile contrast. |

### Readability & Lighting Rules
- **No floor noise:** Zero 1 px checkerboard patterns on floor tiles.
- **Key light & AO:** Soft diffused top-left key light (`1 px` top bevel highlight, `1–2 px` AO base shadow).
- **Matte discipline:** Broad painted/structural surfaces stay flat. Only glass, tiny indicators, and micro-sparks receive bright highlights.
- **HDR Glow (`glow_enabled`, `bloom = 0.06`):** Keep debris, dust, glass, paper, and smoke strictly **matte** (`modulate ≤ 1.0`). Only **1–2 px emissive sparks/indicators** get mild HDR overdrive (`self_modulate` ~`1.8–2.5`) so accents pop without flashing the screen.
- **FOW Lights:** Child `PointLight2D` nodes are auto-faded by `FogOfWar`. Use lighting functionally to frame focal areas and guide sightlines toward active doors.

---

## 4. Tileset & Layering Rules

- Use a **Decal/Overlay `TileMapLayer`** between the base floor and y-sorted props so surface runs, grates, drains, hatches, scuffs, and low-opacity (`20–30%`) markings composite cleanly over any floor variant.
- Floor base tiles must provide multiple low-contrast variants to prevent obvious tiling without increasing visual noise.
- Wall door-frame trims (`16×32`) must align cleanly with the fixed `2`-tile door opening.

---

## 5. Prop & Particle Rules

### Destructible Cover (`StaticBody2D`, Layers `1+4`, `HurtboxComponent` mask `6`)
- Group cover into clear readability tiers by footprint and durability (e.g., light `1×1` instant-smash props at `1–2 HP`, medium `2×1`/`3×1` waist/chest cover at `5–8 HP`, heavy `2×4`/`4×2` cover at `10 HP`, and tall `2×2` anchor/breach pillars at `12–14 HP`).
- Every multi-hit cover prop must show distinct visual damage states (**intact → worn → critical → destroyed**), with an unmistakable **critical idle telegraph** (e.g., sparks, smoke, grit trickle, vapor leak, or warning strobe) before collapsing.
- All destroyed states convert to a **walkable flat decal** with no remaining solid collision.

### Interactive Physics Props (`RigidBody2D`, Zero Bullet Blocking)
- Tuned for light top-down momentum (`gravity = 0`, low mass `0.5–0.8`, high linear/angular damping `4.0–6.5`, modest bounce `~0.25`).
- Pushable by player walking, roll/slide kicks, and enemies; collide with walls and solid cover, **never** with door triggers or bullets.
- Hard bullet hits apply a small directional impulse and spin (`apply_impulse`) with minimal surface scuff/fleck feedback.

### Particle & Feedback Rules
- All `CPUParticles2D` use `process_mode = 3` (Always), `one_shot = true` for bursts, `z_as_relative = true`, and directional bias opposite/perpendicular to the bullet impact normal (fallback: upward-radial).
- **Never clip death bursts:** Reuse a single impact burst helper (`explosiveness = 1.0`) per prop scene; spawn a **detached transient particle node** (`queue_free` after `lifetime`) on `0 HP`.
- **Heavy hit feel:** Pair high-HP cover hits with a micro-hit-flash (1 frame muted additive flash) or brief `0.06 s` `1 px` horizontal shake (`scenes/misc/shake.gdshader`).
- **Destruction accent:** Major powered/reactive props may trigger a brief local `PointLight2D` flash (e.g., `~0.08 s`, fading `energy 0.9 → 0`) on destruction.

---

## 6. Combat Room & Floor Pacing Rules

- **Open / Bullet-Hell Rooms (50% of combat pool):**
  - Target **~8–14% cover density**.
  - Maintain wide **≥5–8 tile open dodging zones**.
  - Place sparse tactical anchors off-center or along flanks so spiral, ring, and fan patterns remain readable and fair.
- **Close-Quarters Combat / CQC Rooms (50% of combat pool):**
  - Target **~22–32% cover density**.
  - Design tight **2–3 tile lanes** with clear line-of-sight breaks, corner-peeking, kinetic prop interaction, and dynamic breaching as cover collapses into walkable rubble.
- **Corridors & Supporting Rooms:**
  - Connect rooms with visually consistent corridors featuring low-contrast flooring and a continuous centered visual guide strip.
  - Keep existing gameplay invariants intact when restyling shared supporting rooms (such as `shop.tscn`'s `+2.5` Y shop teleport offset).
