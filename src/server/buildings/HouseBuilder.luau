--!strict

local Workspace = game:GetService("Workspace")

local HouseBuilder = {}

local HOUSE_POSITION = Vector3.new(0, 0, -30)

local function createPart(props: {
	name: string,
	size: Vector3,
	position: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	parent: Instance,
})
	local part = Instance.new("Part")
	part.Name = props.name
	part.Size = props.size
	part.Position = HOUSE_POSITION + props.position
	part.Color = props.color
	part.Material = props.material
	part.Transparency = props.transparency or 0
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.parent
	return part
end

function HouseBuilder.build()
	local model = Instance.new("Model")
	model.Name = "TownHouse"

	-- Ground floor walls
	createPart({
		name = "GroundFloor",
		size = Vector3.new(20, 10, 16),
		position = Vector3.new(0, 5, 0),
		color = Color3.fromRGB(130, 130, 130),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Second floor walls
	createPart({
		name = "SecondFloor",
		size = Vector3.new(20, 10, 16),
		position = Vector3.new(0, 15, 0),
		color = Color3.fromRGB(140, 140, 140),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Floor divider
	createPart({
		name = "FloorDivider",
		size = Vector3.new(20, 0.5, 16),
		position = Vector3.new(0, 10, 0),
		color = Color3.fromRGB(60, 60, 60),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Flat roof (overhangs 1 stud each side)
	createPart({
		name = "Roof",
		size = Vector3.new(22, 1, 18),
		position = Vector3.new(0, 20.5, 0),
		color = Color3.fromRGB(50, 50, 50),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Front door (front face is +Z side)
	createPart({
		name = "FrontDoor",
		size = Vector3.new(4, 7, 0.5),
		position = Vector3.new(0, 3.5, 8),
		color = Color3.fromRGB(40, 40, 40),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})

	-- Door step
	createPart({
		name = "DoorStep",
		size = Vector3.new(6, 0.5, 2),
		position = Vector3.new(0, 0.25, 9),
		color = Color3.fromRGB(100, 100, 100),
		material = Enum.Material.Concrete,
		parent = model,
	})

	-- Window: front-left ground floor
	createPart({
		name = "WindowFrontLeftGround",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(-5.5, 5, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-right ground floor
	createPart({
		name = "WindowFrontRightGround",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(5.5, 5, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-left upper floor
	createPart({
		name = "WindowFrontLeftUpper",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(-5.5, 15, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	-- Window: front-right upper floor
	createPart({
		name = "WindowFrontRightUpper",
		size = Vector3.new(5, 4, 0.5),
		position = Vector3.new(5.5, 15, 8),
		color = Color3.fromRGB(170, 210, 240),
		material = Enum.Material.Glass,
		transparency = 0.3,
		parent = model,
	})

	model.PrimaryPart = model:FindFirstChild("GroundFloor") :: BasePart
	model.Parent = Workspace
end

return HouseBuilder
