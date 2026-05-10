--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local store = require(ReplicatedStorage.Shared.store)
local PlayerData = require(ReplicatedStorage.Shared.data.PlayerData)
local Remotes = require(ReplicatedStorage.Shared.network.remotes)

local PlayerService = {}

local function onPlayerAdded(player: Player)
	local userId = tostring(player.UserId)

	local success, err = pcall(function()
		local data = PlayerData.loadAsync(player)
		store.addPlayer(userId, {
			displayName = player.DisplayName,
			coins = data.coins,
			inventory = data.inventory,
			currentZone = nil,
		})
	end)

	if not success then
		warn("[PlayerService] Failed to initialize player data: " .. tostring(err))
	end

	player:LoadCharacter()
end

local function onPlayerRemoving(player: Player)
	local userId = tostring(player.UserId)
	local state = store:getState()
	local playerState = state.players.players[userId]

	if playerState then
		PlayerData.saveAsync(player, {
			coins = playerState.coins,
			inventory = playerState.inventory,
			visitedZones = {},
			firstJoinTimestamp = 0,
		})
	end

	store.removePlayer(userId)
	PlayerData.removePlayer(player)
end

function PlayerService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	local requestSpawn = Remotes.getEvent(Remotes.Names.RequestSpawn)
	requestSpawn.OnServerEvent:Connect(function(player: Player)
		if player.Character == nil then
			player:LoadCharacter()
		end
	end)
end

return PlayerService
