--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local playerSlice = require(script.playerSlice)
local zoneSlice = require(script.zoneSlice)

export type RootState = {
	players: typeof(playerSlice:getState()),
	zones: typeof(zoneSlice:getState()),
}

local store = Reflex.combineProducers({
	players = playerSlice,
	zones = zoneSlice,
})

return store
