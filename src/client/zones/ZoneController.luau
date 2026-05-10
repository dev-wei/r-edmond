--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ZoneConfig = require(ReplicatedStorage.Shared.zones.ZoneConfig)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local ZoneController = {}

local currentZone: string? = nil
local onZoneChanged: ((newZone: string?, oldZone: string?) -> ())? = nil

local function getPlayerPosition(): Vector3?
	local player = Players.LocalPlayer
	local character = player.Character
	if not character then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return nil
	end
	return rootPart.Position
end

local function isInsideZone(position: Vector3, center: Vector3, size: Vector3): boolean
	local halfSize = size / 2
	local min = center - halfSize
	local max = center + halfSize
	return position.X >= min.X
		and position.X <= max.X
		and position.Y >= min.Y
		and position.Y <= max.Y
		and position.Z >= min.Z
		and position.Z <= max.Z
end

local function detectZone(position: Vector3): string?
	for zoneName, config in ZoneConfig do
		if isInsideZone(position, config.center, config.size) then
			return zoneName
		end
	end
	return nil
end

function ZoneController.setOnZoneChanged(callback: (newZone: string?, oldZone: string?) -> ())
	onZoneChanged = callback
end

function ZoneController.getCurrentZone(): string?
	return currentZone
end

function ZoneController.start()
	local enteredEvent = Remotes.getEvent(Remotes.Names.PlayerEnteredZone)
	local leftEvent = Remotes.getEvent(Remotes.Names.PlayerLeftZone)

	RunService.Heartbeat:Connect(function()
		local position = getPlayerPosition()
		if not position then
			return
		end

		local detectedZone = detectZone(position)

		if detectedZone ~= currentZone then
			local oldZone = currentZone
			currentZone = detectedZone

			if oldZone then
				leftEvent:FireServer(oldZone)
			end
			if detectedZone then
				enteredEvent:FireServer(detectedZone)
			end

			if onZoneChanged then
				onZoneChanged(detectedZone, oldZone)
			end
		end
	end)
end

return ZoneController
