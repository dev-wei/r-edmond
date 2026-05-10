--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local BuildingBuilder = require(script.Parent.BuildingBuilder)
local RoadBuilder = require(script.Parent.RoadBuilder)

local mapdata = require(ReplicatedStorage.Shared.mapdata["downtown-redmond"])

local MapBuilder = {}

function MapBuilder.build()
	local folder = Instance.new("Folder")
	folder.Name = "MapGenerated"

	local buildingsFolder = Instance.new("Folder")
	buildingsFolder.Name = "Buildings"
	buildingsFolder.Parent = folder

	local roadsFolder = Instance.new("Folder")
	roadsFolder.Name = "Roads"
	roadsFolder.Parent = folder

	BuildingBuilder.buildAll(mapdata.buildings, buildingsFolder)
	RoadBuilder.buildAll(mapdata.roads, roadsFolder)

	folder.Parent = Workspace
end

return MapBuilder
