# Chunked Map Streaming Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the eager single-file map loading with a chunked streaming system anchored to a fixed lat/lng. Server pre-loads chunks around spawn, then loads more as players cross chunk boundaries.

**Architecture:** A `WorldAnchor.luau` config file is the single source of truth for world coordinates. The fetch script gains a `--region` mode that produces one `chunk_{cx}_{cz}.luau` file per non-empty grid chunk. A `ChunkStreamer` module handles boot-time pre-loading and per-player on-demand loading via Heartbeat-based change detection. No unloading in v1.

**Tech Stack:** Node.js (built-in https/fs), OSM Overpass API, Luau strict mode, Roblox RunService Heartbeat

---

## File Structure

```
src/shared/mapdata/
├── WorldAnchor.luau              # NEW — anchor config (lat, lng, scale, chunkSize, spawnChunk)
└── chunks/
    ├── chunk_0_0.luau            # NEW — generated chunk files
    ├── chunk_-1_0.luau
    └── ...                       # one per non-empty chunk

src/server/mapbuilder/
├── ChunkStreamer.luau            # NEW — replaces MapBuilder
├── BuildingBuilder.luau          # UNCHANGED
├── RoadBuilder.luau              # UNCHANGED
└── MapBuilder.luau               # DELETED

src/shared/mapdata/
└── downtown-redmond.luau         # DELETED — replaced by chunks

scripts/
└── fetch-map-data.js             # MODIFIED — adds --region and --chunk-x/--chunk-z modes

src/server/init.server.luau       # MODIFIED — replace MapBuilder.build() with ChunkStreamer.start()
```

---

## Task 1: Create WorldAnchor Config Module

**Files:**
- Create: `src/shared/mapdata/WorldAnchor.luau`

- [ ] **Step 1: Create the file**

```luau
--!strict

local WorldAnchor = {
	lat = 47.673,
	lng = -122.121,
	scale = 3,
	chunkSize = 300,
	spawnChunk = { cx = 0, cz = 0 },
}

return WorldAnchor
```

- [ ] **Step 2: Commit**

```bash
git add src/shared/mapdata/WorldAnchor.luau
git commit -m "feat: add WorldAnchor as single source of truth for map coordinates"
```

---

## Task 2: Update Fetch Script — Read WorldAnchor and Add Region Mode

**Files:**
- Modify: `scripts/fetch-map-data.js`

- [ ] **Step 1: Replace `scripts/fetch-map-data.js` with the updated version**

Overwrite the entire file with this content:

```javascript
#!/usr/bin/env node

const https = require("https");
const fs = require("fs");
const path = require("path");

// ===== Read WorldAnchor.luau =====

function readWorldAnchor() {
  const anchorPath = path.join(
    __dirname,
    "..",
    "src",
    "shared",
    "mapdata",
    "WorldAnchor.luau"
  );
  const text = fs.readFileSync(anchorPath, "utf8");

  function pick(name) {
    const re = new RegExp(`${name}\\s*=\\s*([\\-\\d.]+)`);
    const m = text.match(re);
    if (!m) throw new Error(`WorldAnchor.luau missing field: ${name}`);
    return parseFloat(m[1]);
  }

  return {
    lat: pick("lat"),
    lng: pick("lng"),
    scale: pick("scale"),
    chunkSize: pick("chunkSize"),
  };
}

// ===== Argument parsing =====

const args = {};
process.argv.slice(2).forEach((arg) => {
  const eq = arg.indexOf("=");
  if (arg === "--region") {
    args.region = true;
  } else if (eq > 0) {
    const key = arg.slice(2, eq);
    const value = arg.slice(eq + 1);
    args[key] = parseFloat(value);
  }
});

// ===== Coordinate conversions =====

const ANCHOR = readWorldAnchor();

function metersToLatLng(metersX, metersZ) {
  // metersZ is positive=south (Roblox -Z = north). Convert to delta-lat first.
  const deltaLat = -metersZ / 111000;
  const deltaLng = metersX / (111000 * Math.cos((ANCHOR.lat * Math.PI) / 180));
  return { lat: ANCHOR.lat + deltaLat, lng: ANCHOR.lng + deltaLng };
}

function latLngToMeters(nodeLat, nodeLng) {
  const latMeters = (nodeLat - ANCHOR.lat) * 111000;
  const lngMeters =
    (nodeLng - ANCHOR.lng) * 111000 * Math.cos((ANCHOR.lat * Math.PI) / 180);
  return { x: lngMeters, z: -latMeters };
}

function studsToChunk(x, z) {
  return {
    cx: Math.floor(x / ANCHOR.chunkSize),
    cz: Math.floor(z / ANCHOR.chunkSize),
  };
}

function chunkBoundsStuds(cx, cz) {
  const x0 = cx * ANCHOR.chunkSize;
  const z0 = cz * ANCHOR.chunkSize;
  return {
    x0,
    x1: x0 + ANCHOR.chunkSize,
    z0,
    z1: z0 + ANCHOR.chunkSize,
  };
}

// ===== OSM classification =====

function classifyBuilding(tags) {
  const buildingTag = tags.building || "";
  if (buildingTag === "commercial" || buildingTag === "office") return "commercial";
  if (
    buildingTag === "residential" ||
    buildingTag === "house" ||
    buildingTag === "apartments" ||
    buildingTag === "detached"
  )
    return "residential";
  if (buildingTag === "retail" || tags.shop) return "retail";
  return "other";
}

function estimateHeight(tags, buildingType) {
  if (tags.height) {
    return parseFloat(tags.height) * ANCHOR.scale;
  }
  if (tags["building:levels"]) {
    return parseInt(tags["building:levels"]) * 3 * ANCHOR.scale;
  }
  switch (buildingType) {
    case "commercial":
      return 12 * ANCHOR.scale;
    case "residential":
      return 8 * ANCHOR.scale;
    default:
      return 6 * ANCHOR.scale;
  }
}

function getRoadWidth(tags) {
  const type = tags.highway || "";
  switch (type) {
    case "primary":
      return 12;
    case "secondary":
      return 10;
    case "residential":
    case "tertiary":
      return 8;
    case "footway":
    case "path":
      return 4;
    default:
      return 6;
  }
}

function classifyRoad(tags) {
  const type = tags.highway || "";
  if (type === "primary") return "primary";
  if (type === "secondary") return "secondary";
  if (type === "footway" || type === "path") return "footway";
  return "residential";
}

// ===== Overpass fetch =====

function fetchOverpass(query) {
  return new Promise((resolve, reject) => {
    const url = `https://overpass-api.de/api/interpreter?data=${encodeURIComponent(query)}`;
    const options = {
      headers: {
        "User-Agent": "r-edmond-roblox-map-fetcher/1.0",
        Accept: "application/json",
      },
    };
    https
      .get(url, options, (res) => {
        let data = "";
        res.on("data", (chunk) => (data += chunk));
        res.on("end", () => {
          if (res.statusCode !== 200) {
            reject(new Error(`HTTP ${res.statusCode}: ${data.slice(0, 200)}`));
            return;
          }
          resolve(JSON.parse(data));
        });
      })
      .on("error", reject);
  });
}

// ===== Geometry helpers =====

function polygonCentroidStuds(polygon) {
  let sx = 0,
    sz = 0;
  for (const p of polygon) {
    sx += p.x;
    sz += p.z;
  }
  return { x: sx / polygon.length, z: sz / polygon.length };
}

function num(n) {
  return Math.round(n * 10) / 10;
}

// ===== Luau output =====

function chunkToLuau(cx, cz, buildings, roads) {
  let out = "-- Generated by scripts/fetch-map-data.js\n";
  out += "-- Do not edit manually\n";
  out += "--!strict\n\n";
  out += "local chunk = {\n";
  out += `\tcx = ${cx},\n`;
  out += `\tcz = ${cz},\n`;
  out += "\tbuildings = {\n";
  for (const b of buildings) {
    out += "\t\t{\n";
    out += `\t\t\tid = "${b.id}",\n`;
    out += "\t\t\tpolygon = { ";
    out += b.polygon.map((p) => `{ x = ${num(p.x)}, z = ${num(p.z)} }`).join(", ");
    out += " },\n";
    out += `\t\t\theight = ${num(b.height)},\n`;
    out += `\t\t\tbuildingType = "${b.buildingType}",\n`;
    out += "\t\t},\n";
  }
  out += "\t},\n";
  out += "\troads = {\n";
  for (const r of roads) {
    out += "\t\t{\n";
    out += `\t\t\tid = "${r.id}",\n`;
    out += "\t\t\tpoints = { ";
    out += r.points.map((p) => `{ x = ${num(p.x)}, z = ${num(p.z)} }`).join(", ");
    out += " },\n";
    out += `\t\t\twidth = ${r.width},\n`;
    out += `\t\t\troadType = "${r.roadType}",\n`;
    out += "\t\t},\n";
  }
  out += "\t},\n";
  out += "}\n\n";
  out += "return chunk\n";
  return out;
}

