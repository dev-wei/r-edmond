--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local REMOTES_FOLDER_NAME = "Remotes"

local RemoteNames = {
	PlayerEnteredZone = "PlayerEnteredZone",
	PlayerLeftZone = "PlayerLeftZone",
	RequestSpawn = "RequestSpawn",
	PlayerReady = "PlayerReady",
}

local function getOrCreateFolder(): Folder
	local folder = ReplicatedStorage:FindFirstChild(REMOTES_FOLDER_NAME)
	if folder then
		return folder :: Folder
	end
	folder = Instance.new("Folder")
	folder.Name = REMOTES_FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder :: Folder
end

local function getOrCreateRemoteEvent(name: string): RemoteEvent
	local folder = getOrCreateFolder()
	local remote = folder:FindFirstChild(name)
	if remote then
		return remote :: RemoteEvent
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote :: RemoteEvent
end

local Remotes = {}

function Remotes.getFolder(): Folder
	return getOrCreateFolder()
end

function Remotes.getEvent(name: string): RemoteEvent
	return getOrCreateRemoteEvent(name)
end

Remotes.Names = RemoteNames

return Remotes
