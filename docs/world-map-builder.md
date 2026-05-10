# World Map Builder

## Overview

r-edmond's world is generated from real OpenStreetMap data of Downtown Redmond, WA. Building footprints and road geometry are fetched at design time via a Node.js script, transformed into Roblox stud coordinates, and split into 300-stud grid chunks. At runtime, the server pre-loads chunks around spawn and streams more on-demand as players move.

## Architecture

```
                    Design time                          Runtime
                    ───────────                          ───────

   OpenStreetMap                  ┌──────────────┐
   (Overpass API)  ───────────►   │  fetch-      │
                                  │  map-data.js │
                                  └──────┬───────┘
                                         │
                                         ▼
                            ┌────────────────────────────┐
                            │ src/shared/mapdata/        │
                            │   WorldAnchor.luau         │ ◄── Single source of truth
                            │   chunks/                  │     for lat/lng/scale
                            │     chunk_-2_-2.luau       │
                            │     chunk_-2_-1.luau       │
                            │     ...                    │
                            │     chunk_4_4.luau         │
                            └─────────────┬──────────────┘
                                          │
                                          │ require() at runtime
                                          ▼
                                 ┌─────────────────┐
                                 │ ChunkStreamer   │
                                 │ - boot pre-load │
                                 │ - per-player    │
                                 │   streaming     │
                                 └────────┬────────┘
                                          │
                                          ▼
                            ┌─────────────────────────────┐
                            │ Workspace.MapGenerated/     │
                            │   Buildings/                │
                            │   Roads/                    │
                            └─────────────────────────────┘
```

## Coordinate System

### World Anchor

`src/shared/mapdata/WorldAnchor.luau` is the single source of truth for world coordinates:

```luau
return {
    lat = 47.673,        -- Downtown Redmond, WA
    lng = -122.121,
    scale = 3,           -- studs per meter
    chunkSize = 300,     -- studs per chunk side
    spawnChunk = { cx = 0, cz = 0 },
}
```

- World origin (0, 0) corresponds to the anchor lat/lng
- 1 meter = 3 studs (a Roblox character is ~5 studs ≈ 1.7m, so this feels natural)
- Coordinate system: X = east-west, Y = up, Z = north-south (positive Z is south)
- The anchor is **fixed for the lifetime of the project**. Re-fetching with the same anchor produces compatible data — newly-fetched chunks align seamlessly with existing ones.

### Chunk Grid

The world is divided into a uniform grid of 300×300 stud chunks. Each chunk has integer coordinates `(cx, cz)`:

| Chunk | World bounds (studs) |
|---|---|
| `(0, 0)` | x=[0..300], z=[0..300] |
| `(1, 0)` | x=[300..600], z=[0..300] |
| `(-1, 0)` | x=[-300..0], z=[0..300] |
| `(2, -3)` | x=[600..900], z=[-900..-600] |

Conversion: `(cx, cz) = (floor(x / 300), floor(z / 300))`

## Design-Time Fetch Script

**File:** `scripts/fetch-map-data.js`

### Region mode (primary use)

Fetch a rectangular region of chunks in one call:

```bash
node scripts/fetch-map-data.js --region --min-cx=-4 --max-cx=4 --min-cz=-4 --max-cz=4
```

Steps:
1. Reads anchor values from `WorldAnchor.luau`
2. Computes lat/lng bounding box for the region (with 50m buffer to capture edge buildings)
3. Single Overpass API call for buildings + highways in the area
4. Assigns each building to a chunk by polygon centroid; each road segment by midpoint
5. Writes one `chunk_{cx}_{cz}.luau` per chunk that has at least one building or road
6. Runs `stylua` on the output directory so generated files pass CI format check

### Single-chunk debug mode

```bash
node scripts/fetch-map-data.js --chunk-x=0 --chunk-z=0
```

Equivalent to a 1×1 region. Useful for testing.

### Expanding the world

Because the anchor is fixed, you can expand the world without disturbing existing data. Just run region mode with a larger range:

```bash
# Initially: 5×5 grid (25 chunks)
node scripts/fetch-map-data.js --region --min-cx=-2 --max-cx=2 --min-cz=-2 --max-cz=2

# Later: expand to 9×9 grid (81 chunks). Existing chunks unchanged; new ones added.
node scripts/fetch-map-data.js --region --min-cx=-4 --max-cx=4 --min-cz=-4 --max-cz=4
```

