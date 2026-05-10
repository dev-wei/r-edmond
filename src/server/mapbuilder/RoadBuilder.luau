--!strict

local RoadBuilder = {}

type Point2D = { x: number, z: number }

type RoadData = {
	id: string,
	points: { Point2D },
	width: number,
	roadType: string,
}

local ROAD_COLOR = Color3.fromRGB(50, 50, 55)
local ROAD_HEIGHT = 0.2
local ROAD_Y = 0.1

local function buildOneRoad(data: RoadData, parent: Instance)
	local points = data.points

	for i = 1, #points - 1 do
		local p1 = points[i]
		local p2 = points[i + 1]

		local dx = p2.x - p1.x
		local dz = p2.z - p1.z
		local length = math.sqrt(dx * dx + dz * dz)

		if length < 0.1 then
			continue
		end

		local midX = (p1.x + p2.x) / 2
		local midZ = (p1.z + p2.z) / 2
		local angle = math.atan2(dx, dz)

		local segment = Instance.new("Part")
		segment.Name = `{data.id}_seg{i}`
		segment.Size = Vector3.new(length, ROAD_HEIGHT, data.width)
		segment.Position = Vector3.new(midX, ROAD_Y, midZ)
		segment.Orientation = Vector3.new(0, math.deg(angle), 0)
		segment.Color = ROAD_COLOR
		segment.Material = Enum.Material.SmoothPlastic
		segment.Anchored = true
		segment.CanCollide = true
		segment.TopSurface = Enum.SurfaceType.Smooth
		segment.BottomSurface = Enum.SurfaceType.Smooth
		segment.Parent = parent
	end
end

function RoadBuilder.buildAll(roads: { RoadData }, parent: Instance)
	for _, road in roads do
		buildOneRoad(road, parent)
	end
end

return RoadBuilder
