--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Reflex = require(ReplicatedStorage.Packages.Reflex)

local Types = require(script.Parent.Parent.types.PlayerTypes)

type PlayerState = Types.PlayerState

export type PlayerSliceState = {
	players: { [string]: PlayerState },
}

local initialState: PlayerSliceState = {
	players = {},
}

local playerSlice = Reflex.createProducer(initialState, {
	addPlayer = function(
		state: PlayerSliceState,
		userId: string,
		data: PlayerState
	): PlayerSliceState
		local newPlayers = table.clone(state.players)
		newPlayers[userId] = data
		return { players = newPlayers }
	end,

	removePlayer = function(state: PlayerSliceState, userId: string): PlayerSliceState
		local newPlayers = table.clone(state.players)
		newPlayers[userId] = nil
		return { players = newPlayers }
	end,

	setPlayerZone = function(
		state: PlayerSliceState,
		userId: string,
		zoneName: string?
	): PlayerSliceState
		local player = state.players[userId]
		if not player then
			return state
		end
		local newPlayers = table.clone(state.players)
		newPlayers[userId] = {
			displayName = player.displayName,
			coins = player.coins,
			inventory = player.inventory,
			currentZone = zoneName,
		}
		return { players = newPlayers }
	end,

	addCoins = function(state: PlayerSliceState, userId: string, amount: number): PlayerSliceState
		local player = state.players[userId]
		if not player then
			return state
		end
		local newPlayers = table.clone(state.players)
		newPlayers[userId] = {
			displayName = player.displayName,
			coins = player.coins + amount,
			inventory = player.inventory,
			currentZone = player.currentZone,
		}
		return { players = newPlayers }
	end,
})

return playerSlice
