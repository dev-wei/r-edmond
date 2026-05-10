# Loading Screen Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Show a full-screen loading screen on join and hold the player's character from spawning until the spawn-area chunks have streamed in on the client.

**Architecture:** Server stops auto-spawning on join; instead it waits for a `PlayerReady` remote (with a 20s fallback). Client mounts a LoadingScreen React component immediately at boot. A LoadingCoordinator polls `Workspace:GetPartBoundsInBox` near spawn, fires `PlayerReady` once enough Parts are present (or after 15s), then fades the screen out when the character spawns.

**Tech Stack:** Luau strict mode, react-lua + react-roblox, Roblox Workspace spatial query, RemoteEvents

---

## File Structure

```
src/client/
├── init.client.luau            # MODIFIED — mount LoadingCoordinator first; remove PlayerController call
├── loading/
│   └── LoadingCoordinator.luau # NEW — owns loading screen lifecycle
├── player/
│   └── PlayerController.luau   # DELETED — server-driven spawning replaces it
└── ui/components/
    └── LoadingScreen.luau      # NEW — React component for the overlay UI

src/server/player/
└── PlayerService.luau          # MODIFIED — wait for PlayerReady before LoadCharacter

src/shared/network/
└── remotes.luau                # MODIFIED — add PlayerReady to RemoteNames
```

---

## Task 1: Add PlayerReady Remote

**Files:**
- Modify: `src/shared/network/remotes.luau`

- [ ] **Step 1: Add `PlayerReady` to the `RemoteNames` table**

In `src/shared/network/remotes.luau`, locate this block:

```luau
local RemoteNames = {
	PlayerEnteredZone = "PlayerEnteredZone",
	PlayerLeftZone = "PlayerLeftZone",
	RequestSpawn = "RequestSpawn",
}
```

Replace it with:

```luau
local RemoteNames = {
	PlayerEnteredZone = "PlayerEnteredZone",
	PlayerLeftZone = "PlayerLeftZone",
	RequestSpawn = "RequestSpawn",
	PlayerReady = "PlayerReady",
}
```

- [ ] **Step 2: Format and lint**

```bash
stylua src/shared/network/remotes.luau && selene src/shared/network/remotes.luau
```

Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add src/shared/network/remotes.luau
git commit -m "feat: add PlayerReady remote for client-driven spawn flow"
```

---

## Task 2: Update Server PlayerService — Defer Spawn Until Ready

**Files:**
- Modify: `src/server/player/PlayerService.luau`

- [ ] **Step 1: Replace the file with the new spawn-on-ready flow**

Overwrite `src/server/player/PlayerService.luau` with:

```luau
--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local store = require(ReplicatedStorage.Shared.store)
local PlayerData = require(ReplicatedStorage.Shared.data.PlayerData)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local SERVER_TIMEOUT = 20 -- seconds before fallback-spawning if no PlayerReady

local PlayerService = {}

local pendingSpawn: { [number]: boolean } = {}

local function spawnIfPending(player: Player)
	if not pendingSpawn[player.UserId] then
		return
	end
	pendingSpawn[player.UserId] = nil
	if player.Parent == nil then
		return
	end
	player:LoadCharacter()
end

local function onPlayerAdded(player: Player)
	local userId = tostring(player.UserId)

	local success, err = pcall(function()
		local data = PlayerData.loadAsync(player)
		store.addPlayer(userId, {
			displayName = player.DisplayName,
			coins = data.coins,
			inventory = data.inventory,
			currentZone = nil,
		})
	end)

	if not success then
		warn("[PlayerService] Failed to initialize player data: " .. tostring(err))
	end

	pendingSpawn[player.UserId] = true

	task.delay(SERVER_TIMEOUT, function()
		spawnIfPending(player)
	end)
end

local function onPlayerRemoving(player: Player)
	local userId = tostring(player.UserId)
	local state = store:getState()
	local playerState = state.players.players[userId]

	if playerState then
		PlayerData.saveAsync(player, {
			coins = playerState.coins,
			inventory = playerState.inventory,
			visitedZones = {},
			firstJoinTimestamp = 0,
		})
	end

	store.removePlayer(userId)
	PlayerData.removePlayer(player)
	pendingSpawn[player.UserId] = nil
