# r-edmond: Project Skeleton Design

## Overview

A Roblox adventure/exploration game set in a small town. Players share a server instance and explore named zones. This document defines the project skeleton — code architecture, toolchain, and foundational systems — without committing to a specific gameplay loop.

## Tech Stack

| Category | Choice | Version |
|----------|--------|---------|
| File Sync | Rojo | 7.6.1 |
| UI Framework | react-lua (`jsdotlua/react@17.x`) | React 17 port with hooks |
| React Renderer | react-roblox (`jsdotlua/react-roblox@17.x`) | Roblox-specific React renderer |
| State Management | Reflex (`littensy/reflex@4.x`) | Producer/action model with built-in replication |
| Async | Promise (`evaera/promise@4.x`) | Async utilities |
| Package Manager | Wally | 0.3.2 |
| Toolchain Manager | Rokit | Latest |
| Linter | Selene | Latest |
| Formatter | StyLua | Latest (tabs, 100 col width, double quotes) |
| Code Transforms | darklua | Latest (optional, for production builds) |
| Language | Luau with `--!strict` | Native type checking |

No service/controller framework (Knit is archived). Communication uses Reflex replication + shared remote definitions.

## Project Structure

```
r-edmond/
├── default.project.json
├── rokit.toml
├── wally.toml
├── selene.toml
├── stylua.toml
├── .gitignore
├── CLAUDE.md
├── Packages/                      # Wally-installed (gitignored)
├── src/
│   ├── server/
│   │   ├── init.server.luau       # Server entry point
│   │   ├── player/
│   │   │   └── PlayerService.luau # Join/leave lifecycle, data stub
│   │   └── zones/
│   │       └── ZoneService.luau   # Server-side zone management
│   ├── client/
│   │   ├── init.client.luau       # Client entry point
│   │   ├── ui/
│   │   │   ├── App.luau           # Root React component
│   │   │   └── components/        # Reusable UI components
│   │   ├── player/
│   │   │   └── PlayerController.luau
│   │   └── zones/
│   │       └── ZoneController.luau
│   └── shared/
│       ├── types/
│       │   ├── PlayerTypes.luau
│       │   └── ZoneTypes.luau
│       ├── store/
│       │   ├── init.luau          # Reflex store setup
│       │   ├── playerSlice.luau   # Player state producer
│       │   └── zoneSlice.luau     # Zone state producer
│       ├── data/
│       │   └── PlayerData.luau    # Persistence interface (stubbed)
│       ├── zones/
│       │   └── ZoneConfig.luau    # Zone definitions
│       └── network/
│           └── remotes.luau       # Shared remote event declarations
```

### Rojo Mapping

| Directory | Roblox Location |
|-----------|----------------|
| `src/server/` | ServerScriptService |
| `src/client/` | StarterPlayerScripts |
| `src/shared/` | ReplicatedStorage.Shared |

## State Management (Reflex)

### Store Architecture

The store is defined in `src/shared/store/` and composed of domain slices.

**Player slice state:**

```luau
type PlayerState = {
	players: { [string]: PlayerData },
}

type PlayerData = {
	displayName: string,
	coins: number,
	inventory: { string },
	currentZone: string?,
}
```

**Zone slice state:**

```luau
type ZoneState = {
	zones: { [string]: ZoneRuntime },
}

type ZoneRuntime = {
	playersInZone: { string },
	isActive: boolean,
}
```

### Replication

- Server creates the store and calls `createBroadcaster` to push state to clients
- Client creates the store and calls `createBroadcastReceiver` to hydrate from server
- No manual RemoteEvent middleware required

### Client → Server Actions

For player-initiated actions (not state reads), the client fires a remote defined in `shared/network/remotes.luau`. The server validates the request and dispatches to the store.

## Zone System

### Zone Definitions (`shared/zones/ZoneConfig.luau`)

Four placeholder zones defined as spatial data:

