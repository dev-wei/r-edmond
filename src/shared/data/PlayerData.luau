--!strict

local Types = require(script.Parent.Parent.types.PlayerTypes)

type PlayerSaveData = Types.PlayerSaveData

local PlayerData = {}

local defaultData: PlayerSaveData = {
	coins = 0,
	inventory = {},
	visitedZones = {},
	firstJoinTimestamp = 0,
}

local dataStore: { [number]: PlayerSaveData } = {}

function PlayerData.getDefault(): PlayerSaveData
	return table.clone(defaultData)
end

function PlayerData.loadAsync(player: Player): PlayerSaveData
	local userId = player.UserId
	local existing = dataStore[userId]
	if existing then
		return existing
	end
	local data = table.clone(defaultData)
	data.firstJoinTimestamp = os.time()
	dataStore[userId] = data
	return data
end

function PlayerData.saveAsync(player: Player, data: PlayerSaveData)
	dataStore[player.UserId] = data
end

function PlayerData.removePlayer(player: Player)
	dataStore[player.UserId] = nil
end

return PlayerData
