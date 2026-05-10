--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local Types = require(script.Parent.Parent.types.ZoneTypes)
local ZoneConfig = require(script.Parent.Parent.zones.ZoneConfig)

type ZoneRuntime = Types.ZoneRuntime

export type ZoneSliceState = {
	zones: { [string]: ZoneRuntime },
}

local function buildInitialZones(): { [string]: ZoneRuntime }
	local zones: { [string]: ZoneRuntime } = {}
	for zoneName, _ in ZoneConfig do
		zones[zoneName] = {
			playersInZone = {},
			isActive = true,
		}
	end
	return zones
end

local initialState: ZoneSliceState = {
	zones = buildInitialZones(),
}

local zoneSlice = Reflex.createProducer(initialState, {
	playerEnteredZone = function(
		state: ZoneSliceState,
		userId: string,
		zoneName: string
	): ZoneSliceState
		local zone = state.zones[zoneName]
		if not zone then
			return state
		end
		local newZones = table.clone(state.zones)
		local newPlayersInZone = table.clone(zone.playersInZone)
		table.insert(newPlayersInZone, userId)
		newZones[zoneName] = {
			playersInZone = newPlayersInZone,
			isActive = zone.isActive,
		}
		return { zones = newZones }
	end,

	playerLeftZone = function(
		state: ZoneSliceState,
		userId: string,
		zoneName: string
	): ZoneSliceState
		local zone = state.zones[zoneName]
		if not zone then
			return state
		end
		local newZones = table.clone(state.zones)
		local newPlayersInZone = {}
		for _, id in zone.playersInZone do
			if id ~= userId then
				table.insert(newPlayersInZone, id)
			end
		end
		newZones[zoneName] = {
			playersInZone = newPlayersInZone,
			isActive = zone.isActive,
		}
		return { zones = newZones }
	end,
})

return zoneSlice
