# Loading Screen Design

## Overview

Show a full-screen loading screen when a player joins. Hold the character from spawning until the client confirms the spawn-area chunks have streamed in. This eliminates the visual pop-in where players spawn into an empty world and watch buildings appear around them.

## Goals

- Player never sees an unrendered/empty world during initial load
- Loading completion is driven by the actual client-side rendering state (not a fixed delay)
- Per-player adaptive: fast clients spawn quickly, slow clients wait longer
- Resilient: server-side timeout still spawns players if client signal never arrives

## Non-Goals (v1)

- Loading screens for respawning (the existing `RequestSpawn` flow handles death/respawn)
- Per-zone loading screens for travel within the world
- Animated/cinematic intro sequences
- Cancel/skip button

## User Flow

1. Player joins server
2. Server initializes player data + Reflex state, but does NOT spawn character
3. Client mounts loading screen IMMEDIATELY (full-screen `ScreenGui`)
4. Reflex receiver hydrates, ZoneController starts
5. Server-side chunks stream to client (Roblox StreamingEnabled handles network)
6. LoadingCoordinator polls `Workspace:GetPartBoundsInBox` near spawn every 0.25s
7. When part count exceeds threshold (or 15s timeout), client fires `PlayerReady` remote
8. Server receives `PlayerReady` → calls `player:LoadCharacter()`
9. Client observes `LocalPlayer.CharacterAdded` → fades out loading screen
10. Player spawns into fully-rendered world

## Architecture

### Loading Screen UI

**File:** `src/client/ui/components/LoadingScreen.luau`

A React component rendering a full-screen overlay with the layout from option C of the brainstorm:

- **Background:** `ImageLabel` filling the screen with `loading-screen.png` asset
- **Top-left block:** "R-EDMOND" title (32px bold) and "DOWNTOWN REDMOND, WA" subtitle (12px gold), text-shadowed for legibility on bright image areas
- **Bottom strip:** "LOADING — STREAMING NEARBY BUILDINGS" status label (11px) above a thin (3px) progress bar; gold fill on dark transparent track

**Props:**

```luau
type Props = {
	progress: number,    -- 0..1, drives the progress bar fill
	statusText: string,  -- shown above the progress bar
	visible: boolean,    -- false triggers fade-out animation
}
```

**Visibility:** When `visible` becomes false, the component animates `BackgroundTransparency` and child `ImageTransparency`/`TextTransparency` to 1.0 over 0.5 seconds, then renders `nil`. Implemented with `React.useEffect` + `TweenService` on a `BindableValue`-driven approach OR via `useState`-controlled transparency values.

**Asset constant:**

```luau
local LOADING_IMAGE_ID = "rbxassetid://0" -- Replace with real ID after upload
```

The image must be uploaded manually via Studio Asset Manager (Roblox does not allow Rojo to sync raw image bytes). After upload, the ID is pasted into this constant.

### Loading Coordinator

**File:** `src/client/loading/LoadingCoordinator.luau`

Owns the lifecycle of the loading screen. Polls Workspace to detect when nearby parts have streamed in.

**State:**

```luau
local state = {
	progress: number,         -- 0..1
	statusText: string,
	visible: boolean,
	root: ReactRoblox.Root?,  -- separate React root for the loading screen
}
```

**Constants:**

```luau
local PARTS_LOADED_THRESHOLD = 50
local POLL_INTERVAL = 0.25
local CLIENT_TIMEOUT = 15
local BOX_SIZE = Vector3.new(600, 100, 600)
```

**Status text states:**

| Phase | Text |
|---|---|
| First 0.5s | "Loading the city..." |
| Polling, parts < 80% threshold | "Streaming nearby buildings..." |
| Parts ≥ 80% threshold | "Almost ready..." |

**API:**

```luau
LoadingCoordinator.start()  -- Mount loading screen, begin polling
```

**Behavior:**

1. Mount LoadingScreen to its own ReactRoblox root in PlayerGui
2. Start polling loop (uses `task.spawn` + `task.wait(POLL_INTERVAL)`)
3. Each poll:
   - Compute spawn position from `WorldAnchor.spawnChunk`: center of chunk in studs
   - Call `Workspace:GetPartBoundsInBox(CFrame.new(center), BOX_SIZE)` and count results
   - Update progress = `min(count / PARTS_LOADED_THRESHOLD, 1.0)`
   - Update status text per phase rules above
4. When progress reaches 1.0 OR elapsed time ≥ CLIENT_TIMEOUT:
   - Fire `Remotes.PlayerReady` to server
   - Stop polling