// ===== Main fetch logic =====

async function fetchAndChunkRegion(minCx, maxCx, minCz, maxCz) {
  // Compute bounding box with 50m buffer
  const minX = minCx * ANCHOR.chunkSize;
  const maxX = (maxCx + 1) * ANCHOR.chunkSize;
  const minZ = minCz * ANCHOR.chunkSize;
  const maxZ = (maxCz + 1) * ANCHOR.chunkSize;

  const bufferStuds = 50 * ANCHOR.scale;
  const bufferedMinX = minX - bufferStuds;
  const bufferedMaxX = maxX + bufferStuds;
  const bufferedMinZ = minZ - bufferStuds;
  const bufferedMaxZ = maxZ + bufferStuds;

  // Convert to lat/lng (note: Z=positive is south)
  const minMetersX = bufferedMinX / ANCHOR.scale;
  const maxMetersX = bufferedMaxX / ANCHOR.scale;
  const minMetersZ = bufferedMinZ / ANCHOR.scale;
  const maxMetersZ = bufferedMaxZ / ANCHOR.scale;

  const sw = metersToLatLng(minMetersX, maxMetersZ); // SW corner
  const ne = metersToLatLng(maxMetersX, minMetersZ); // NE corner

  console.log(
    `Fetching region cx=[${minCx}..${maxCx}], cz=[${minCz}..${maxCz}]`
  );
  console.log(`  bbox: (${sw.lat}, ${sw.lng}) to (${ne.lat}, ${ne.lng})`);

  const query = `
[out:json];
(
  way["building"](${sw.lat},${sw.lng},${ne.lat},${ne.lng});
  way["highway"](${sw.lat},${sw.lng},${ne.lat},${ne.lng});
);
out body;
>;
out skel qt;
`;

  const data = await fetchOverpass(query);

  const nodes = {};
  for (const el of data.elements) {
    if (el.type === "node") {
      nodes[el.id] = { lat: el.lat, lon: el.lon };
    }
  }

  // chunks: { "cx,cz" -> { cx, cz, buildings: [], roads: [] } }
  const chunks = {};

  function getChunk(cx, cz) {
    const key = `${cx},${cz}`;
    if (!chunks[key]) {
      chunks[key] = { cx, cz, buildings: [], roads: [] };
    }
    return chunks[key];
  }

  for (const el of data.elements) {
    if (el.type !== "way" || !el.tags) continue;

    if (el.tags.building) {
      const polygon = [];
      for (const nodeId of el.nodes) {
        const node = nodes[nodeId];
        if (!node) continue;
        const pos = latLngToMeters(node.lat, node.lon);
        polygon.push({ x: pos.x * ANCHOR.scale, z: pos.z * ANCHOR.scale });
      }
      if (
        polygon.length > 1 &&
        polygon[0].x === polygon[polygon.length - 1].x &&
        polygon[0].z === polygon[polygon.length - 1].z
      ) {
        polygon.pop();
      }
      if (polygon.length < 3) continue;

      const buildingType = classifyBuilding(el.tags);
      const centroid = polygonCentroidStuds(polygon);
      const { cx, cz } = studsToChunk(centroid.x, centroid.z);

      // Only include if centroid falls within the requested region
      if (cx < minCx || cx > maxCx || cz < minCz || cz > maxCz) continue;

      getChunk(cx, cz).buildings.push({
        id: `way/${el.id}`,
        polygon,
        height: estimateHeight(el.tags, buildingType),
        buildingType,
      });
    } else if (el.tags.highway) {
      const points = [];
      for (const nodeId of el.nodes) {
        const node = nodes[nodeId];
        if (!node) continue;
        const pos = latLngToMeters(node.lat, node.lon);
        points.push({ x: pos.x * ANCHOR.scale, z: pos.z * ANCHOR.scale });
      }
      if (points.length < 2) continue;

      const width = getRoadWidth(el.tags);
      const roadType = classifyRoad(el.tags);

      // Each segment goes into the chunk containing its midpoint.
      // Group consecutive segments belonging to the same chunk into runs.
      let currentChunk = null;
      let currentRun = [];

      for (let i = 0; i < points.length - 1; i++) {
        const p1 = points[i];
        const p2 = points[i + 1];
        const midX = (p1.x + p2.x) / 2;
        const midZ = (p1.z + p2.z) / 2;
        const { cx, cz } = studsToChunk(midX, midZ);

        if (cx < minCx || cx > maxCx || cz < minCz || cz > maxCz) {
          // flush current run if any
          if (currentRun.length >= 2 && currentChunk) {
            getChunk(currentChunk.cx, currentChunk.cz).roads.push({
              id: `way/${el.id}`,
              points: currentRun.slice(),
              width,
              roadType,
            });
          }
          currentChunk = null;
          currentRun = [];
          continue;
        }

        if (
          !currentChunk ||
          currentChunk.cx !== cx ||
          currentChunk.cz !== cz
        ) {
          if (currentRun.length >= 2 && currentChunk) {
            getChunk(currentChunk.cx, currentChunk.cz).roads.push({
              id: `way/${el.id}`,
              points: currentRun.slice(),
              width,
              roadType,
            });
          }
          currentChunk = { cx, cz };
          currentRun = [p1];
        }
        currentRun.push(p2);
      }
      if (currentRun.length >= 2 && currentChunk) {
        getChunk(currentChunk.cx, currentChunk.cz).roads.push({
          id: `way/${el.id}`,
          points: currentRun.slice(),
          width,
          roadType,
        });
      }
    }
  }

  // Write chunk files
  const outputDir = path.join(__dirname, "..", "src", "shared", "mapdata", "chunks");
  fs.mkdirSync(outputDir, { recursive: true });

  let writtenCount = 0;
  let totalBuildings = 0;
  let totalRoads = 0;

  for (const key in chunks) {
    const c = chunks[key];
    if (c.buildings.length === 0 && c.roads.length === 0) continue;
    const filename = `chunk_${c.cx}_${c.cz}.luau`;
    const filepath = path.join(outputDir, filename);
    fs.writeFileSync(filepath, chunkToLuau(c.cx, c.cz, c.buildings, c.roads));
    writtenCount++;
    totalBuildings += c.buildings.length;
    totalRoads += c.roads.length;
  }

  console.log(
    `Written ${writtenCount} chunk files (${totalBuildings} buildings, ${totalRoads} roads total)`
  );
}

