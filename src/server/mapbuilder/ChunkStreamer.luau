--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BuildingBuilder = require(script.Parent.BuildingBuilder)
local RoadBuilder = require(script.Parent.RoadBuilder)

local WorldAnchor = require(ReplicatedStorage.Shared.mapdata.WorldAnchor)

local LOAD_RADIUS = 1 -- 3x3 grid around player

local ChunkStreamer = {}

-- State
local loadedChunks: { [string]: boolean } = {}
local emptyChunks: { [string]: boolean } = {}
local lastChunkByPlayer: { [Player]: { cx: number, cz: number } } = {}

local buildingsFolder: Folder
local roadsFolder: Folder
local chunksDataFolder: Instance

local function chunkKey(cx: number, cz: number): string
	return cx .. "," .. cz
end

local function loadChunk(cx: number, cz: number)
	local key = chunkKey(cx, cz)
	if loadedChunks[key] or emptyChunks[key] then
		return
	end

	local moduleName = `chunk_{cx}_{cz}`
	local moduleScript = chunksDataFolder:FindFirstChild(moduleName)
	if not moduleScript then
		emptyChunks[key] = true
		return
	end

	local success, chunkData = pcall(require, moduleScript)
	if not success or type(chunkData) ~= "table" then
		emptyChunks[key] = true
		return
	end

	local hasBuildings = chunkData.buildings and #chunkData.buildings > 0
	local hasRoads = chunkData.roads and #chunkData.roads > 0

	if not hasBuildings and not hasRoads then
		emptyChunks[key] = true
		return
	end

	if hasBuildings then
		BuildingBuilder.buildAll(chunkData.buildings, buildingsFolder)
	end
	if hasRoads then
		RoadBuilder.buildAll(chunkData.roads, roadsFolder)
	end

	loadedChunks[key] = true
end

local function loadAround(cx: number, cz: number)
	for dx = -LOAD_RADIUS, LOAD_RADIUS do
		for dz = -LOAD_RADIUS, LOAD_RADIUS do
			loadChunk(cx + dx, cz + dz)
		end
	end
end

local function getPlayerChunk(player: Player): ({ cx: number, cz: number }?)
	local character = player.Character
	if not character then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not rootPart then
		return nil
	end
	local pos = rootPart.Position
	return {
		cx = math.floor(pos.X / WorldAnchor.chunkSize),
		cz = math.floor(pos.Z / WorldAnchor.chunkSize),
	}
end

local function onHeartbeat()
	for _, player in Players:GetPlayers() do
		local current = getPlayerChunk(player)
		if not current then
			continue
		end

		local last = lastChunkByPlayer[player]
		if not last or last.cx ~= current.cx or last.cz ~= current.cz then
			loadAround(current.cx, current.cz)
			lastChunkByPlayer[player] = current
		end
	end
end

local function onPlayerRemoving(player: Player)
	lastChunkByPlayer[player] = nil
end

function ChunkStreamer.start()
	local mapGenerated = Instance.new("Folder")
	mapGenerated.Name = "MapGenerated"

	buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = mapGenerated

	roadsFolder = Instance.new("Folder")
	roadsFolder.Name = "Roads"
	roadsFolder.Parent = mapGenerated

	mapGenerated.Parent = Workspace

	chunksDataFolder = ReplicatedStorage.Shared.mapdata.chunks

	loadAround(WorldAnchor.spawnChunk.cx, WorldAnchor.spawnChunk.cz)

	Players.PlayerRemoving:Connect(onPlayerRemoving)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return ChunkStreamer