5. Listen for `Players.LocalPlayer.CharacterAdded`:
   - Set `state.visible = false`
   - After 0.5s fade animation completes, unmount the React root

### Network Remotes

**File:** `src/shared/network/remotes.luau` (modified)

Add one new entry to `RemoteNames`:

```luau
PlayerReady = "PlayerReady",
```

### Server Integration

**File:** `src/server/player/PlayerService.luau` (modified)

Current `onPlayerAdded`:
1. Load data via `PlayerData.loadAsync(player)`
2. Initialize Reflex store with player state
3. Call `player:LoadCharacter()` ← REMOVE THIS

New `onPlayerAdded`:
1. Load data + initialize store (unchanged)
2. Set `pendingSpawn[player.UserId] = true`
3. Schedule `task.delay(SERVER_TIMEOUT, function() spawnIfPending(player) end)` for safety

New listener:
```luau
local readyEvent = Remotes.getEvent(Remotes.Names.PlayerReady)
readyEvent.OnServerEvent:Connect(function(player)
    spawnIfPending(player)
end)
```

`spawnIfPending(player)` helper:
- Check `pendingSpawn[player.UserId]` is true; if not, no-op (already spawned)
- Set to false
- Call `player:LoadCharacter()`

`onPlayerRemoving`: clear `pendingSpawn[player.UserId]`

**Server constant:**
```luau
local SERVER_TIMEOUT = 20  -- seconds before fallback-spawning
```

**Existing `RequestSpawn` remote handler is unchanged** — it stays for post-death respawn flow.

### Client Boot Order

**File:** `src/client/init.client.luau` (modified)

Current sequence:
1. Reflex receiver setup
2. ZoneController.start()
3. PlayerController.start()
4. Mount React App

New sequence:
1. **LoadingCoordinator.start()** ← FIRST, mounts loading screen immediately
2. Reflex receiver setup
3. ZoneController.start()
4. Mount main React App (zone notifications etc.)
5. PlayerController call REMOVED

### File: PlayerController removal

`src/client/player/PlayerController.luau` is **deleted**. Its only job was to fire `RequestSpawn` if no character existed at boot — that's now handled by the server-controlled spawn flow via `PlayerReady`.

## File Structure

```
src/client/
├── init.client.luau            # MODIFIED
├── loading/
│   └── LoadingCoordinator.luau # NEW
├── player/
│   └── PlayerController.luau   # DELETED
└── ui/components/
    └── LoadingScreen.luau      # NEW

src/server/player/
└── PlayerService.luau          # MODIFIED

src/shared/network/
└── remotes.luau                # MODIFIED

assets/
└── loading-screen.png          # already in repo
```

## Asset Workflow

The hero image (`assets/loading-screen.png`) cannot be auto-synced by Rojo. The flow is:

1. Open Studio with the game file
2. View → Asset Manager → Images → Add Images → select `assets/loading-screen.png`
3. Roblox uploads and assigns an asset ID (visible in the Asset Manager)
4. Right-click the asset → Copy Asset ID — paste into `LoadingScreen.luau` `LOADING_IMAGE_ID` constant
5. Commit the constant change

If the asset ID is `rbxassetid://0` (default placeholder), the loading screen renders with no background image — still functional but plain.

## Testing

- **Cold start:** Press Play in Studio → loading screen appears within first frame, character not visible, progress bar advances as parts replicate, screen fades when ready
- **Slow client simulation:** Studio's "Network Conditioner" plugin can throttle replication to verify the screen waits longer
- **Server timeout:** Disconnect client mid-load (close Studio play tab); confirm server-side `task.delay` still completes without errors
- **Respawn:** After spawning, reset character (Players → use a kill Part); verify the existing respawn flow still works (no loading screen on death)

## Design Decisions

1. **Client-driven readiness over fixed delay** — adapts to network speed; honors the actual condition we care about (rendering)
2. **`GetPartBoundsInBox` over `ContentProvider:PreloadAsync`** — Preload is for assets you specify upfront; we want to wait for the actual streamed Workspace state
3. **Threshold-based, not "all parts loaded"** — there's no precise definition of "done streaming"; threshold gets us "enough to look populated"
4. **Server-side timeout fallback** — guards against client errors / network failure that would otherwise leave the player stuck
5. **Separate ReactRoblox root for loading screen** — independent unmount; doesn't interfere with main App lifecycle
6. **Delete PlayerController** — its responsibility is gone; keeping it would be dead code (the harness rules: don't add backwards-compat shims)
7. **Hero image manually uploaded** — Roblox enforces this; the README in `assets/` documents the workflow