async function main() {
  if (args.region) {
    if (
      args["min-cx"] === undefined ||
      args["max-cx"] === undefined ||
      args["min-cz"] === undefined ||
      args["max-cz"] === undefined
    ) {
      console.error(
        "Region mode requires: --min-cx --max-cx --min-cz --max-cz"
      );
      process.exit(1);
    }
    await fetchAndChunkRegion(
      args["min-cx"],
      args["max-cx"],
      args["min-cz"],
      args["max-cz"]
    );
  } else if (args["chunk-x"] !== undefined && args["chunk-z"] !== undefined) {
    await fetchAndChunkRegion(
      args["chunk-x"],
      args["chunk-x"],
      args["chunk-z"],
      args["chunk-z"]
    );
  } else {
    console.error("Usage:");
    console.error(
      "  node fetch-map-data.js --region --min-cx=-2 --max-cx=2 --min-cz=-2 --max-cz=2"
    );
    console.error("  node fetch-map-data.js --chunk-x=0 --chunk-z=0");
    process.exit(1);
  }
}

main().catch((err) => {
  console.error("Error:", err.message);
  process.exit(1);
});
```

- [ ] **Step 2: Run the script in region mode to generate the initial chunks**

```bash
node scripts/fetch-map-data.js --region --min-cx=-2 --max-cx=2 --min-cz=-2 --max-cz=2
```

Expected output (numbers will vary based on OSM data):
```
Fetching region cx=[-2..2], cz=[-2..2]
  bbox: (..., ...) to (..., ...)
