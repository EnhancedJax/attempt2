- Ally weapons:
    - Files
        1. code_name.tscn
        2. code_name.gd
        3. code_name.aseprite (do NOT use .png)
            - aseprite MCP should be used to 
                - set up the sprite sheet with the correct frame size and spacing
                - set up the animation tags for idle, shot, reload, cycle, empty
                - export the aseprite file to be directly used in Godot (do NOT export to .png)
            - use AsepriteWizard to embed frames directly into the scene
            - paint main/lit hand pixels #AC00C6 (og_color_1 → #E9AD7D) and shaded hand pixels #DE00FF (og_color_2 → #BA6E57, exact match — not #DF00FF) at full opacity. No outline for hand. sizes 4x4 max, few pixels to describe holding position / holding magazine etc.
        4. static.png (HUD, shop, and floor pickup icon. must be a DIAGONAL orientation of the weapon, towards NE, not a straight-on view)
        6. SFX .wav files
        7. Data registration — add an entry to [player_weapon_data.json](file:///Users/jax/Documents/Github/attempt2/tables/player_weapon_data.json) with `"name"`, `"desc"`, `"rarity"`, and `"code_name"`.
    - .aseprite sprite sheet animations: 
        - idle (resting pose, single frame or subtle loop)
        - shot (generally: recoil and muzzle flash)
        - reload (generally: rotate, magazine eject/insert or breach reload; matches `reload_time`)
        - cycle (optional; bolt-action / pump-action cycle between shots, e.g., `shotgun`, `sniper`)
        - empty (optional; visual empty state when out of ammo, e.g., `rocket_launcher`)
    - animationplayer animations:
        - equip weapon (scale and rotate can be used)
    - SFX
        - shot (required)
        - reload (required)
        - equip / rack / cycle (depending on weapon type)