--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local store = require(ReplicatedStorage.Shared.store)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)
local ZoneConfig = require(ReplicatedStorage.Shared.zones.ZoneConfig)

local ZoneService = {}

local DEBUG_TRANSPARENCY = 0.9
local DEBUG_COLOR = Color3.fromRGB(100, 200, 255)

local function createZoneParts()
	local zonesFolder = Instance.new("Folder")
	zonesFolder.Name = "Zones"
	zonesFolder.Parent = Workspace

	for zoneName, config in ZoneConfig do
		local part = Instance.new("Part")
		part.Name = zoneName
		part.Size = config.size
		part.Position = config.center
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Transparency = DEBUG_TRANSPARENCY
		part.Color = DEBUG_COLOR
		part.Material = Enum.Material.ForceField
		part.Parent = zonesFolder
	end
end

local function setupRemoteListeners()
	local enteredEvent = Remotes.getEvent(Remotes.Names.PlayerEnteredZone)
	local leftEvent = Remotes.getEvent(Remotes.Names.PlayerLeftZone)

	enteredEvent.OnServerEvent:Connect(function(player: Player, zoneName: string)
		if typeof(zoneName) ~= "string" then
			return
		end
		if not ZoneConfig[zoneName] then
			return
		end

		local userId = tostring(player.UserId)
		store.setPlayerZone(userId, zoneName)
		store.playerEnteredZone(userId, zoneName)
	end)

	leftEvent.OnServerEvent:Connect(function(player: Player, zoneName: string)
		if typeof(zoneName) ~= "string" then
			return
		end
		if not ZoneConfig[zoneName] then
			return
		end

		local userId = tostring(player.UserId)
		store.setPlayerZone(userId, nil)
		store.playerLeftZone(userId, zoneName)
	end)
end

function ZoneService.start()
	createZoneParts()
	setupRemoteListeners()
end

return ZoneService