Written N chunk files (B buildings, R roads total)
```

- [ ] **Step 3: Verify chunk files were created**

```bash
ls src/shared/mapdata/chunks/
```

Expected: a list of `chunk_*_*.luau` files. At minimum `chunk_0_0.luau` should exist (covers spawn).

- [ ] **Step 4: Spot-check one chunk file**

```bash
head -20 src/shared/mapdata/chunks/chunk_0_0.luau
```

Expected: a valid Luau module with `cx = 0`, `cz = 0`, and entries in `buildings` and/or `roads`.

- [ ] **Step 5: Commit**

```bash
git add scripts/fetch-map-data.js src/shared/mapdata/chunks/
git commit -m "feat: fetch script supports region mode and writes per-chunk files"
```

---

## Task 3: Create ChunkStreamer Module

**Files:**
- Create: `src/server/mapbuilder/ChunkStreamer.luau`

- [ ] **Step 1: Create the file**

```luau
--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BuildingBuilder = require(script.Parent.BuildingBuilder)
local RoadBuilder = require(script.Parent.RoadBuilder)

local WorldAnchor = require(ReplicatedStorage.Shared.mapdata.WorldAnchor)

local LOAD_RADIUS = 1 -- 3x3 grid around player

local ChunkStreamer = {}

-- State
local loadedChunks: { [string]: boolean } = {}
local emptyChunks: { [string]: boolean } = {}
local lastChunkByPlayer: { [Player]: { cx: number, cz: number } } = {}

local buildingsFolder: Folder
local roadsFolder: Folder
local chunksDataFolder: Instance

local function chunkKey(cx: number, cz: number): string
	return cx .. "," .. cz
end

local function loadChunk(cx: number, cz: number)
	local key = chunkKey(cx, cz)
	if loadedChunks[key] or emptyChunks[key] then
		return
	end

	local moduleName = `chunk_{cx}_{cz}`
	local moduleScript = chunksDataFolder:FindFirstChild(moduleName)
	if not moduleScript then
		emptyChunks[key] = true
		return
	end

	local success, chunkData = pcall(require, moduleScript)
	if not success or type(chunkData) ~= "table" then
		emptyChunks[key] = true
		return
	end

	local hasBuildings = chunkData.buildings and #chunkData.buildings > 0
	local hasRoads = chunkData.roads and #chunkData.roads > 0

	if not hasBuildings and not hasRoads then
		emptyChunks[key] = true
		return
	end

	if hasBuildings then
		BuildingBuilder.buildAll(chunkData.buildings, buildingsFolder)
	end
	if hasRoads then
		RoadBuilder.buildAll(chunkData.roads, roadsFolder)
	end

	loadedChunks[key] = true
end

local function loadAround(cx: number, cz: number)
	for dx = -LOAD_RADIUS, LOAD_RADIUS do
		for dz = -LOAD_RADIUS, LOAD_RADIUS do
			loadChunk(cx + dx, cz + dz)
		end
	end
end

local function getPlayerChunk(player: Player): ({ cx: number, cz: number }?)
	local character = player.Character
	if not character then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return nil
	end
	local pos = rootPart.Position
	return {
		cx = math.floor(pos.X / WorldAnchor.chunkSize),
		cz = math.floor(pos.Z / WorldAnchor.chunkSize),
	}
end

local function onHeartbeat()
	for _, player in Players:GetPlayers() do
		local current = getPlayerChunk(player)
		if not current then
			continue
		end

		local last = lastChunkByPlayer[player]
		if not last or last.cx ~= current.cx or last.cz ~= current.cz then
			loadAround(current.cx, current.cz)
			lastChunkByPlayer[player] = current
		end
	end
end

local function onPlayerRemoving(player: Player)
	lastChunkByPlayer[player] = nil
end

