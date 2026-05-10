# OSM Map Generation Design

## Overview

A two-phase system that pulls real building and road geometry from OpenStreetMap and generates a Roblox town from Part primitives. Design-time script fetches + transforms the data; runtime builder constructs the Parts on server start.

## Scope

- **Location:** Downtown Redmond, WA (center ~47.673, -122.121)
- **Area:** ~75m radius (~1 city block)
- **Expected output:** 10-20 buildings + surrounding road segments
- **Part budget:** ~200-300 Parts total

## Phase 1: Design-Time Script

### Script

- **File:** `scripts/fetch-map-data.js`
- **Runtime:** Node.js (no npm dependencies, uses built-in `https` and `fs`)
- **Usage:** `node scripts/fetch-map-data.js --lat=47.673 --lng=-122.121 --radius=75`
- **Output:** `src/shared/mapdata/downtown-redmond.luau`

### Data Source

OpenStreetMap Overpass API (free, no API key required).

**Query:**
```
[out:json];
(
  way["building"](around:{radius},{lat},{lng});
  way["highway"](around:{radius},{lat},{lng});
);
out body;
>;
out skel qt;
```

### Coordinate Transformation

- Center coordinate (from args) becomes stud origin (0, 0)
- Lat/lng to meters: linear approximation (1° lat ≈ 111,000m, 1° lng ≈ 111,000m × cos(lat))
- Meters to studs: multiply by scale factor of 3 (1 meter = 3 studs)
- A Roblox character is ~5 studs tall ≈ 1.7m real-world, so scale feels natural

### Height Estimation

Priority order:
1. OSM `height` tag → use directly (meters × 3)
2. OSM `building:levels` tag → levels × 3m × 3 studs/m = levels × 9 studs
3. Default by building type: commercial=36 studs (12m), residential=24 studs (8m), other=18 studs (6m)

### Output Format

```luau
return {
    origin = { lat = 47.673, lng = -122.121 },
    scale = 3,
    buildings = {
        {
            id = "way/123456",
            polygon = { { x = 0, z = 0 }, { x = 15, z = 0 }, { x = 15, z = 20 }, { x = 0, z = 20 } },
            height = 36,
            buildingType = "commercial",
        },
    },
    roads = {
        {
            id = "way/789012",
            points = { { x = -50, z = 10 }, { x = 50, z = 10 } },
            width = 8,
            roadType = "residential",
        },
    },
}
```

- `polygon` — list of {x, z} points in stud coordinates forming the building footprint (closed polygon, last point connects to first)
- `height` — building height in studs
- `buildingType` — one of: "commercial", "residential", "retail", "other"
- `points` — list of {x, z} points forming the road centerline
- `width` — road width in studs
- `roadType` — one of: "primary", "secondary", "residential", "footway"

### Building Type Classification

From OSM tags:
- `building=commercial` or `building=office` → "commercial"
- `building=residential` or `building=house` or `building=apartments` → "residential"
- `building=retail` or `shop=*` → "retail"
- Everything else → "other"

### Road Width by Type

- `highway=primary` → 12 studs
- `highway=secondary` → 10 studs
- `highway=residential` or `highway=tertiary` → 8 studs
- `highway=footway` or `highway=path` → 4 studs
- Default → 6 studs

## Phase 2: Runtime Builder

### File Structure

```
src/server/mapbuilder/
├── MapBuilder.luau        # Entry point: reads mapdata, delegates
├── BuildingBuilder.luau   # Constructs building Models from polygons
└── RoadBuilder.luau       # Constructs road Parts from polylines
src/shared/mapdata/
└── downtown-redmond.luau  # Generated metadata file
```

### MapBuilder.luau

- Requires the mapdata module
- Calls `BuildingBuilder.buildAll(mapdata.buildings)`
- Calls `RoadBuilder.buildAll(mapdata.roads)`
- Parents everything under a "MapGenerated" Folder in Workspace

### BuildingBuilder.luau

Constructs each building as a Model with extruded polygon walls:

**For each building:**
1. Create a Model named by building id
2. For each edge (pair of consecutive polygon vertices):
   - Calculate wall length (distance between points)
   - Calculate wall angle (atan2 of direction)
   - Create a Part: Size = (length, height, 0.5), positioned at edge midpoint, rotated to face outward
3. Create a roof Part: flat Part covering the polygon's bounding box at Y = height
4. Create a floor Part: flat Part covering the polygon's bounding box at Y = 0
5. Assign color/material by buildingType

**Material/Color mapping:**

| buildingType | Material | Color (RGB) |
|---|---|---|
| commercial | SmoothPlastic | 150, 150, 155 |
| residential | Brick | 160, 100, 70 |
| retail | SmoothPlastic | 220, 210, 190 |
| other | SmoothPlastic | 180, 180, 175 |

**Roof:** All roofs are flat, SmoothPlastic, dark gray (RGB 60, 60, 65).

### RoadBuilder.luau

Constructs each road as a series of flat Parts:

**For each road segment (pair of consecutive points):**
1. Calculate segment length and angle
2. Create a Part: Size = (length, 0.2, width), positioned at segment midpoint, Y = 0.1, rotated to align with direction
3. Material: SmoothPlastic, Color: dark gray (RGB 50, 50, 55)

### Integration

In `src/server/init.server.luau`, add after `HouseBuilder.build()`:

```luau
local MapBuilder = require(script.mapbuilder.MapBuilder)
MapBuilder.build()
```

## Design Decisions

1. **OSM only (no Google APIs)** — free, no API key, provides actual polygon geometry. Google Street View is visual-only (no structured data).
2. **Luau module output (not JSON)** — can be `require()`d directly at runtime, no JSON parser needed. Version-controlled like any other source file.
3. **Extruded polygon walls** — each edge is a separate Part. More Parts than a box, but preserves recognizable building shapes (the whole point of using real data).
4. **Scale = 3 studs/meter** — matches Roblox character proportions. A 3-story building (9m) = 27 studs tall, which feels right.
5. **No npm dependencies** — the script uses only Node.js built-ins. Overpass API returns JSON over HTTPS, coordinate math is arithmetic.
6. **Bounding box roof/floor** — simplified vs. exact polygon fill. A polygon-shaped roof would require triangulation; bounding box is good enough for flat roofs viewed from below.
7. **HouseBuilder kept** — the manually-placed house remains as-is. It's within Town Square zone and won't overlap with the OSM-generated area (which can be offset if needed).
