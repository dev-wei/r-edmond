# Chunked Map Streaming Design

## Overview

Replace the eager single-file map loading with a chunked, on-demand streaming system. Map data is split into 300-stud grid chunks anchored at a fixed lat/lng. Server pre-loads chunks around spawn at boot, then loads additional chunks on demand as players cross chunk boundaries. The world anchor (lat/lng of grid origin) is locked in a single config file so future fetches always align with existing data.

## Goals

- Lock the world coordinate system to a stable anchor so re-fetching produces compatible data
- Reduce upfront server load by only building chunks players are near
- Provide a clear path to extending the map area without re-shifting existing coordinates
- Keep the system simple — accept v1 limitations (boundary seams, no unloading) and address them later if needed

## Non-Goals (v1)

- Runtime fetching from Overpass API (HttpService dependency, rate limits)
- Chunk unloading (memory bounded by initial fetched region)
- Splitting buildings across chunk boundaries (centroid assignment is good enough)
- Infinite/procedural world expansion

## World Anchor

**File:** `src/shared/mapdata/WorldAnchor.luau`

Single source of truth for world coordinates. Both the design-time Node.js script (parsed via regex) and runtime Luau code reference this file.

```luau
--!strict

return {
	lat = 47.673,
	lng = -122.121,
	scale = 3,
	chunkSize = 300,
	spawnChunk = { cx = 0, cz = 0 },
}
```

| Field | Meaning |
|---|---|
| `lat`, `lng` | World origin = this geocode (Downtown Redmond, WA) |
| `scale` | Studs per meter (1m → 3 studs) |
| `chunkSize` | Studs per chunk side |
| `spawnChunk` | Chunk coordinates of player spawn point |

## Chunk Grid

- Chunk coord from world stud position: `(cx, cz) = (floor(x / 300), floor(z / 300))`
- Chunk world bounds: `[cx*300, (cx+1)*300] × [cz*300, (cz+1)*300]`
- File naming: `src/shared/mapdata/chunks/chunk_{cx}_{cz}.luau`
- Negative coordinates allowed: e.g. `chunk_-1_-2.luau`

**Chunk file format:**
```luau
--!strict

return {
	cx = 0,
	cz = 0,
	buildings = {
		{ id = "way/...", polygon = { ... }, height = ..., buildingType = "..." },
	},
	roads = {
		{ id = "way/...", points = { ... }, width = ..., roadType = "..." },
	},
}
```

**Building/road assignment:** Each building goes into the chunk that contains its polygon centroid (geometric mean of vertices). Each road segment goes into the chunk containing its midpoint.

## Design-Time Fetch Script (Region Mode)

**File:** `scripts/fetch-map-data.js` (modified, replacing the single-file mode)

**Usage:**
```bash
node scripts/fetch-map-data.js --region --min-cx=-2 --max-cx=2 --min-cz=-2 --max-cz=2
```

**Steps:**
1. Read `WorldAnchor.luau` via regex extraction (lines like `lat = 47.673,`)
2. Compute the lat/lng bounding box covering all chunks in the region
3. Single Overpass API call with a 50m buffer beyond the region edges (captures buildings overlapping outer boundaries)
4. For each building, compute polygon centroid in stud coordinates → chunk (cx, cz)
5. For each road segment (each pair of consecutive points), compute midpoint → chunk
6. Group results by chunk
7. Write one `chunk_{cx}_{cz}.luau` per chunk that has at least one building or road

**Single-chunk debug mode:**
```bash
node scripts/fetch-map-data.js --chunk-x=0 --chunk-z=0
```
Equivalent to region mode with `--min-cx=0 --max-cx=0 --min-cz=0 --max-cz=0`. Useful for testing one chunk in isolation.

**No manifest:** The set of available chunks is the set of `chunk_*_*.luau` files in `chunks/`. Runtime detection via `pcall(require, ...)`.

**Initial region:** 5×5 chunks centered at origin (cx=-2..2, cz=-2..2), covering ~1500×1500 studs (~500m × 500m).

## Runtime: ChunkStreamer

**File:** `src/server/mapbuilder/ChunkStreamer.luau` (replaces `MapBuilder.luau`)

### State

```luau
local loadedChunks: { [string]: boolean } = {}      -- "cx,cz" -> true
local emptyChunks: { [string]: boolean } = {}       -- "cx,cz" -> true (no file or no data)
local lastChunkByPlayer: { [Player]: { cx: number, cz: number } } = {}
local chunksFolder: Folder                          -- container in Workspace
```

### API

```luau
ChunkStreamer.start()  -- Boot sequence: pre-load spawn area, attach player tracking
```

### Boot Sequence

