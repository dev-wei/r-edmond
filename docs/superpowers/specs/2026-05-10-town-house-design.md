# Town House Design

## Overview

A modern two-story house built from Roblox Part primitives, placed 30 studs north of spawn in Town Square. Visible immediately on spawn as the first landmark. Code-only implementation (no .rbxmx model files).

## Placement

- **Position:** (0, 0, -30) — centered on X axis, 30 studs north of spawn point
- **Orientation:** Front face points south (+Z direction), facing the spawn point
- **Zone:** Within Town Square bounds (zone center 0,0,0, size 100×50×100)

## Structure

Two-story rectangular building with flat overhanging roof.

**Dimensions:**
- Footprint: 20 wide × 16 deep (studs)
- Each floor: 10 studs tall
- Total height: ~21 studs (20 walls + 1 roof)

**Parts list:**

| Part | Size | Position (relative to base center) | Material | Color (RGB) |
|------|------|-------------------------------------|----------|-------------|
| Ground floor walls | 20 × 10 × 16 | (0, 5, 0) | SmoothPlastic | 130, 130, 130 |
| Second floor walls | 20 × 10 × 16 | (0, 15, 0) | SmoothPlastic | 140, 140, 140 |
| Floor divider | 20 × 0.5 × 16 | (0, 10, 0) | SmoothPlastic | 60, 60, 60 |
| Flat roof | 22 × 1 × 18 | (0, 20.5, 0) | SmoothPlastic | 50, 50, 50 |
| Front door | 4 × 7 × 0.5 | (0, 3.5, 8) | SmoothPlastic | 40, 40, 40 |
| Door step | 6 × 0.5 × 2 | (0, 0.25, 9) | Concrete | 100, 100, 100 |
| Window front-left (ground) | 5 × 4 × 0.5 | (-5.5, 5, 8) | Glass | 170, 210, 240 |
| Window front-right (ground) | 5 × 4 × 0.5 | (5.5, 5, 8) | Glass | 170, 210, 240 |
| Window front-left (upper) | 5 × 4 × 0.5 | (-5.5, 15, 8) | Glass | 170, 210, 240 |
| Window front-right (upper) | 5 × 4 × 0.5 | (5.5, 15, 8) | Glass | 170, 210, 240 |

All parts are Anchored, CanCollide true (walls), and parented to a Model in Workspace.

## Visual Style

- Modern/minimalist: clean geometry, no ornamental details
- Slight color variation between floors (lighter upper floor) for visual interest
- Roof overhangs 1 stud on each side
- Glass windows are semi-transparent (Transparency 0.3)
- Front door is recessed into the front wall face

## Implementation

**New file:** `src/server/buildings/HouseBuilder.luau`

- Exports a `build()` function that constructs the house Model and parents it to Workspace
- Called from `src/server/init.server.luau` during server startup (after ZoneService, before PlayerService)
- All parts grouped under a single Model named "TownHouse"
- No gameplay interaction — purely visual scenery

**Modified file:** `src/server/init.server.luau`

- Add `require` and call to `HouseBuilder.build()` after zone setup

## Design Decisions

1. **Code-only** — version-controlled, reviewable, no binary model files
2. **Hollow exterior only** — no interior rooms (YAGNI — add when gameplay needs it)
3. **Static** — no moving parts, no interaction triggers, no collision groups beyond default
4. **Single house** — one landmark to start; more buildings added as the town grows
