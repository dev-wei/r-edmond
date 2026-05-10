# CLAUDE.md

This file provides guidance to Claude Code when working with code in this repository.

## Project Overview

r-edmond is a Roblox adventure/exploration game set in a small town. Players share a server instance and explore named zones. The project uses a modern 2025 Roblox stack with file-sync via Rojo.

## Build & Run

```bash
# First-time setup (install Rokit-managed tools)
rokit install

# Install Wally packages (required after fresh clone)
wally install

# Build the game file and open in Roblox Studio
rojo build -o r-edmond.rbxlx && open r-edmond.rbxlx

# Live sync (run with Rojo plugin active in Studio)
rojo serve

# Format all source files
stylua src/

# Lint all source files
selene src/
```

**Toolchain (managed via rokit.toml):** Rojo 7.6.1, Wally 0.3.2, StyLua, Selene, darklua

## Architecture

### Tech Stack

- **UI:** react-lua (React 17 port with hooks)
- **State:** Reflex (producer/action model with built-in server→client replication)
- **Language:** Luau with `--!strict` on all files
- **Sync:** Rojo 7.6.1
- **Packages:** Wally

### Source Layout (maps to Rojo project in default.project.json)

| Directory | Roblox Location | Purpose |
|-----------|----------------|---------|
| `src/server/` | ServerScriptService | Server scripts, services |
| `src/client/` | StarterPlayerScripts | Client scripts, UI, controllers |
| `src/shared/` | ReplicatedStorage.Shared | Shared types, store, config, utilities |

### Key Systems

- **Reflex Store** (`src/shared/store/`) — Centralized state with player and zone slices. Server broadcasts state to clients automatically.
- **Zone System** (`src/shared/zones/ZoneConfig.luau`) — Spatial zone definitions. Client detects position, server validates and updates store.
- **Player Data** (`src/shared/data/PlayerData.luau`) — Stubbed persistence interface (in-memory). Swap for DataStore2/ProfileService when ready.
- **Network** (`src/shared/network/remotes.luau`) — Shared remote event declarations for client→server actions.

### Client-Server Communication

- **State reads:** Client subscribes to Reflex store (automatic replication)
- **Player actions:** Client fires remotes, server validates and dispatches to store
- **No service framework:** Knit is not used. Direct module patterns with explicit start() calls.

### Domain Organization

Each domain (player, zones) has code in server/, client/, and shared/ as needed:
- `server/player/` + `client/player/` + `shared/types/PlayerTypes.luau`
- `server/zones/` + `client/zones/` + `shared/zones/`

## Code Style

- Luau with `--!strict` on every file
- StyLua formatting: tabs, 100 column width, double quotes
- Selene linting: `std = "roblox"`
- `.luau` file extension (not `.lua`)

## Dependencies

Managed by Wally. Run `wally install` to populate `Packages/`.

**Wally packages** (in `wally.toml`):
- jsdotlua/react (React 17)
- jsdotlua/react-roblox (Roblox renderer)
- littensy/reflex (State management)
- evaera/promise (Async)
