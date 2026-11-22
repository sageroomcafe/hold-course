# Hold Course — FREE ROAM proof slice (2026-11-22)

Separate copy of v2 (`../game/` is untouched). Live: https://sageroomcafe.github.io/hold-course/free-roam/

- **Fly:** you always cruise forward. Put your thumb down anywhere and slide: left/right turns, up/down climbs/dives. Let go and the turn eases out and the nose levels. PC: arrows / WASD, mouse drag. VIEW button / C / V = chase or cockpit (radar = top-down map, blip = guided ring).
- **Rings:** 20 rings in loose clusters and slow drifting paths. Fly through either side. A flown ring rests 25 s, then glows again. Far rings show a soft glow; an edge arrow points at the nearest one when it's off screen.
- **Landmarks:** NEBULA, RING FIELD, THE QUIET — each changes the colour mood.
- **No fail:** missing costs nothing; the edge of the sky turns you back gently.
- **Sound:** v2 tones/SFX unchanged. Per-zone drone/wind mood exists but is OFF (`ZONE_SOUND_MOOD` in `scripts/main.gd`) until Daniel approves the preview.
- Tuning: `scripts/ship.gd` (speed, turn rates, area size), top of `scripts/main.gd` (rings, zones, aim help).
- Export: `godot --headless --path . --export-release "Web" ../build-freeroam/web/index.html`
- Test: `cd ../build-freeroam && python3 -m http.server 8061 -d web & /workspace/dl/venv/bin/python tools/test_web_freeroam.py http://localhost:8061/index.html pixel`
- Test URL switches: `?edge` (start at the boundary facing out), `?at=nebula|rings|quiet`, plus v2's `hq`, `noglow` …
- Tools: `tools/sim.gd`, `sim2.gd` (headless flight sims), `render_zone_preview.py` + `preview_zones_dump.gd` (zone sound preview).