function ChunkStreamer.start()
	-- Set up Workspace folders
	local mapGenerated = Instance.new("Folder")
	mapGenerated.Name = "MapGenerated"

	buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = mapGenerated

	roadsFolder = Instance.new("Folder")
	roadsFolder.Name = "Roads"
	roadsFolder.Parent = mapGenerated

	mapGenerated.Parent = Workspace

	-- Resolve chunks data folder once
	chunksDataFolder = ReplicatedStorage.Shared.mapdata.chunks

	-- Pre-load spawn area
	loadAround(WorldAnchor.spawnChunk.cx, WorldAnchor.spawnChunk.cz)

	-- Wire up player tracking
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	-- Heartbeat-based change detection
	RunService.Heartbeat:Connect(onHeartbeat)
end

return ChunkStreamer
```

- [ ] **Step 2: Commit**

```bash
git add src/server/mapbuilder/ChunkStreamer.luau
git commit -m "feat: add ChunkStreamer with on-demand chunk loading"
```

---

## Task 4: Replace MapBuilder With ChunkStreamer in Server Init

**Files:**
- Modify: `src/server/init.server.luau`

- [ ] **Step 1: Update the require**

In `src/server/init.server.luau`, replace this line:

```luau
local MapBuilder = require(script.mapbuilder.MapBuilder)
```

with:

```luau
local ChunkStreamer = require(script.mapbuilder.ChunkStreamer)
```

- [ ] **Step 2: Update the call**

Replace this line:

```luau
MapBuilder.build()
```

with:

```luau
ChunkStreamer.start()
```

The full updated file should read:

```luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local store = require(ReplicatedStorage.Shared.store)
local slices = require(ReplicatedStorage.Shared.store.slices)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local PlayerService = require(script.player.PlayerService)
local ZoneService = require(script.zones.ZoneService)
local ChunkStreamer = require(script.mapbuilder.ChunkStreamer)

local broadcaster = Reflex.createBroadcaster({
	producers = slices,
	dispatch = function(player: Player, actions: { any })
		local remote = Remotes.getEvent("ReflexDispatch")
		remote:FireClient(player, actions)
	end,
})

store:applyMiddleware(broadcaster.middleware)

local hydrateRemote = Remotes.getEvent("ReflexHydrate")
hydrateRemote.OnServerEvent:Connect(function(player: Player)
	broadcaster:start(player)
end)

ZoneService.start()
ChunkStreamer.start()
PlayerService.start()
```

- [ ] **Step 3: Commit**

```bash
git add src/server/init.server.luau
git commit -m "feat: switch server init from MapBuilder to ChunkStreamer"
```

---

## Task 5: Delete Obsolete Files

**Files:**
- Delete: `src/shared/mapdata/downtown-redmond.luau`
- Delete: `src/server/mapbuilder/MapBuilder.luau`

- [ ] **Step 1: Delete files**

```bash
rm src/shared/mapdata/downtown-redmond.luau
rm src/server/mapbuilder/MapBuilder.luau
```

- [ ] **Step 2: Commit deletion**

```bash
git add -A
git commit -m "feat: remove obsolete single-file map data and MapBuilder"
```

---

## Task 6: Rebuild and Verify

- [ ] **Step 1: Rebuild the game file**

```bash
rojo build -o r-edmond.rbxlx
```

Expected: `Built project to r-edmond.rbxlx`

- [ ] **Step 2: Open in Studio and verify**

If `rojo serve` is running, just press Play. Otherwise:

```bash
open r-edmond.rbxlx
```

Press F5 (Play). Verify:
- Character spawns at the spawn point
- In Explorer panel: `Workspace.MapGenerated.Buildings` contains building Models from the spawn-area chunks
- In Explorer panel: `Workspace.MapGenerated.Roads` contains road Parts
- Output window shows no errors
- Walk the character a few hundred studs in any direction (e.g., across a chunk boundary) — observe new buildings/roads appearing in the Explorer as `loadChunk` runs for newly-needed chunks

- [ ] **Step 3: Verify ReplicatedStorage chunks folder**

In Explorer at runtime, expand `ReplicatedStorage.Shared.mapdata.chunks` — you should see all the `chunk_*_*` ModuleScripts that were generated.

- [ ] **Step 4: Final commit**

```bash
git add -A
git commit -m "feat: chunked map streaming for Downtown Redmond"
```