1. Create `Workspace.MapGenerated` Folder with `Buildings/` and `Roads/` subfolders
2. Pre-load chunks around `spawnChunk` (3×3 = 9 chunks)
3. Connect `Players.PlayerAdded` and `Players.PlayerRemoving`
4. For already-connected players, set up tracking immediately
5. Connect `RunService.Heartbeat` to the change-detection loop

### Per-Player Tracking

When a player joins:
- On `CharacterAdded`, store a reference (do not immediately scan — Heartbeat handles it)

When a player leaves:
- Remove from `lastChunkByPlayer`

### Heartbeat Loop (per frame)

For each player with a character:
1. Read HumanoidRootPart position
2. Compute current chunk: `(floor(pos.X / 300), floor(pos.Z / 300))`
3. If `lastChunkByPlayer[player]` is nil OR differs from current → trigger load scan
4. Update `lastChunkByPlayer[player]`

### Load Scan

For a player at chunk `(cx, cz)`:
1. For each `(dx, dz)` in `{-1..1, -1..1}` (3×3 grid):
   - `key = (cx+dx) .. "," .. (cz+dz)`
   - If `loadedChunks[key]` or `emptyChunks[key]` → skip
   - Otherwise: `loadChunk(cx+dx, cz+dz)`

### loadChunk(cx, cz)

```luau
local key = cx .. "," .. cz
local moduleName = `chunk_{cx}_{cz}`
local moduleScript = chunksFolder:FindFirstChild(moduleName)

if not moduleScript then
	emptyChunks[key] = true
	return
end

local success, chunkData = pcall(require, moduleScript)
if not success or not chunkData then
	emptyChunks[key] = true
	return
end

if #chunkData.buildings == 0 and #chunkData.roads == 0 then
	emptyChunks[key] = true
	return
end

BuildingBuilder.buildAll(chunkData.buildings, buildingsFolder)
RoadBuilder.buildAll(chunkData.roads, roadsFolder)
loadedChunks[key] = true
```

Note: `chunksFolder` here refers to ReplicatedStorage's mapdata.chunks folder where the .luau files live (Rojo maps `src/shared/mapdata/chunks/` to that location). The `BuildingsFolder` and `RoadsFolder` are in Workspace.

### No Unloading

Once loaded, chunks stay in Workspace for the session. Initial bounded region (5×5 = 25 chunks max) keeps memory predictable.

### Boundary Seam Handling

Accept the limitation in v1: a building extending across a chunk boundary will only render when its centroid-owning chunk is loaded. With 3×3 load radius (chunk + 8 neighbors visible), this is rarely visible in practice. Documented as known v1 limitation.

## Server Init Integration

**File:** `src/server/init.server.luau`

Replace:
```luau
local MapBuilder = require(script.mapbuilder.MapBuilder)
-- ...
MapBuilder.build()
```

With:
```luau
local ChunkStreamer = require(script.mapbuilder.ChunkStreamer)
-- ...
ChunkStreamer.start()
```

## Migration

The existing `src/shared/mapdata/downtown-redmond.luau` was fetched centered on (47.673, -122.121) — already in the correct anchor coordinate system. Migration steps:

1. Build new files (`WorldAnchor.luau`, modified fetch script, `ChunkStreamer.luau`)
2. Run `node scripts/fetch-map-data.js --region --min-cx=-2 --max-cx=2 --min-cz=-2 --max-cz=2`
3. Verify chunks tile correctly (regenerate the top-down preview, compare to old single-file preview)
4. Delete old `downtown-redmond.luau` and `MapBuilder.luau`

## Future Work (Explicitly Not in v1)

- **Chunk unloading** — needed if Workspace exceeds ~10k Parts during long sessions
- **Boundary-spanning buildings** — duplicate or split-and-render strategies
- **Runtime Overpass fetching with DataStore caching** — for unbounded world expansion
- **Larger regions** — single Overpass call may time out beyond ~10×10 chunks; would need multi-call splitting

## Design Decisions

1. **WorldAnchor as single config file** — both Node.js (regex parse) and Luau (require) read from one place; impossible to forget
2. **300-stud chunks** — small enough that each holds 5-15 buildings; big enough that 3×3 = ~900-stud visible area feels comfortable
3. **Centroid assignment over edge-splitting** — simpler; v1 accepts the rare seam
4. **Heartbeat + change detection over polling** — responsive (no 0.5s lag) and cheap (skips work when no one moves)
5. **No manifest file** — runtime detection via `pcall(require)` is simpler and self-consistent with the actual files
6. **Single ChunkStreamer module (not MapBuilder + ChunkStreamer)** — they would be the same thing; one module is clearer
7. **No unloading in v1** — bounded initial region keeps memory predictable; revisit if profiling shows it matters
