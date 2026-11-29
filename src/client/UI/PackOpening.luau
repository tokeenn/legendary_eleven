--!strict
-- Ouverture d'un dossier de recrutement.
-- Rythme : dossier scellé (indice de rareté sur le sceau) → anticipation → révélation successive
-- PAYS (drapeau) → POSTE → CLUB → la fiche se retourne → le tampon frappe.
-- Les Épiques et plus ont un rythme plus lent et l'éclair ; toucher accélère, PASSER saute tout.
-- En ×5, les recrues sont révélées de la moins rare à la plus rare, puis récapitulées.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Countries = require(Config:WaitForChild("Countries"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local Techniques = require(Config:WaitForChild("Techniques"))
local Progression = require(Shared:WaitForChild("Progression"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local color = Theme.Color
local font = Theme.Font

export type Result = { playerId: string, rarity: Rarities.Rarity }
-- Cinématique 3D facultative pour la meilleure recrue (RecruitCinematic.play) : renvoie (passée, terminer).
export type Cinematic = (playerGui: PlayerGui, playerId: string) -> (boolean, () -> ())

local STAT_SHORT: { [PlayerStats.StatId]: string } = {
	kick = "FRA",
	body = "PHY",
	control = "CON",
	guard = "GAR",
	speed = "VIT",
	stamina = "END",
	guts = "CRA",
}

local CARD_W, CARD_H = 280, 400
local STAGE_W, STAGE_H = 340, 480

local BLINK = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local FLIP_IN = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLIP_OUT = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLIDE = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLIDE_OUT = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local function rank(rarity: Rarities.Rarity): number
	return table.find(Rarities.ORDER, rarity) :: number
end

local function isBig(rarity: Rarities.Rarity): boolean
	return rank(rarity) >= rank("Epic")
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

local function label(
	parent: Instance,
	text: string,
	textFont: Font,
	size: number,
	textColor: Color3?
): TextLabel
	local l = C.text({ text = text, font = textFont, size = size, color = textColor, parent = parent })
	return l
end

-- ─── Fiche joueur (taille fixe, pour pouvoir la « retourner ») ─────────────

type Card = {
	root: Frame,
	front: Frame,
	back: Frame,
	stamp: C.Stamp,
}

local function buildCard(parent: Instance, def: PlayerCatalog.PlayerDef, sealColor: Color3): Card
	local stats = Progression.computeStats(def.base, def.role, def.rarity, 1)
	local overall = Recruitment.overall(stats, def.role)
	local ink = Theme.rarityInk(def.rarity)

	local root = frame(parent, {
		Name = "PlayerCard",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		BackgroundTransparency = 1,
	})
	frame(root, {
		BackgroundColor3 = color.ink,
		Position = UDim2.fromOffset(Theme.SHADOW, Theme.SHADOW),
		Size = UDim2.fromScale(1, 1),
	})

	-- Dos : dossier parchemin scellé (Gala).
	-- ClipsDescendants : le contenu ne déborde pas pendant le retournement (la largeur passe par 0).
	local back = frame(root, {
		BackgroundColor3 = color.cream,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		ClipsDescendants = true,
	})
	C.corner(back, Theme.CORNER_CARD)
	local backInset = frame(back, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(5, 5),
		Size = UDim2.new(1, -10, 1, -10),
		ZIndex = 3,
	})
	C.corner(backInset, Theme.CORNER_CARD - 3)
	C.stroke(backInset, color.goldDeep, 1.2).Transparency = 0.25
	local backSeal = frame(back, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(70, 70),
		BackgroundColor3 = sealColor,
		ZIndex = 3,
	})
	local sealCorner = Instance.new("UICorner")
	sealCorner.CornerRadius = UDim.new(0.5, 0)
	sealCorner.Parent = backSeal
	C.stroke(backSeal, color.gold, 2)

	-- Face : carte de recrue Gala (dégradé de la rareté, filet or, étoiles).
	local front = frame(root, {
		BackgroundColor3 = if def.rarity == "Secret" then Theme.SECRET_BACKGROUND else color.night,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Visible = false,
		ClipsDescendants = true,
	})
	C.corner(front, Theme.CORNER_CARD)
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = 90
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(
			0,
			(if def.rarity == "Secret" then Theme.SECRET_BACKGROUND else color.night):Lerp(ink, 0.12)
		),
		ColorSequenceKeypoint.new(1, ink:Lerp(Color3.new(1, 1, 1), 0.08)),
	})
	gradient.Parent = front
	local inset = frame(front, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 3,
	})
	C.corner(inset, Theme.CORNER_CARD - 2)
	C.stroke(inset, color.gold, 1.5).Transparency = 0.1

	local band = frame(front, {
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.25,
		Position = UDim2.fromOffset(0, 14),
		Size = UDim2.new(1, 0, 0, 46),
		ZIndex = 3,
	})
	local role = label(band, Recruitment.ROLE_NAME[def.role], font.title, 22, color.text)
	role.Position = UDim2.fromOffset(18, 6)
	role.Size = UDim2.new(0.6, 0, 0, 0)
	local styleTag = label(band, Theme.STYLE_LABEL[def.style], font.uiBold, 13, color.gold)
	styleTag.AnchorPoint = Vector2.new(1, 0)
	styleTag.Position = UDim2.new(1, -18, 0, 13)
	styleTag.Size = UDim2.new(0.4, 0, 0, 0)
	styleTag.TextXAlignment = Enum.TextXAlignment.Right

	local ovr = label(front, tostring(overall), font.title, 72, color.text)
	ovr.Position = UDim2.fromOffset(18, 66)
	ovr.Size = UDim2.new(0, 110, 0, 0)
	local ovrCaption = label(front, "NOTE", font.ui, 13, color.dim)
	ovrCaption.Position = UDim2.fromOffset(20, 150)
	ovrCaption.Size = UDim2.new(0, 100, 0, 0)

	local name = label(front, def.displayName, font.title, 24, color.text)
	name.Position = UDim2.fromOffset(130, 74)
	name.Size = UDim2.new(1, -146, 0, 0)
	local stars = C.stars(front, Theme.RARITY_STARS[def.rarity], ink, 14)
	stars.Position = UDim2.fromOffset(130, 112)
	stars.ZIndex = 3
	local country = Countries.get(def.country)
	local originX = 130
	if country then
		local flag = C.flag(front, 24, 16)
		flag.frame.Position = UDim2.fromOffset(130, 148)
		flag.frame.ZIndex = 3
		flag.set(country.flag)
		originX = 162
	end
	local origin = label(front, def.origin, font.ui, 13, color.dim)
	origin.Position = UDim2.fromOffset(originX, 148)
	origin.Size = UDim2.new(1, -(originX + 16), 0, 0)

	frame(front, {
		BackgroundColor3 = color.gold,
		BackgroundTransparency = 0.3,
		Position = UDim2.fromOffset(18, 178),
		Size = UDim2.new(1, -36, 0, 1),
	})

	-- Grille des 7 stats (2 colonnes)
	local grid = frame(front, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(18, 190),
		Size = UDim2.new(1, -36, 0, 110),
	})
	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -6, 0, 24)
	gridLayout.CellPadding = UDim2.fromOffset(12, 4)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid
	for i, stat in PlayerStats.ORDER do
		local cell = frame(grid, { BackgroundTransparency = 1, LayoutOrder = i })
		local short = label(cell, STAT_SHORT[stat], font.ui, 13, color.dim)
		short.Size = UDim2.new(0.5, 0, 1, 0)
		short.AutomaticSize = Enum.AutomaticSize.None
		short.TextYAlignment = Enum.TextYAlignment.Center
		local value = label(cell, tostring(stats[stat]), font.uiBold, 20, color.text)
		value.AnchorPoint = Vector2.new(1, 0)
		value.Position = UDim2.fromScale(1, 0)
		value.Size = UDim2.new(0.5, 0, 1, 0)
		value.AutomaticSize = Enum.AutomaticSize.None
		value.TextXAlignment = Enum.TextXAlignment.Right
		value.TextYAlignment = Enum.TextYAlignment.Center
	end

	local first = def.learnset[1]
	local techniqueText = "Aucune super-technique"
	if first then
		local technique = Techniques.get(first.technique)
		if technique then
			techniqueText = if first.level <= 1
				then ("Technique : %s"):format(technique.displayName)
				else ("Apprend %s au niv. %d"):format(technique.displayName, first.level)
		end
	end
	local techniqueNote = label(front, techniqueText, font.subtitle, 17, color.gold)
	techniqueNote.Position = UDim2.fromOffset(18, 312)
	techniqueNote.Size = UDim2.new(1, -36, 0, 0)

	local stampHolder = frame(front, {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -16, 1, -14),
		Size = UDim2.fromOffset(150, 40),
		ZIndex = 4,
	})
	local stamp = C.stamp(stampHolder, 150)
	stamp.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	stamp.frame.Position = UDim2.fromScale(0.5, 0.5)
	stamp.set(Theme.RARITY_STAMP[def.rarity], ink)
	stamp.frame.Visible = false

	return { root = root, front = front, back = back, stamp = stamp }
