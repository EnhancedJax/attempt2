# Design Rules - SFX

- Every feature must have implement all required SFX items before it is considered complete.
- All weapon sound effects must be **high effort** and **high quality**, realistic sound effects (not cheap 8 bit)
- Other SFX elements can be 8 bit styled

## Required Skills

Read these skills before designing, generating, or wiring SFX:

- **`sound-effects`** (`.agents/skills/sound-effects/SKILL.md`): Design, layer, render, level, measure, audition (`audition.html`), and export 48 kHz WAV SFX + Godot `AudioStreamRandomizer` `.tres` files via `scripts/sfx.py`.
  - Run with `uv run --no-project --with numpy .agents/skills/sound-effects/scripts/sfx.py ...` from the project root.
  - Keep intermediate render folders out of game imports (each render includes `.gdignore`).
  - Use `retro.*` and `ui.*` recipes for 8-bit/HUD SFX; use multi-layer stacks (transient, body, low, tail), timed mechanical sequences, `modal` physics, and recorded `sample` layers (FSD50K or imported packs) for realistic weapons.
  - Export for Godot with `--target godot` (writes 16-bit dithered 48 kHz WAVs, `manifest.json`, loop-safe `AudioStreamWAV` data, and no-repeat `AudioStreamRandomizer` `.tres` files).
- **`godot-audio`** (`.agents/skills/godot-audio/SKILL.md`): Wire exported SFX into Godot 4.7 scenes, verify audio bus names (`check_audio_buses.gd`), set `max_polyphony`, configure import loop flags, and handle `volume_linear` sliders.

## Reusing Existing Audio

- Import existing similar SFX into the `sfx.py` library (`samples --add ... --licence <licence>`) so they can be reused as `sample` layers with trims, pitch/filter shifts, envelopes, and synthesis sweeteners.
- Reuse secondary/mechanical layers (e.g., handling, UI clicks, ambient textures) to keep the game cohesive, while layering distinct transients or bodies for hero/primary sounds so new assets don't feel copy-pasted.
- Use `sfx.py readout` / `spectrogram` on existing SFX as reference targets for attack, decay tail, low-end weight, and octave-band balance.

## Environment Notes

- **FSD50K sample library**: Stored at `~/.sfx-skill/library` (needed for realistic recorded `sample` layers).
- **FFmpeg**: Homebrew `ffmpeg` supports WAV/FLAC/MP3, but lacks Vorbis (`--formats ogg` requires `ffmpeg-full`). Prefer WAV for SFX as recommended by Godot.
- **`music-production` skill** (`.agents/skills/music-production`): Optional; only needed for `surge` / `surge_fx` or sampled `instrument` layers (requires `--config` / `MUSIC_SKILL_CONFIG`).