| Zone ID | Display Name | Position | Size | Description |
|---------|-------------|----------|------|-------------|
| townSquare | Town Square | (0, 0, 0) | 100×50×100 | The heart of town. A fountain sits in the center. |
| park | Riverside Park | (150, 0, 0) | 80×50×120 | A quiet park along the river. |
| shopStreet | Shop Street | (-100, 0, 50) | 40×50×150 | A row of storefronts with colorful awnings. |
| residential | Elm Lane | (0, 0, -120) | 120×50×80 | Quiet houses with white picket fences. |

### Server Side (`ZoneService.luau`)

- On startup: creates transparent Part regions in Workspace for each zone (optional debug visualization)
- Reacts to store changes when players enter/leave zones

### Client Side (`ZoneController.luau`)

- Polls or raycasts to determine which zone the local player is in
- Dispatches zone-enter/zone-leave actions to the store via remotes
- Triggers UI notification on zone change

### UI

- `ZoneNotification` component: displays zone name and description briefly when entering a new zone (title card style)

## Player Data Layer (Stubbed)

### Save Data Shape

```luau
type PlayerSaveData = {
	coins: number,
	inventory: { string },
	visitedZones: { string },
	firstJoinTimestamp: number,
}
```

### Default Data

```luau
defaultData: PlayerSaveData = {
	coins = 0,
	inventory = {},
	visitedZones = {},
	firstJoinTimestamp = 0,
}
```

### Stub Implementation

An in-memory dictionary keyed by UserId exposing:
- `:loadAsync(player) -> PlayerSaveData`
- `:saveAsync(player, data) -> ()`
- `:getDefault() -> PlayerSaveData`

To add real persistence later, swap the implementation for DataStore2 or ProfileService. No consumer code changes required.

### Player Lifecycle (`PlayerService.luau`)

**On join:**
1. Load data via stub interface
2. Initialize Reflex store with player state
3. Spawn character at town square

**On leave:**
1. Save data via stub interface
2. Remove player from store
3. Clean up zone tracking

## Client Boot Sequence

`src/client/init.client.luau`:
1. Wait for player to load
2. Start Reflex broadcast receiver (hydrate state from server)
3. Mount React UI tree to PlayerGui
4. Start ZoneController (begin position detection)

### React Component Tree

```
App
├── ZoneNotification
└── HUD (placeholder)
```

## Toolchain Configuration

### `rokit.toml`

```toml
[tools]
rojo = "rojo-rbx/rojo@7.6.1"
wally = "UpliftGames/wally@0.3.2"
stylua = "JohnnyMorganz/StyLua@2.0.1"
selene = "Kampfkarren/selene@0.27.1"
darklua = "seaofvoices/darklua@0.14.0"
```

### `stylua.toml`

```toml
column_width = 100
indent_type = "Tabs"
indent_width = 4
quote_style = "AutoPreferDouble"
call_parentheses = "Always"
```

### `selene.toml`

```toml
std = "roblox"
```

### `.gitignore`

```
Packages/
*.rbxlx
*.rbxl
sourcemap.json
node_modules/
```

`wally.lock` is committed for reproducible installs.

## Build & Run Commands

```bash
# First-time setup
rokit install
wally install

# Build game file and open in Studio
rojo build -o r-edmond.rbxlx && open r-edmond.rbxlx

# Live sync (with Rojo plugin in Studio)
rojo serve

# Format all source
stylua src/

# Lint all source
selene src/
```

## Design Decisions

1. **No Knit** — Archived framework. Reflex + remotes covers the same ground with less abstraction.
2. **Reflex over Rodux** — Built-in replication eliminates manual network middleware. Producer pattern is more ergonomic than reducers.
3. **react-lua over Roact** — Hooks enable composable logic without class component boilerplate. Active maintenance.
4. **Luau strict mode** — Type errors caught at edit-time. All new files use `--!strict`.
5. **Stubbed persistence** — Interface-first design. No DataStore dependency until gameplay loop is defined.
6. **Tabs** — Roblox community convention. StyLua default.
7. **Domain-layered structure** — Each domain (player, zones) has server/client/shared presence. Scales without fighting Rojo conventions.
