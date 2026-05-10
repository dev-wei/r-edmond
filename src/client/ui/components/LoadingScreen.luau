--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local React = require(ReplicatedStorage.Packages.React)

-- Replace this with the real asset ID after uploading assets/loading-screen.png
-- via Studio Asset Manager. Until then, the loading screen renders a black
-- background with no hero image (still functional).
local LOADING_IMAGE_ID = "rbxassetid://0"

local FADE_DURATION = 0.5

type Props = {
	progress: number,
	statusText: string,
	visible: boolean,
}

local function LoadingScreen(props: Props)
	local transparency, setTransparency = React.useState(0)

	React.useEffect(function()
		local target = if props.visible then 0 else 1
		local startValue = transparency
		local startTime = os.clock()
		local cancelled = false

		local connection
		connection = game:GetService("RunService").Heartbeat:Connect(function()
			if cancelled then
				return
			end
			local elapsed = os.clock() - startTime
			local t = math.clamp(elapsed / FADE_DURATION, 0, 1)
			local value = startValue + (target - startValue) * t
			setTransparency(value)
			if t >= 1 then
				connection:Disconnect()
			end
		end)

		return function()
			cancelled = true
			if connection then
				connection:Disconnect()
			end
		end
	end, { props.visible } :: { any })

	if transparency >= 1 then
		return nil
	end

	local progressFill = math.clamp(props.progress, 0, 1)

	return React.createElement("ScreenGui", {
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 100,
	}, {
		Background = React.createElement("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromRGB(0, 0, 0),
			BackgroundTransparency = transparency,
			BorderSizePixel = 0,
		}, {
			HeroImage = React.createElement("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = LOADING_IMAGE_ID,
				ScaleType = Enum.ScaleType.Crop,
				ImageTransparency = transparency,
			}),

			TitleBlock = React.createElement("Frame", {
				Position = UDim2.new(0, 24, 0, 24),
				Size = UDim2.new(0, 400, 0, 60),
				BackgroundTransparency = 1,
			}, {
				Title = React.createElement("TextLabel", {
					Size = UDim2.new(1, 0, 0, 36),
					BackgroundTransparency = 1,
					Text = "R-EDMOND",
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 32,
					Font = Enum.Font.GothamBold,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 2,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
				Subtitle = React.createElement("TextLabel", {
					Position = UDim2.new(0, 0, 0, 38),
					Size = UDim2.new(1, 0, 0, 16),
					BackgroundTransparency = 1,
					Text = "DOWNTOWN REDMOND, WA",
					TextColor3 = Color3.fromRGB(255, 215, 0),
					TextSize = 12,
					Font = Enum.Font.Gotham,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 1,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
			}),

			BottomStrip = React.createElement("Frame", {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 24, 1, -24),
				Size = UDim2.new(1, -48, 0, 30),
				BackgroundTransparency = 1,
			}, {
				StatusLabel = React.createElement("TextLabel", {
					Size = UDim2.new(1, 0, 0, 14),
					BackgroundTransparency = 1,
					Text = string.upper(props.statusText),
					TextColor3 = Color3.fromRGB(255, 255, 255),
					TextSize = 11,
					Font = Enum.Font.Gotham,
					TextXAlignment = Enum.TextXAlignment.Left,
					TextTransparency = transparency,
				}, {
					Stroke = React.createElement("UIStroke", {
						Color = Color3.fromRGB(0, 0, 0),
						Thickness = 1,
						Transparency = math.min(transparency + 0.3, 1),
					}),
				}),
				ProgressTrack = React.createElement("Frame", {
					Position = UDim2.new(0, 0, 0, 22),
					Size = UDim2.new(1, 0, 0, 3),
					BackgroundColor3 = Color3.fromRGB(0, 0, 0),
					BackgroundTransparency = math.min(transparency + 0.4, 1),
					BorderSizePixel = 0,
				}, {
					Fill = React.createElement("Frame", {
						Size = UDim2.new(progressFill, 0, 1, 0),
						BackgroundColor3 = Color3.fromRGB(255, 215, 0),
						BackgroundTransparency = transparency,
						BorderSizePixel = 0,
					}),
				}),
			}),
		}),
	})
end

return LoadingScreen
