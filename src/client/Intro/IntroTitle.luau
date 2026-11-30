--!strict
-- Révélation du logo de l'intro (UI-015, spec assets/blender/PROMPT_Studio_Logo_Intro.md § 3).
-- Le logo Legends Eleven s'assemble en interface (`UI/LogoAssembly`, rejoue l'animation Blender) : pas de vidéo
-- possible sur le compte du créateur. API inchangée pour IntroPlayer : slam → play, exit → exit(0,45), hide → destroy,
-- shine ne fait plus rien (étincelles et respiration du logo). « Réduire les animations » → état final direct.
-- Dernier recours, si les planches ne sont pas téléversées : titre en texte (IntroConfig.TITLE_TEXT).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local IntroConfig = require(script.Parent.IntroConfig)
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local LogoAssembly = require(UI:WaitForChild("LogoAssembly"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local color = Theme.Color
local font = Theme.Font

-- Placement identique à la vidéo de référence (§ 3.2).
local LOGO_POSITION = UDim2.fromScale(0.4949, 0.3612)
local LOGO_WIDTH = 0.634
-- Boîte maximale : 63,4 % de la largeur en 16:9 (hauteur = largeur ÷ ratio du logo 1,4022) ; plus large que 16:9, le
-- logo se cale sur cette hauteur. `fromScale(0.634, 0)` (spec) donne une taille nulle : la contrainte de ratio fait
-- tenir le logo DANS la taille donnée.
local LOGO_BOX = UDim2.fromScale(LOGO_WIDTH, LOGO_WIDTH * (16 / 9) / 1.4022)
local EXIT_SECONDS = 0.45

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

-- Titre texte de secours (planches absentes) : claquement simple, sortie en grossissant.
local function textTitle(gui: ScreenGui): Title
	local holder = Instance.new("Frame")
	holder.Name = "Title"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = LOGO_POSITION
	holder.Size = UDim2.fromScale(LOGO_WIDTH, 0.21)
	holder.Visible = false
	holder.ZIndex = 9
	holder.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = holder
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

	return {
		slam = function()
			holder.Visible = true
			scale.Scale = if Theme.reducedMotion then 1 else 2.3
			if not Theme.reducedMotion then
				tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
			end
		end,
		shine = function() end,
		exit = function()
			tween(scale, EXIT_SECONDS, { Scale = 1.6 })
			tween(label, EXIT_SECONDS, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end,
		hide = function()
			holder:Destroy()
		end,
	}
end

function IntroTitle.create(gui: ScreenGui): Title
	local sheetA = UIImages.get("logo_sheet_a")
	local sheetB = UIImages.get("logo_sheet_b")
	local glow = UIImages.get("sprite_glow")
	if not (sheetA and sheetB and glow) then
		return textTitle(gui)
	end

	local logo = LogoAssembly.create(gui, { sheetA = sheetA, sheetB = sheetB, glow = glow })
	logo.frame.Position = LOGO_POSITION
	logo.frame.Size = LOGO_BOX
	logo.frame.ZIndex = 9
	logo.frame.Visible = false

	local destroyed = false
	return {
		slam = function()
			logo.frame.Visible = true
			if Theme.reducedMotion then
				logo.showFinal()
			else
				logo.play()
			end
		end,
		-- Le reflet est remplacé par les étincelles et la respiration du logo.
		shine = function() end,
		exit = function()
			logo.exit(EXIT_SECONDS)
		end,
		hide = function()
			if not destroyed then
				destroyed = true
				logo.destroy()
			end
		end,
	}
end

return IntroTitle
