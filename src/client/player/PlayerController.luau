--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local PlayerController = {}

function PlayerController.start()
	local player = Players.LocalPlayer

	if not player.Character then
		local requestSpawn = Remotes.getEvent(Remotes.Names.RequestSpawn)
		requestSpawn:FireServer()
	end
end

return PlayerController