end

-- ─── Séquence ──────────────────────────────────────────────────────────────

local PackOpening = {}

-- Bloque jusqu'à la fermeture par le joueur.
function PackOpening.play(playerGui: PlayerGui, results: { Result }, cinematic: Cinematic?)
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return rank(a.rarity) < rank(b.rarity)
	end)
	local best = sorted[#sorted]

	local gui = Instance.new("ScreenGui")
	gui.Name = "PackOpening"
	gui.DisplayOrder = 20
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.board,
		BackgroundTransparency = 1,
		Active = true,
	})
	TweenService:Create(backdrop, Theme.Tween.fade, { BackgroundTransparency = 0.08 }):Play()

	local stage = frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(STAGE_W, STAGE_H),
		BackgroundTransparency = 1,
		ZIndex = 2,
	})
	local stageScale = Instance.new("UIScale")
	stageScale.Parent = stage
	local function fitStage()
		local area = gui.AbsoluteSize
		stageScale.Scale = math.min(1, area.X * 0.95 / STAGE_W, area.Y * 0.92 / STAGE_H)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStage)
	fitStage()

	local flash = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.lightning,
		BackgroundTransparency = 1,
		ZIndex = 50,
	})
	local function flashOnce(strength: number)
		flash.BackgroundTransparency = 1 - strength
		TweenService:Create(flash, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
			:Play()
	end

	-- Toucher n'importe où = passer au temps suivant ; PASSER = tout sauter.
	local tapped = false
	local skipAll = false
	local catcher = Instance.new("TextButton")
	catcher.Size = UDim2.fromScale(1, 1)
	catcher.BackgroundTransparency = 1
	catcher.Text = ""
	catcher.ZIndex = 60
	catcher.Parent = gui
	catcher.Activated:Connect(function()
		tapped = true
	end)

	local skipSlot = frame(gui, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 64),
		Size = UDim2.fromOffset(120, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		ZIndex = 70,
	})
	local skipButton = C.button(skipSlot, "PASSER", color.ink, 1)
	skipButton.ZIndex = 71
	skipButton.Activated:Connect(function()
		skipAll = true
		tapped = true
	end)

	local hint = label(stage, "", font.hand, 20, color.paper)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.fromScale(0.5, 1)
	hint.TextXAlignment = Enum.TextXAlignment.Center
	hint.ZIndex = 5
	local blink = TweenService:Create(hint, BLINK, { TextTransparency = 0.6 })
	blink:Play()

	-- Attend `seconds` ou un toucher (renvoie true si touché).
	local function beat(seconds: number): boolean
		if skipAll then
			return true
		end
		tapped = false
		local start = os.clock()
		while os.clock() - start < seconds and not tapped do
			task.wait()
		end
		local wasTapped = tapped
		tapped = false
		return wasTapped
	end

	local function waitTap(prompt: string)
		if skipAll then
			return
		end
		hint.Text = prompt
		tapped = false
		while not tapped do
			task.wait()
		end
		tapped = false
		hint.Text = ""
	end

	-- 1. Dossier scellé
	local sealColor = if isBig(best.rarity) then Theme.rarityInk(best.rarity) else color.stampRed
	local envelopeHolder, envelope = C.paperCard(stage)
	envelopeHolder.AnchorPoint = Vector2.new(0.5, 0.5)
	envelopeHolder.Position = UDim2.fromScale(0.5, 0.42)
	envelopeHolder.Size = UDim2.new(0, 280, 0, 0)
	C.padding(envelope, 18, 18)
	local envelopeList = C.list(envelope, 8)
	envelopeList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	C.text({
		text = "DOSSIER DE RECRUTEMENT",
		font = font.uiBold,
		size = 13,
		color = color.goldDeep,
		align = Enum.TextXAlignment.Center,
		order = 1,
		parent = envelope,
	})
	C.text({
		text = ("×%d"):format(#sorted),
		font = font.display,
		size = 56,
		align = Enum.TextXAlignment.Center,
		order = 2,
		parent = envelope,
	})
	local seal =
		frame(envelope, { Size = UDim2.fromOffset(64, 64), BackgroundColor3 = sealColor, LayoutOrder = 3 })
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = seal
	C.stroke(seal, color.ink, 2)
	C.text({
		text = "CONFIDENTIEL — Bureau du coach",
		font = font.typewriter,
		size = 12,
		color = color.ink,
		align = Enum.TextXAlignment.Center,
		order = 4,
		parent = envelope,
	})
	C.popIn(envelopeHolder)

	-- Attente du premier toucher, avec un léger frémissement du dossier.
	if not skipAll then
		hint.Text = "Touchez pour ouvrir"
		tapped = false
		local lastShake = os.clock()
		while not tapped do
			if os.clock() - lastShake > 1.1 then
				C.shake(envelopeHolder, 2, 0.18)
				lastShake = os.clock()
			end
			task.wait()
		end
		tapped = false
		hint.Text = ""
	end

	-- 2. Anticipation puis ouverture
	if not skipAll then
		C.shake(envelopeHolder, if isBig(best.rarity) then 5 else 3, 0.45)
		beat(0.45)
		if isBig(best.rarity) then
			flashOnce(0.7)
		end
	end
	TweenService:Create(envelopeHolder, SLIDE_OUT, {
		Position = UDim2.new(0.5, 0, -0.6, 0),
		Rotation = 8,
	}):Play()
	beat(0.2)
	envelopeHolder:Destroy()

	-- 3. Révélations
	local function clue(caption: string, value: string, ink: Color3, hold: number, flagDef: Countries.Flag?)
		if skipAll then
			return
		end
		local plate = frame(gui, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(-0.6, 0.45),
			Size = UDim2.fromOffset(440, 96),
			BackgroundColor3 = color.night,
			BackgroundTransparency = 0.15,
			ZIndex = 10,
		})
		C.corner(plate, Theme.CORNER_SMALL)
		local plateScale = Instance.new("UIScale")
		plateScale.Scale = stageScale.Scale
		plateScale.Parent = plate
		C.stroke(plate, ink, 2)
		frame(plate, {
			BackgroundColor3 = ink,
			Position = UDim2.new(0, 0, 1, -8),
			Size = UDim2.new(1, 0, 0, 8),
			ZIndex = 11,
		})
		local textX = 24
		if flagDef then
			local flag = C.flag(plate, 72, 48)
			flag.frame.AnchorPoint = Vector2.new(0, 0.5)
			flag.frame.Position = UDim2.new(0, 22, 0.5, -4)
			flag.frame.Rotation = -2
			flag.frame.ZIndex = 11
			flag.set(flagDef)
			textX = 112
		end
		local cap = label(plate, caption, font.typewriter, 14, color.lightning)
		cap.Position = UDim2.fromOffset(textX, 10)
		cap.Size = UDim2.new(1, -(textX + 24), 0, 0)
		cap.ZIndex = 11
		local val = label(plate, value, font.display, 40, color.white)
		val.Position = UDim2.fromOffset(textX, 30)
		val.Size = UDim2.new(1, -(textX + 24), 0, 0)
		val.TextTruncate = Enum.TextTruncate.AtEnd
		val.TextWrapped = false
		val.ZIndex = 11

		TweenService:Create(plate, SLIDE, { Position = UDim2.fromScale(0.5, 0.45) }):Play()
		beat(hold)
		TweenService:Create(plate, SLIDE_OUT, { Position = UDim2.fromScale(1.6, 0.45) }):Play()
		beat(0.15)
		plate:Destroy()
	end

	local finishCinematic: (() -> ())? = nil
	for index, result in sorted do
		local def = PlayerCatalog.get(result.playerId)
		if def then
			local ink = Theme.rarityInk(def.rarity)
			local walkout = isBig(def.rarity) and not skipAll

			-- Meilleure recrue : révélation au stade (cinématique 3D), la fiche glisse ensuite par-dessus.
			local staged = false
			if cinematic and index == #sorted and not skipAll then
				gui.Enabled = false
				local ok, _, finish = pcall(cinematic, playerGui, result.playerId)
				gui.Enabled = true
				if ok and finish then
					staged = true
					finishCinematic = finish
					backdrop.BackgroundTransparency = 0.6
				end
			end

			-- Révélation successive : pays → poste → club, puis la fiche.
			if not skipAll and not staged then
				if walkout then
					flashOnce(0.5)
				end
				local hold = if walkout then 0.9 else 0.55
				local country = Countries.get(def.country)
				clue(
					"PAYS",
					if country then country.displayName else "Inconnu",
					ink,
					hold,
					if country then country.flag else nil
				)
				clue("POSTE", Recruitment.ROLE_NAME[def.role], ink, hold)
				clue("CLUB", def.origin, ink, hold)
			end

			if not skipAll then
				local card = buildCard(stage, def, if walkout then ink else color.stampRed)
				C.popIn(card.root)
				beat(if walkout then 0.35 else 0.15)

				-- Retournement
				local flipIn = TweenService:Create(card.root, FLIP_IN, { Size = UDim2.fromOffset(0, CARD_H) })
				flipIn:Play()
				flipIn.Completed:Wait()
				card.back.Visible = false
				card.front.Visible = true
				TweenService:Create(card.root, FLIP_OUT, { Size = UDim2.fromOffset(CARD_W, CARD_H) }):Play()
				beat(0.22)

				card.stamp.frame.Visible = true
				card.stamp.slam()
				task.delay(Theme.Tween.slam.Time, function()
					C.shake(card.root, if walkout then 5 else 3, 0.15)
					if walkout then
						flashOnce(0.35)
					end
				end)

				local last = index == #sorted
				waitTap(
					if last and #sorted == 1
						then "Ajouté à l'effectif · touchez pour fermer"
						else "Touchez pour continuer"
				)
				card.root:Destroy()
			end
			if finishCinematic then
				finishCinematic()
				finishCinematic = nil
				backdrop.BackgroundTransparency = 0.08
			end
		end
	end

	-- 4. Récapitulatif (×5 ou si le joueur a tout passé)
	blink:Cancel()
	if #sorted > 1 or skipAll then
		catcher.Visible = false
		skipSlot.Visible = false

		local summary = frame(gui, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(600, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			ZIndex = 20,
		})
		local summaryScale = Instance.new("UIScale")
		summaryScale.Parent = summary
		local summaryList = C.list(summary, 18)
		summaryList.HorizontalAlignment = Enum.HorizontalAlignment.Center
		local fitSummary = function()
			local area = gui.AbsoluteSize
			local natural = summary.AbsoluteSize / math.max(summaryScale.Scale, 0.01)
			if natural.X > 0 and natural.Y > 0 then
				summaryScale.Scale = math.min(1, area.X * 0.95 / natural.X, area.Y * 0.9 / natural.Y)
			end
		end

		C.text({
			text = "RECRUES AJOUTÉES À L'EFFECTIF",
			font = font.display,
			size = 26,
			color = color.paper,
			align = Enum.TextXAlignment.Center,
			order = 1,
			parent = summary,
		})

		local row = frame(summary, {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 150),
			LayoutOrder = 2,
		})
		local rowLayout = C.list(row, 12, true)
		rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center

		for i, result in sorted do
			local def = PlayerCatalog.get(result.playerId)
			if def then
				local ink = Theme.rarityInk(def.rarity)
				local stats = Progression.computeStats(def.base, def.role, def.rarity, 1)
				local mini = frame(row, {
					BackgroundColor3 = color.paper,
					Size = UDim2.fromOffset(104, 146),
					LayoutOrder = i,
				})
				C.stroke(mini, ink, 3)
				local top = frame(mini, { BackgroundColor3 = ink, Size = UDim2.new(1, 0, 0, 26) })
				local roleLabel = label(top, Recruitment.ROLE_NAME[def.role], font.label, 12, color.white)
				roleLabel.Size = UDim2.fromScale(1, 1)
				roleLabel.AutomaticSize = Enum.AutomaticSize.None
				roleLabel.TextXAlignment = Enum.TextXAlignment.Center
				roleLabel.TextYAlignment = Enum.TextYAlignment.Center
				local miniOvr =
					label(mini, tostring(Recruitment.overall(stats, def.role)), font.display, 34, color.ink)
				miniOvr.Position = UDim2.fromOffset(0, 30)
				miniOvr.TextXAlignment = Enum.TextXAlignment.Center
				local miniName = label(mini, def.displayName, font.label, 13, color.ink)
				miniName.Position = UDim2.fromOffset(6, 82)
				miniName.Size = UDim2.new(1, -12, 0, 0)
				miniName.TextXAlignment = Enum.TextXAlignment.Center
				local miniRarity = label(mini, Theme.RARITY_STAMP[def.rarity], font.typewriter, 11, ink)
				miniRarity.AnchorPoint = Vector2.new(0, 1)
				miniRarity.Position = UDim2.new(0, 0, 1, -6)
				miniRarity.TextXAlignment = Enum.TextXAlignment.Center
				C.popIn(mini)
			end
		end

		local buttonSlot = frame(summary, {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(240, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 3,
		})
		local continueButton = C.button(buttonSlot, "CONTINUER", color.signal, 1)

		summary:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitSummary)
		task.defer(fitSummary)

		local closed = false
		continueButton.Activated:Connect(function()
			closed = true
		end)
		while not closed do
			task.wait()
		end
	end

	TweenService:Create(backdrop, Theme.Tween.fade, { BackgroundTransparency = 1 }):Play()
	task.wait(Theme.Tween.fade.Time)
	gui:Destroy()
end

return PackOpening
