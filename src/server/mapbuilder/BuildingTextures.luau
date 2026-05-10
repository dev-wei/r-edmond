--!strict

local BuildingTextures = {}

-- Replace each "rbxassetid://0" with the asset ID returned by Studio's Asset
-- Manager after uploading the corresponding PNG from assets/textures/.

BuildingTextures.ids = {
	commercial_1 = "rbxassetid://0",
	commercial_2 = "rbxassetid://0",
	commercial_3 = "rbxassetid://0",
	residential_1 = "rbxassetid://0",
	residential_2 = "rbxassetid://0",
	residential_3 = "rbxassetid://0",
	retail_1 = "rbxassetid://0",
	retail_2 = "rbxassetid://0",
	retail_3 = "rbxassetid://0",
	other_1 = "rbxassetid://0",
	other_2 = "rbxassetid://0",
	other_3 = "rbxassetid://0",
}

BuildingTextures.variantCount = {
	commercial = 3,
	residential = 3,
	retail = 3,
	other = 3,
}

-- Optional per-texture tile-scale override; nil falls back to default 8.
BuildingTextures.tileScale = {} :: { [string]: number? }

return BuildingTextures
