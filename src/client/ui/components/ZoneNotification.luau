--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local React = require(ReplicatedStorage.Packages.React)

local ZoneConfig = require(ReplicatedStorage.Shared.zones.ZoneConfig)

type Props = {
	zoneName: string?,
}

local function ZoneNotification(props: Props)
	local visible, setVisible = React.useState(false)
	local displayData, setDisplayData =
		React.useState(nil :: { name: string, description: string }?)

	React.useEffect(function()
		if props.zoneName then
			local config = ZoneConfig[props.zoneName]
			if config then
				setDisplayData({ name = config.displayName, description = config.description })
				setVisible(true)

				local hideTask = task.delay(3, function()
					setVisible(false)
				end)

				return function()
					task.cancel(hideTask)
				end
			end
		end
		setVisible(false)
		return nil
	end, { props.zoneName } :: { any })

	if not visible or not displayData then
		return nil
	end

	return React.createElement("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.1, 0),
		Size = UDim2.new(0, 400, 0, 80),
		BackgroundColor3 = Color3.fromRGB(20, 20, 20),
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
	}, {
		Corner = React.createElement("UICorner", {
			CornerRadius = UDim.new(0, 12),
		}),
		Title = React.createElement("TextLabel", {
			Position = UDim2.new(0, 0, 0, 10),
			Size = UDim2.new(1, 0, 0, 30),
			BackgroundTransparency = 1,
			Text = displayData.name,
			TextColor3 = Color3.fromRGB(255, 255, 255),
			TextSize = 24,
			Font = Enum.Font.GothamBold,
		}),
		Description = React.createElement("TextLabel", {
			Position = UDim2.new(0, 0, 0, 42),
			Size = UDim2.new(1, 0, 0, 24),
			BackgroundTransparency = 1,
			Text = displayData.description,
			TextColor3 = Color3.fromRGB(200, 200, 200),
			TextSize = 16,
			Font = Enum.Font.Gotham,
		}),
	})
end

return ZoneNotification