The `chunk_0_0.luau` file produced by both runs is identical — same anchor → same coordinates.

### Building classification

OSM tags are mapped to building types:

| OSM tag | r-edmond type | Material | Color (RGB) |
|---|---|---|---|
| `building=commercial` or `office` | `commercial` | SmoothPlastic | 150, 150, 155 |
| `building=residential`, `house`, `apartments`, `detached` | `residential` | Brick | 160, 100, 70 |
| `building=retail` or any `shop=*` tag | `retail` | SmoothPlastic | 220, 210, 190 |
| Any other building | `other` | SmoothPlastic | 180, 180, 175 |

### Height estimation

Priority order:
1. OSM `height` tag (in meters) → multiplied by scale
2. OSM `building:levels` tag → 3m per level × scale
3. Default by type: commercial=12m, residential=8m, other=6m (× scale)

### Road width

| OSM `highway=` | Width (studs) |
|---|---|
| `primary` | 12 |
| `secondary` | 10 |
| `residential`, `tertiary` | 8 |
| `footway`, `path` | 4 |
| Default | 6 |

## Runtime: ChunkStreamer

**File:** `src/server/mapbuilder/ChunkStreamer.luau`

### Behavior

1. **At server boot:** Creates `Workspace.MapGenerated/{Buildings,Roads}` folders. Pre-loads the 3×3 grid of chunks around `WorldAnchor.spawnChunk` (9 chunks total).

2. **Per-frame heartbeat:** For each connected player, computes their current chunk from `HumanoidRootPart.Position`. If the player has crossed into a new chunk since last frame, runs the load scan.

3. **Load scan:** For the player's current chunk, ensures all 9 chunks in their 3×3 grid are loaded. Skips already-loaded or known-empty chunks.

4. **Per-chunk loading (`loadChunk(cx, cz)`):**
   - Resolves `ReplicatedStorage.Shared.mapdata.chunks.chunk_{cx}_{cz}` ModuleScript
   - If missing → mark as empty, never retry
   - `pcall(require, moduleScript)` → on success, calls `BuildingBuilder.buildAll()` and `RoadBuilder.buildAll()` with the chunk's data
   - On failure or empty content → mark as empty

5. **No unloading.** Once loaded, chunks stay in Workspace for the session. Initial bounded region keeps memory predictable.

### Performance

- Boot cost: build ~9 chunks (or fewer if some are empty). Negligible for the 300-stud size.
- Per-frame cost: cheap — just reads `HumanoidRootPart.Position` per player and compares chunk coords. Load work only fires on chunk-boundary crossings.
- Memory: linearly grows with chunks visited. With Roblox StreamingEnabled, clients only render nearby parts regardless of server state.

### Boundary seam tradeoff (v1 limitation)

A building whose centroid falls in chunk A but extends into chunk B will only render when chunk A is loaded. With 3×3 load radius and 300-stud chunks, this is rarely visible to players. Documented as known limitation; future work could either duplicate boundary buildings or expand the load radius to 5×5.

## File Layout

```
src/shared/mapdata/
├── WorldAnchor.luau              # Single source of truth (lat, lng, scale, chunkSize, spawnChunk)
└── chunks/
    └── chunk_{cx}_{cz}.luau      # Generated per chunk

src/server/mapbuilder/
├── ChunkStreamer.luau            # Boot pre-load + per-player streaming
├── BuildingBuilder.luau          # Builds extruded-polygon buildings from chunk data
└── RoadBuilder.luau              # Builds flat road segments from chunk data

scripts/
└── fetch-map-data.js             # Design-time fetch from OSM Overpass API
```

## Adding More Map Areas

To extend the existing world (more chunks of Downtown Redmond): just re-run with a larger region. Anchor stays the same.

To switch to a different town entirely:
1. Update `WorldAnchor.luau` with the new lat/lng (and spawnChunk if needed)
2. Delete `src/shared/mapdata/chunks/`
3. Re-fetch with region mode

## Future Work (Not Yet Implemented)

- **Chunk unloading** — needed if Workspace exceeds ~10k Parts during long sessions
- **Boundary-spanning buildings** — duplicate or split-and-render strategies
- **Runtime Overpass fetching with DataStore caching** — for unbounded world expansion
- **Multi-region support** — multiple anchors for cross-town teleports