end

function PlayerService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	local readyEvent = Remotes.getEvent(Remotes.Names.PlayerReady)
	readyEvent.OnServerEvent:Connect(function(player: Player)
		spawnIfPending(player)
	end)

	local requestSpawn = Remotes.getEvent(Remotes.Names.RequestSpawn)
	requestSpawn.OnServerEvent:Connect(function(player: Player)
		if player.Character == nil then
			player:LoadCharacter()
		end
	end)
end

return PlayerService
```

- [ ] **Step 2: Format and lint**

```bash
stylua src/server/player/PlayerService.luau && selene src/server/player/PlayerService.luau
```

Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add src/server/player/PlayerService.luau
git commit -m "feat: defer character spawn until client signals PlayerReady"
```

---

## Task 3: Create LoadingScreen React Component

**Files:**
- Create: `src/client/ui/components/LoadingScreen.luau`

- [ ] **Step 1: Create the file**

```luau
--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

-- Replace this with the real asset ID after uploading assets/loading-screen.png
-- via Studio Asset Manager. Until then, the loading screen renders a black
-- background with no hero image (still functional).
local LOADING_IMAGE_ID = "rbxassetid://0"

local FADE_DURATION = 0.5

type Props = {
	progress: number,
	statusText: string,
	visible: boolean,
}

local function LoadingScreen(props: Props)
	local transparency, setTransparency = React.useState(0)

	React.useEffect(function()
		local target = if props.visible then 0 else 1
		local startValue = transparency
		local startTime = os.clock()
		local cancelled = false

		local connection
		connection = game:GetService("RunService").Heartbeat:Connect(function()
			if cancelled then
				return
			end
			local elapsed = os.clock() - startTime
			local t = math.clamp(elapsed / FADE_DURATION, 0, 1)
			local value = startValue + (target - startValue) * t
			setTransparency(value)
			if t >= 1 then
				connection:Disconnect()
			end
		end)

		return function()
			cancelled = true
			if connection then
				connection:Disconnect()
			end
		end
	end, { props.visible } :: { any })

	if transparency >= 1 then
		return nil
	end

	local progressFill = math.clamp(props.progress, 0, 1)

	return React.createElement("ScreenGui", {
		Name = "LoadingScreen",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 100,
	}, {
		Background = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = transparency,
			BorderSizePixel = 0,
		}, {
			HeroImage = React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = LOADING_IMAGE_ID,
				ScaleType = Enum.ScaleType.Crop,
				ImageTransparency = transparency,
			}),

			TitleBlock = React.createElement("Frame", {
				Position = UDim2.new(0, 24, 0, 24),
				Size = UDim2.new(0, 400, 0, 60),
				BackgroundTransparency = 1,
			}, {
				Title = React.createElement("TextLabel", {
					Size = UDim2.new(1, 0, 0, 36),
					BackgroundTransparency = 1,
					Text = "R-EDMOND",
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 32,
					Font = Enum.Font.GothamBold,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 2,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
				Subtitle = React.createElement("TextLabel", {
					Position = UDim2.new(0, 0, 0, 38),
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					Text = "DOWNTOWN REDMOND, WA",
					TextColor3 = Color3.fromRGB(255, 215, 0),
					TextSize = 12,
					Font = Enum.Font.Gotham,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 1,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
			}),

			BottomStrip = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 24, 1, -24),
				Size = UDim2.new(1, -48, 0, 30),
				BackgroundTransparency = 1,
			}, {
				StatusLabel = React.createElement("TextLabel", {
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					Text = string.upper(props.statusText),
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 11,
					Font = Enum.Font.Gotham,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 1,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
				ProgressTrack = React.createElement("Frame", {
					Position = UDim2.new(0, 0, 0, 22),
					Size = UDim2.new(1, 0, 0, 3),
					BackgroundColor3 = Color3.fromRGB(0, 0, 0),
					BackgroundTransparency = math.min(transparency + 0.4, 1),
					BorderSizePixel = 0,
				}, {
					Fill = React.createElement("Frame", {
						Size = UDim2.new(progressFill, 0, 1, 0),
						BackgroundColor3 = Color3.fromRGB(255, 215, 0),
						BackgroundTransparency = transparency,
						BorderSizePixel = 0,
					}),
				}),
			}),
		}),
	})
end

return LoadingScreen
```

