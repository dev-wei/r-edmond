# Town House Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a modern two-story house from Part primitives, placed 30 studs north of spawn as the first visible landmark.

**Architecture:** A single builder module constructs a Model containing ~10 Parts (walls, roof, windows, door) and parents it to Workspace. Called from the server entry point during startup.

**Tech Stack:** Luau strict mode, Roblox Part instances, existing server init pattern

---

## File Structure

```
src/server/buildings/
└── HouseBuilder.luau    # Constructs the house Model from Parts
src/server/init.server.luau  # Modified: add HouseBuilder.build() call
```

---

## Task 1: Create HouseBuilder Module

**Files:**
- Create: `src/server/buildings/HouseBuilder.luau`

- [ ] **Step 1: Create `src/server/buildings/HouseBuilder.luau`**

```luau
--!strict

local Workspace = game:GetService("Workspace")

local HouseBuilder = {}

local HOUSE_POSITION = Vector3.new(0, 0, -30)

local function createPart(props: {
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	parent: Instance,
})
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.Position = HOUSE_POSITION + props.position
	part.Color = props.color
	part.Material = props.material
	part.Transparency = props.transparency or 0
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.parent
	return part
end

function HouseBuilder.build()
	local model = Instance.new("Model")
	model.Name = "TownHouse"

	-- Ground floor walls
	createPart({
		name = "GroundFloor",
		size = Vector3.new(20, 10, 16),
		position = Vector3.new(0, 5, 0),
		color = Color3.fromRGB(130, 130, 130),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Second floor walls
	createPart({
		name = "SecondFloor",
		size = Vector3.new(20, 10, 16),
		position = Vector3.new(0, 15, 0),
		color = Color3.fromRGB(140, 140, 140),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Floor divider
	createPart({
		name = "FloorDivider",
		size = Vector3.new(20, 0.5, 16),
		position = Vector3.new(0, 10, 0),
		color = Color3.fromRGB(60, 60, 60),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Flat roof (overhangs 1 stud each side)
	createPart({
		name = "Roof",
		size = Vector3.new(22, 1, 18),
		position = Vector3.new(0, 20.5, 0),
		color = Color3.fromRGB(50, 50, 50),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Front door (front face is +Z side)
	createPart({
		name = "FrontDoor",
		size = Vector3.new(4, 7, 0.5),
		position = Vector3.new(0, 3.5, 8),
		color = Color3.fromRGB(40, 40, 40),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Door step
	createPart({
		name = "DoorStep",
		size = Vector3.new(6, 0.5, 2),
		position = Vector3.new(0, 0.25, 9),
		color = Color3.fromRGB(100, 100, 100),
		material = Enum.Material.Concrete,
		parent = model,
	})

	-- Window: front-left ground floor
	createPart({
		name = "WindowFrontLeftGround",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(-5.5, 5, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-right ground floor
	createPart({
		name = "WindowFrontRightGround",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(5.5, 5, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-left upper floor
	createPart({
		name = "WindowFrontLeftUpper",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(-5.5, 15, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-right upper floor
	createPart({
		name = "WindowFrontRightUpper",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(5.5, 15, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	model.PrimaryPart = model:FindFirstChild("GroundFloor") :: BasePart
	model.Parent = Workspace
end

return HouseBuilder
```

- [ ] **Step 2: Commit**

```bash
git add src/server/buildings/HouseBuilder.luau
git commit -m "feat: add HouseBuilder module for modern two-story house"
```

---

## Task 2: Integrate HouseBuilder into Server Init

**Files:**
- Modify: `src/server/init.server.luau`

- [ ] **Step 1: Add HouseBuilder require and call**

Add after the existing `require` statements at the top of `src/server/init.server.luau`:

```luau
local HouseBuilder = require(script.buildings.HouseBuilder)
```

Add after `ZoneService.start()` and before `PlayerService.start()`:

```luau
HouseBuilder.build()
```

The full file should read:

```luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local store = require(ReplicatedStorage.Shared.store)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local PlayerService = require(script.player.PlayerService)
local ZoneService = require(script.zones.ZoneService)
local HouseBuilder = require(script.buildings.HouseBuilder)

local broadcaster = Reflex.createBroadcaster({
	producers = store:getProducers(),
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
HouseBuilder.build()
PlayerService.start()
```

- [ ] **Step 2: Commit**

```bash
git add src/server/init.server.luau
git commit -m "feat: integrate HouseBuilder into server startup"
```

---

## Task 3: Rebuild and Verify

- [ ] **Step 1: Rebuild the game file**

```bash
rojo build -o r-edmond.rbxlx
```

Expected: `Built project to r-edmond.rbxlx`

- [ ] **Step 2: Open in Studio and verify**

```bash
open r-edmond.rbxlx
```

Press F5 (Play). Verify:
- Character spawns at town square
- A gray two-story house is visible directly ahead (~30 studs north)
- House has 4 blue-tinted glass windows on the front face
- Dark door at ground level with a concrete step
- Flat dark roof slightly overhangs the walls

- [ ] **Step 3: Final commit**

```bash
git add -A
git commit -m "feat: town house — modern two-story landmark north of spawn"
```
