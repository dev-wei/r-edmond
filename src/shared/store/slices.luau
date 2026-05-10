--!strict

local playerSlice = require(script.Parent.playerSlice)
local zoneSlice = require(script.Parent.zoneSlice)

return {
	players = playerSlice,
	zones = zoneSlice,
}
