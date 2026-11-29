--!strict
-- Révélation d'un tirage de recrutement (DA Gala en attendant la migration « Arène »).
-- Plus de dossier scellé, de sceau, d'indices 2D PAYS/POSTE/CLUB ni de carte qui se retourne : les indices sont
-- joués en 3D par RecruitCinematic. Ici, seul un bandeau de recrue (nom, poste, étoiles) et le récapitulatif.
-- ×1 : cinématique 3D puis bandeau. ×5 : défilé (RecruitParade) puis récapitulatif.
-- Les styles « Arène » (rubans penchés, pastilles) seront appliqués après validation de la charte v4.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

export type Result = { playerId: string, rarity: Rarities.Rarity }
-- Cinématique 3D facultative : renvoie (passée, terminer).
export type Cinematic = (playerGui: PlayerGui, playerId: string) -> (boolean, () -> ())
-- Défilé ×5 facultatif : joue la séquence puis renvoie terminer().
export type Parade = (playerGui: PlayerGui, results: { Result }) -> () -> ()

local PackOpening = {}

local function rank(rarity: Rarities.Rarity): number
	return table.find(Rarities.ORDER, rarity) :: number
end

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

function PackOpening.play(playerGui: PlayerGui, results: { Result }, cinematic: Cinematic?, parade: Parade?)
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return rank(a.rarity) < rank(b.rarity)
	end)

	local gui = Instance.new("ScreenGui")
	gui.Name = "PackOpening"
	gui.DisplayOrder = 20
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = 1,
		Active = true,
	})
	backdrop.BackgroundTransparency = 0.08

	-- Bandeau d'une recrue : nom, poste, étoiles, rareté. Attend « Continuer » ou un toucher.
	local function announce(result: Result)
		local def = PlayerCatalog.get(result.playerId)
		if not def then
			return
		end
		local glow = Theme.rarityGlow(def.rarity)
		local band = frame(gui, {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -56),
			Size = UDim2.new(0, 560, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = color.night,
			BackgroundTransparency = 0.15,
			ZIndex = 30,
		})
		C.corner(band, Theme.CORNER_SMALL + 2)
		C.stroke(band, glow, 2)
		C.padding(band, 24, 18)
		C.list(band, 6)

		C.tag(band, Rarities.INFO[def.rarity].displayName, 1)
		local name = C.text({
			text = def.displayName,
			font = font.title,
			size = 30,
			color = color.text,
			order = 2,
			parent = band,
		})
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local sub = C.text({
			text = ("%s · %s"):format(Recruitment.ROLE_NAME[def.role], def.origin),
			font = font.ui,
			size = 15,
			color = color.dim,
			order = 3,
			parent = band,
		})
		sub.TextWrapped = false
		sub.TextTruncate = Enum.TextTruncate.AtEnd
		C.stars(band, Theme.RARITY_STARS[def.rarity], glow, 18, 4)

		local actions = frame(band, {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 5,
		})
		C.list(actions, 8, true)
		local continueButton = C.creamButton(actions, "Continuer", 1, Vector2.new(220, 56))
		C.popIn(band)

		local done = false
		continueButton.button.Activated:Connect(function()
			done = true
		end)
		-- Toucher le bandeau ferme aussi (mobile).
		local tap = Instance.new("TextButton")
		tap.Text = ""
		tap.AutoButtonColor = false
		tap.BackgroundTransparency = 1
		tap.Size = UDim2.fromScale(1, 1)
		tap.ZIndex = 32
		tap.Parent = band
		tap.Activated:Connect(function()
			done = true
		end)
		while not done do
			task.wait()
		end
		band:Destroy()
	end

	-- ×5 : le défilé au stade, puis le récapitulatif.
	local paraded = false
	if parade and #sorted > 1 then
		gui.Enabled = false
		local ok, finishParade = pcall(parade, playerGui, sorted)
		gui.Enabled = true
		if ok and finishParade then
			paraded = true
			finishParade()
		elseif not ok then
			warn("[PackOpening] défilé :", finishParade)
		end
	end

	-- Sinon : cinématique 3D pour la meilleure recrue, puis bandeau (repli si la 3D échoue).
	if not paraded then
		for index, result in sorted do
			local def = PlayerCatalog.get(result.playerId)
			if def then
				local finishCinematic: (() -> ())? = nil
				if cinematic and index == #sorted then
					gui.Enabled = false
					local ok, _, finish = pcall(cinematic, playerGui, result.playerId)
					gui.Enabled = true
					if ok and finish then
						finishCinematic = finish
						backdrop.BackgroundTransparency = 0.6
					end
				end
				announce(result)
				if finishCinematic then
					finishCinematic()
					backdrop.BackgroundTransparency = 0.08
				end
			end
		end
	end

	-- Récapitulatif (×5, ou repli).
	if #sorted > 1 then
		local summary = frame(gui, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(640, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 20,
		})
		local summaryScale = Instance.new("UIScale")
		summaryScale.Parent = summary
		local summaryList = C.list(summary, 16)
		summaryList.HorizontalAlignment = Enum.HorizontalAlignment.Center
		local fitSummary = function()
			local area = gui.AbsoluteSize
			local natural = summary.AbsoluteSize / math.max(summaryScale.Scale, 0.01)
			if natural.X > 0 and natural.Y > 0 then
				summaryScale.Scale = math.min(1, area.X * 0.95 / natural.X, area.Y * 0.9 / natural.Y)
			end
		end

		C.tag(summary, "RECRUTEMENT ×" .. tostring(#sorted), 1)
		C.text({
			text = "RECRUES AJOUTÉES À L'EFFECTIF",
			font = font.title,
			size = 26,
			color = color.text,
			align = Enum.TextXAlignment.Center,
			order = 2,
			parent = summary,
		})

		local row = frame(summary, {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 150),
			LayoutOrder = 3,
		})
		local rowLayout = C.list(row, 10, true)
		rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
		for i, result in sorted do
			local def = PlayerCatalog.get(result.playerId)
			if def then
				local glow = Theme.rarityGlow(def.rarity)
				local mini = frame(row, {
					BackgroundColor3 = color.night,
					BackgroundTransparency = 0.2,
					Size = UDim2.fromOffset(110, 150),
					LayoutOrder = i,
				})
				C.corner(mini, Theme.CORNER_SMALL)
				C.stroke(mini, glow, 2)
				C.padding(mini, 8, 8)
				C.list(mini, 4)
				C.text({
					text = def.displayName,
					font = font.title,
					size = 15,
					color = color.text,
					align = Enum.TextXAlignment.Center,
					order = 1,
					parent = mini,
				})
				C.text({
					text = Recruitment.ROLE_NAME[def.role],
					font = font.ui,
					size = 12,
					color = color.dim,
					align = Enum.TextXAlignment.Center,
					order = 2,
					parent = mini,
				})
				local stars = C.stars(mini, Theme.RARITY_STARS[def.rarity], glow, 12, 3)
				stars.AnchorPoint = Vector2.new(0.5, 0)
				stars.Position = UDim2.fromScale(0.5, 0)
				C.text({
					text = Rarities.INFO[def.rarity].displayName,
					font = font.uiBold,
					size = 11,
					color = glow,
					align = Enum.TextXAlignment.Center,
					order = 4,
					parent = mini,
				})
				C.popIn(mini)
			end
		end

		local buttonHolder = frame(summary, {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(240, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 4,
		})
		local continueButton = C.creamButton(buttonHolder, "Continuer", 1, Vector2.new(240, 60))

		summary:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSummary)
		task.defer(fitSummary)

		local closed = false
		continueButton.button.Activated:Connect(function()
			if closed then
				return
			end
			closed = true
			summary.Visible = false -- le récapitulatif disparaît immédiatement
		end)
		while not closed do
			task.wait()
		end
	end

	backdrop.BackgroundTransparency = 1
	gui:Destroy()
end

return PackOpening
