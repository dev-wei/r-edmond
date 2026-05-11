--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local React = require(ReplicatedStorage.Packages.React)
local ReactRoblox = require(ReplicatedStorage.Packages.ReactRoblox)

local Remotes = require(ReplicatedStorage.Shared.network.remotes)
local WorldAnchor = require(ReplicatedStorage.Shared.mapdata.WorldAnchor)

local LoadingScreen = require(script.Parent.Parent.ui.components.LoadingScreen)

local PARTS_LOADED_THRESHOLD = 50
local POLL_INTERVAL = 0.25
local MIN_DISPLAY_TIME = 3 -- always show loading screen for at least this long
local CLIENT_TIMEOUT = 15
local FADE_HOLD = 0.6 -- wait this long after visible=false before unmounting
local BOX_SIZE = Vector3.new(600, 100, 600)

local LoadingCoordinator = {}

local function getSpawnCenter(): Vector3
	local cx = WorldAnchor.spawnChunk.cx
	local cz = WorldAnchor.spawnChunk.cz
	local size = WorldAnchor.chunkSize
	return Vector3.new(cx * size + size / 2, 50, cz * size + size / 2)
end

local function statusForProgress(progress: number, elapsed: number): string
	if elapsed < 0.5 then
		return "Loading the city..."
	end
	if progress >= 0.8 then
		return "Almost ready..."
	end
	return "Streaming nearby buildings..."
end

function LoadingCoordinator.start()
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local container = Instance.new("Folder")
	container.Name = "LoadingScreenRoot"
	container.Parent = playerGui

	local root = ReactRoblox.createRoot(container)

	local progress = 0
	local statusText = "Loading the city..."
	local visible = true

	local function render()
		root:render(ReactRoblox.createPortal(
			React.createElement(LoadingScreen, {
				progress = progress,
				statusText = statusText,
				visible = visible,
			}),
			playerGui
		))
	end

	render()

	local startTime = os.clock()
	local readyFired = false

	local function fireReadyOnce()
		if readyFired then
			return
		end
		readyFired = true
		local readyRemote = Remotes.getEvent(Remotes.Names.PlayerReady)
		readyRemote:FireServer()
	end

	-- Polling loop
	task.spawn(function()
		while not readyFired do
			local center = getSpawnCenter()
			local cframe = CFrame.new(center)
			local parts = Workspace:GetPartBoundsInBox(cframe, BOX_SIZE)
			local count = #parts
			progress = math.min(count / PARTS_LOADED_THRESHOLD, 1)

			local elapsed = os.clock() - startTime
			statusText = statusForProgress(progress, elapsed)

			render()

			local readyByLoad = progress >= 1 and elapsed >= MIN_DISPLAY_TIME
			local readyByTimeout = elapsed >= CLIENT_TIMEOUT
			if readyByLoad or readyByTimeout then
				fireReadyOnce()
				break
			end

			task.wait(POLL_INTERVAL)
		end
	end)

	-- Hide loading screen when character spawns
	local function onCharacterAdded(_character: Model)
		visible = false
		render()
		task.delay(FADE_HOLD, function()
			root:unmount()
			container:Destroy()
		end)
	end

	if player.Character then
		onCharacterAdded(player.Character)
	end
	player.CharacterAdded:Connect(onCharacterAdded)
end

return LoadingCoordinator