- [ ] **Step 2: Format and lint**

```bash
stylua src/client/ui/components/LoadingScreen.luau && selene src/client/ui/components/LoadingScreen.luau
```

Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add src/client/ui/components/LoadingScreen.luau
git commit -m "feat: add LoadingScreen React component"
```

---

## Task 4: Create LoadingCoordinator Module

**Files:**
- Create: `src/client/loading/LoadingCoordinator.luau`

- [ ] **Step 1: Create the file**

```luau
--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local Remotes = require(ReplicatedStorage.Shared.network.remotes)
local WorldAnchor = require(ReplicatedStorage.Shared.mapdata.WorldAnchor)

local LoadingScreen = require(script.Parent.Parent.ui.components.LoadingScreen)

local PARTS_LOADED_THRESHOLD = 50
local POLL_INTERVAL = 0.25
local CLIENT_TIMEOUT = 15
local FADE_HOLD = 0.6 -- wait this long after visible=false before unmounting
local BOX_SIZE = Vector3.new(600, 100, 600)

local LoadingCoordinator = {}

local function getSpawnCenter(): Vector3
	local cx = WorldAnchor.spawnChunk.cx
	local cz = WorldAnchor.spawnChunk.cz
	local size = WorldAnchor.chunkSize
	return Vector3.new(cx * size + size / 2, 50, cz * size + size / 2)
end

local function statusForProgress(progress: number, elapsed: number): string
	if elapsed < 0.5 then
		return "Loading the city..."
	end
	if progress >= 0.8 then
		return "Almost ready..."
	end
	return "Streaming nearby buildings..."
end

function LoadingCoordinator.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local container = Instance.new("Folder")
	container.Name = "LoadingScreenRoot"
	container.Parent = playerGui

	local root = ReactRoblox.createRoot(container)

	local progress = 0
	local statusText = "Loading the city..."
	local visible = true

	local function render()
		root:render(
			ReactRoblox.createPortal(
				React.createElement(LoadingScreen, {
					progress = progress,
					statusText = statusText,
					visible = visible,
				}),
				playerGui
			)
		)
	end

	render()

	local startTime = os.clock()
	local readyFired = false

	local function fireReadyOnce()
		if readyFired then
			return
		end
		readyFired = true
		local readyRemote = Remotes.getEvent(Remotes.Names.PlayerReady)
		readyRemote:FireServer()
	end

	-- Polling loop
	task.spawn(function()
		while not readyFired do
			local center = getSpawnCenter()
			local cframe = CFrame.new(center)
			local parts = Workspace:GetPartBoundsInBox(cframe, BOX_SIZE)
			local count = #parts
			progress = math.min(count / PARTS_LOADED_THRESHOLD, 1)

			local elapsed = os.clock() - startTime
			statusText = statusForProgress(progress, elapsed)

			render()

			if progress >= 1 or elapsed >= CLIENT_TIMEOUT then
				fireReadyOnce()
				break
			end

			task.wait(POLL_INTERVAL)
		end
	end)

	-- Hide loading screen when character spawns
	local function onCharacterAdded(_character: Model)
		visible = false
		render()
		task.delay(FADE_HOLD, function()
			root:unmount()
			container:Destroy()
		end)
	end

	if player.Character then
		onCharacterAdded(player.Character)
	end
	player.CharacterAdded:Connect(onCharacterAdded)
end

