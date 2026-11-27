--!strict
-- Révélation du titre / logo de l'intro (cahier des charges du créateur) :
-- claquement (échelle 2,3 → 0,92 → 1,035 → 1, rotation −7° → 0°), reflet diagonal (UIGradient),
-- respiration légère, sortie (échelle 1 → 1,6 et fondu en 0,45 s).
-- Logo en image si IntroConfig.LOGO_IMAGE est renseigné, sinon titre en texte (provisoire).

local TweenService = game:GetService("TweenService")

local IntroConfig = require(script.Parent.IntroConfig)
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font

export type Title = {
	slam: () -> (),
	shine: () -> (),
	exit: () -> (),
	hide: () -> (),
}

local IntroTitle = {}

local function tween(target: Instance, seconds: number, props: { [string]: any }, style: Enum.EasingStyle?)
	local t = TweenService:Create(
		target,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		props
	)
	t:Play()
	return t
end

function IntroTitle.create(gui: ScreenGui): Title
	local holder = Instance.new("Frame")
	holder.Name = "Title"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.42)
	holder.Size = UDim2.fromScale(0.42, 0.21)
	holder.Visible = false
	holder.ZIndex = 9
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = holder

	-- Visuel : image du logo, ou texte provisoire.
	local visual: GuiObject
	if IntroConfig.LOGO_IMAGE ~= "" then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = IntroConfig.LOGO_IMAGE
		image.ScaleType = Enum.ScaleType.Fit
		image.ZIndex = 9
		image.Parent = holder
		visual = image
	else
		local label = C.text({
			text = IntroConfig.TITLE_TEXT,
			font = font.display,
			size = 84,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = holder,
		})
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromScale(1, 1)
		label.TextScaled = true
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.TextStrokeColor3 = color.ink
		label.TextStrokeTransparency = 0
		label.ZIndex = 9
		visual = label
	end

	-- Reflet : bande blanche diagonale qui traverse le visuel.
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 25
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 0.92)),
		ColorSequenceKeypoint.new(0.55, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.46, 0),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.54, 0),
		NumberSequenceKeypoint.new(1, 0),
	})
	gradient.Offset = Vector2.new(-1, 0)
	gradient.Parent = visual

	local breathing: Tween? = nil

	local function setTransparency(value: number)
		if visual:IsA("ImageLabel") then
			visual.ImageTransparency = value
		elseif visual:IsA("TextLabel") then
			visual.TextTransparency = value
			visual.TextStrokeTransparency = value
		end
	end

	local function slam()
		holder.Visible = true
		setTransparency(0)
		scale.Scale = 2.3
		holder.Rotation = -7
		tween(holder, 0.5, { Rotation = 0 }, Enum.EasingStyle.Back)
		task.spawn(function()
			tween(scale, 0.18, { Scale = 0.92 }).Completed:Wait()
			tween(scale, 0.15, { Scale = 1.035 }).Completed:Wait()
			tween(scale, 0.15, { Scale = 1 }).Completed:Wait()
			-- Respiration légère tant que le titre est affiché.
			if holder.Visible then
				breathing = TweenService:Create(
					scale,
					TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Scale = 1.02 }
				)
				breathing:Play()
			end
		end)
	end

	local function shine()
		gradient.Offset = Vector2.new(-1, 0)
		tween(gradient, 0.7, { Offset = Vector2.new(1, 0) }, Enum.EasingStyle.Sine)
	end

	local function exit()
		if breathing then
			breathing:Cancel()
		end
		tween(scale, 0.45, { Scale = 1.6 })
		if visual:IsA("ImageLabel") then
			tween(visual, 0.45, { ImageTransparency = 1 })
		elseif visual:IsA("TextLabel") then
			tween(visual, 0.45, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end

	local function hide()
		if breathing then
			breathing:Cancel()
		end
		holder.Visible = false
	end

	return { slam = slam, shine = shine, exit = exit, hide = hide }
end

return IntroTitle
