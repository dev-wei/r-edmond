--!strict

local Types = require(script.Parent.Parent.types.ZoneTypes)

type ZoneDefinition = Types.ZoneDefinition

local ZoneConfig: { [string]: ZoneDefinition } = {
	townSquare = {
		displayName = "Town Square",
		center = Vector3.new(0, 0, 0),
		size = Vector3.new(100, 50, 100),
		description = "The heart of town. A fountain sits in the center.",
	},
	park = {
		displayName = "Riverside Park",
		center = Vector3.new(150, 0, 0),
		size = Vector3.new(80, 50, 120),
		description = "A quiet park along the river.",
	},
	shopStreet = {
		displayName = "Shop Street",
		center = Vector3.new(-100, 0, 50),
		size = Vector3.new(40, 50, 150),
		description = "A row of storefronts with colorful awnings.",
	},
	residential = {
		displayName = "Elm Lane",
		center = Vector3.new(0, 0, -120),
		size = Vector3.new(120, 50, 80),
		description = "Quiet houses with white picket fences.",
	},
}

return ZoneConfig