return LoadingCoordinator
```

- [ ] **Step 2: Format and lint**

```bash
stylua src/client/loading/LoadingCoordinator.luau && selene src/client/loading/LoadingCoordinator.luau
```

Expected: no errors.

- [ ] **Step 3: Commit**

```bash
git add src/client/loading/LoadingCoordinator.luau
git commit -m "feat: add LoadingCoordinator with part-bounds polling"
```

---

## Task 5: Update Client Init — Mount LoadingCoordinator First, Drop PlayerController

**Files:**
- Modify: `src/client/init.client.luau`
- Delete: `src/client/player/PlayerController.luau`

- [ ] **Step 1: Replace `src/client/init.client.luau`**

Overwrite with:

```luau
--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local store = require(ReplicatedStorage.Shared.store)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local App = require(script.ui.App)
local ZoneController = require(script.zones.ZoneController)
local LoadingCoordinator = require(script.loading.LoadingCoordinator)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Loading screen mounts FIRST so the player never sees an unrendered world.
LoadingCoordinator.start()

local receiver = Reflex.createBroadcastReceiver({
	start = function()
		local hydrateRemote = Remotes.getEvent("ReflexHydrate")
		hydrateRemote:FireServer()
	end,
})

local dispatchRemote = Remotes.getEvent("ReflexDispatch")
dispatchRemote.OnClientEvent:Connect(function(actions: { any })
	receiver:dispatch(actions)
end)

store:applyMiddleware(receiver.middleware)

ZoneController.start()

local root = ReactRoblox.createRoot(Instance.new("Folder"))
root:render(
	ReactRoblox.createPortal(
		React.createElement(App, {
			zoneController = ZoneController,
		}),
		playerGui
	)
)
```

- [ ] **Step 2: Delete the obsolete PlayerController file**

```bash
rm src/client/player/PlayerController.luau
```

If `src/client/player/` becomes empty, also remove the directory:

```bash
rmdir src/client/player 2>/dev/null || true
```

- [ ] **Step 3: Format and lint everything**

```bash
stylua src/ && selene src/
```

Expected: no errors.

- [ ] **Step 4: Build to verify nothing is broken**

```bash
rojo build -o r-edmond.rbxlx
```

Expected: `Built project to r-edmond.rbxlx`

- [ ] **Step 5: Commit**

```bash
git add -A
git commit -m "feat: mount LoadingCoordinator at boot; remove PlayerController"
```

---

## Task 6: Verify in Studio

- [ ] **Step 1: Open game in Studio**

If `rojo serve` is running, just press Play. Otherwise:

```bash
open r-edmond.rbxlx
```

- [ ] **Step 2: Verify loading screen behavior**

Press F5 (Play). Verify:
- Black background loading screen appears immediately on Play
- Title "R-EDMOND" visible top-left, gold "DOWNTOWN REDMOND, WA" subtitle below
- Bottom progress bar advances as the world streams in
- Status text changes from "Loading the city..." → "Streaming nearby buildings..." → "Almost ready..."
- Character does NOT spawn while loading screen is visible
- Loading screen fades out after the character spawns into the populated world
- Output window shows no errors

- [ ] **Step 3: Verify server timeout fallback**

In Studio's Server view (Test → Server), edit `LoadingCoordinator.luau` temporarily to never call `fireReadyOnce()` (comment it out), then re-test. After ~20 seconds the server should still spawn the character (server-side fallback). Restore the file before committing.

This step is exploratory — you don't need to commit anything for it. Just confirm the fallback works, then revert.

- [ ] **Step 4: Final commit (no-op if nothing changed)**

```bash
git status
```

If everything is already committed from prior tasks, no action needed. Otherwise commit any remaining changes.

---

## Asset Upload (Manual, After Implementation)

After Task 6 passes with the placeholder image, upload the real hero:

1. In Studio: View → Asset Manager → Images → Add Images → select `assets/loading-screen.png`
2. Wait for upload, then right-click the new entry → Copy Asset ID
3. In `src/client/ui/components/LoadingScreen.luau`, replace `LOADING_IMAGE_ID = "rbxassetid://0"` with the copied ID
4. Format, build, verify the image now appears behind the loading screen, commit:

```bash
stylua src/client/ui/components/LoadingScreen.luau
rojo build -o r-edmond.rbxlx
git add src/client/ui/components/LoadingScreen.luau
git commit -m "feat: wire up loading screen hero image asset ID"
```
