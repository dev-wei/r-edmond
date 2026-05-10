--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local store = require(ReplicatedStorage.Shared.store)
local slices = require(ReplicatedStorage.Shared.store.slices)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local PlayerService = require(script.player.PlayerService)
local ZoneService = require(script.zones.ZoneService)
local HouseBuilder = require(script.buildings.HouseBuilder)
local MapBuilder = require(script.mapbuilder.MapBuilder)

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
HouseBuilder.build()
MapBuilder.build()
PlayerService.start()
