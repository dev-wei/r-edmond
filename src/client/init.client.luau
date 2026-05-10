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
local PlayerController = require(script.player.PlayerController)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local receiver = Reflex.createBroadcastReceiver({
	start = function()
		local hydrateRemote = Remotes.getEvent("ReflexHydrate")
		hydrateRemote:FireServer()
	end,
	dispatch = store.dispatch,
	hydrate = store.hydrate,
})

local dispatchRemote = Remotes.getEvent("ReflexDispatch")
dispatchRemote.OnClientEvent:Connect(function(actions: { any })
	receiver:dispatch(actions)
end)

receiver:start()

ZoneController.start()
PlayerController.start()

local root = ReactRoblox.createRoot(Instance.new("Folder"))
root:render(ReactRoblox.createPortal(
	React.createElement(App, {
		zoneController = ZoneController,
	}),
	playerGui
))
