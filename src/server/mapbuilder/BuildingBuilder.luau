--!strict

local BuildingTextures = require(script.Parent.BuildingTextures)

local BuildingBuilder = {}

type Point2D = { x: number, z: number }

type BuildingData = {
	id: string,
	polygon: { Point2D },
	height: number,
	buildingType: string,
}

local MATERIALS: { [string]: { material: Enum.Material, color: Color3 } } = {
	commercial = { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(150, 150, 155) },
	residential = { material = Enum.Material.Brick, color = Color3.fromRGB(160, 100, 70) },
	retail = { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(220, 210, 190) },
	other = { material = Enum.Material.SmoothPlastic, color = Color3.fromRGB(180, 180, 175) },
}

local ROOF_COLOR = Color3.fromRGB(60, 60, 65)
local WALL_THICKNESS = 0.5
local DEFAULT_TILE_SCALE = 8

local TEXTURED_FACES: { Enum.NormalId } = {
	Enum.NormalId.Front,
	Enum.NormalId.Back,
	Enum.NormalId.Left,
	Enum.NormalId.Right,
}

local function getBoundingBox(polygon: { Point2D }): (number, number, number, number)
	local minX, maxX = math.huge, -math.huge
	local minZ, maxZ = math.huge, -math.huge
	for _, p in polygon do
		if p.x < minX then
			minX = p.x
		end
		if p.x > maxX then
			maxX = p.x
		end
		if p.z < minZ then
			minZ = p.z
		end
		if p.z > maxZ then
			maxZ = p.z
		end
	end
	return minX, maxX, minZ, maxZ
end

local function pickVariant(buildingId: string, variantCount: number): number
	local hash = 0
	for i = 1, #buildingId do
		hash = (hash * 31 + string.byte(buildingId, i)) % 100000
	end
	return (hash % variantCount) + 1
end

local function applyTexture(wall: BasePart, textureKey: string)
	local assetId = BuildingTextures.ids[textureKey]
	if not assetId or assetId == "rbxassetid://0" then
		return
	end
	local tileScale = BuildingTextures.tileScale[textureKey] or DEFAULT_TILE_SCALE

	for _, face in TEXTURED_FACES do
		local texture = Instance.new("Texture")
		texture.Texture = assetId
		texture.Face = face
		texture.StudsPerTileU = tileScale
		texture.StudsPerTileV = tileScale
		texture.Parent = wall
	end
end

local function buildOneBuilding(data: BuildingData, parent: Instance)
	local style = MATERIALS[data.buildingType] or MATERIALS.other
	local model = Instance.new("Model")
	model.Name = data.id

	local polygon = data.polygon
	local height = data.height

	local variantCount = BuildingTextures.variantCount[data.buildingType] or 1
	local variant = pickVariant(data.id, variantCount)
	local textureKey = `{data.buildingType}_{variant}`

	-- Create walls from polygon edges
	for i = 1, #polygon do
		local p1 = polygon[i]
		local p2 = polygon[(i % #polygon) + 1]

		local dx = p2.x - p1.x
		local dz = p2.z - p1.z
		local length = math.sqrt(dx * dx + dz * dz)

		if length < 0.1 then
			continue
		end

		local midX = (p1.x + p2.x) / 2
		local midZ = (p1.z + p2.z) / 2
		local angle = math.atan2(dx, dz)

		local wall = Instance.new("Part")
		wall.Name = `Wall_{i}`
		wall.Size = Vector3.new(length, height, WALL_THICKNESS)
		wall.Position = Vector3.new(midX, height / 2, midZ)
		wall.Orientation = Vector3.new(0, math.deg(angle), 0)
		wall.Color = style.color
		wall.Material = style.material
		wall.Anchored = true
		wall.TopSurface = Enum.SurfaceType.Smooth
		wall.BottomSurface = Enum.SurfaceType.Smooth
		wall.Parent = model

		applyTexture(wall, textureKey)
	end

	-- Create roof (bounding box) — flat color, no texture in v1
	local minX, maxX, minZ, maxZ = getBoundingBox(polygon)
	local roofWidth = maxX - minX
	local roofDepth = maxZ - minZ
	local roofCenterX = (minX + maxX) / 2
	local roofCenterZ = (minZ + maxZ) / 2

	local roof = Instance.new("Part")
	roof.Name = "Roof"
	roof.Size = Vector3.new(roofWidth, 0.5, roofDepth)
	roof.Position = Vector3.new(roofCenterX, height + 0.25, roofCenterZ)
	roof.Color = ROOF_COLOR
	roof.Material = Enum.Material.SmoothPlastic
	roof.Anchored = true
	roof.TopSurface = Enum.SurfaceType.Smooth
	roof.BottomSurface = Enum.SurfaceType.Smooth
	roof.Parent = model

	-- Create floor (bounding box)
	local floor = Instance.new("Part")
	floor.Name = "Floor"
	floor.Size = Vector3.new(roofWidth, 0.2, roofDepth)
	floor.Position = Vector3.new(roofCenterX, 0.1, roofCenterZ)
	floor.Color = style.color
	floor.Material = style.material
	floor.Anchored = true
	floor.TopSurface = Enum.SurfaceType.Smooth
	floor.BottomSurface = Enum.SurfaceType.Smooth
	floor.Parent = model

	model.Parent = parent
end

function BuildingBuilder.buildAll(buildings: { BuildingData }, parent: Instance)
	for _, building in buildings do
		buildOneBuilding(building, parent)
	end
end

return BuildingBuilder
