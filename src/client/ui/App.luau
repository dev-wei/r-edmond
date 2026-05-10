--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)

local ZoneNotification = require(script.Parent.components.ZoneNotification)

type Props = {
	zoneController: {
		setOnZoneChanged: ((newZone: string?, oldZone: string?) -> ()) -> (),
		getCurrentZone: () -> string?,
	},
}

local function App(props: Props)
	local currentZone, setCurrentZone = React.useState(props.zoneController.getCurrentZone())

	React.useEffect(function()
		props.zoneController.setOnZoneChanged(function(newZone: string?, _oldZone: string?)
			setCurrentZone(newZone)
		end)
		return nil
	end, {} :: { any })

	return React.createElement("ScreenGui", {
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, {
		ZoneNotification = React.createElement(ZoneNotification, {
			zoneName = currentZone,
		}),
	})
end

return App
