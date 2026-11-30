--!strict
-- Révélation d'un tirage de recrutement (charte Arène).
-- Renvoie true si le joueur a demandé « RECRUTER ×5 » depuis le récapitulatif (l'appelant relance le tirage).
-- Plus de dossier scellé, de sceau, d'indices 2D PAYS/POSTE/CLUB ni de carte qui se retourne : les indices sont
-- joués en 3D par RecruitCinematic. Ici, seul un bandeau de recrue (nom, poste, étoiles) et le récapitulatif.
-- ×1 : cinématique 3D puis bandeau. ×5 : défilé (RecruitParade) puis récapitulatif.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)

local color = Theme.Color
local font = Theme.Font

export type Result = { playerId: string, rarity: Rarities.Rarity, isNew: boolean?, level: number? }
-- packId : fond et bouton « RECRUTER ×5 » du récapitulatif ; canAgain = false le grise (solde insuffisant).
export type Options = { packId: string?, canAgain: boolean? }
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

function PackOpening.play(
	playerGui: PlayerGui,
	results: { Result },
	cinematic: Cinematic?,
	parade: Parade?,
	opts: Options?
): boolean
	local options: Options = opts or {}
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

	-- Bandeau Arène d'une recrue (×1, UI-002) : ruban penché à la couleur de rareté (nom, poste, étoiles), pastille de
	-- niveau orange, boutons CONTINUER (cyan) et RECRUTER À NOUVEAU (jaune). Renvoie true si « à nouveau ».
	local roleShort = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }
	-- `lifted` : la cinématique est encore affichée (REC-004), ses bandes cinéma mangent le bas de l'écran
	-- (20 % de la hauteur) ; le bandeau et ses boutons remontent au-dessus de la bande basse.
	local function announce(result: Result, allowAgain: boolean, lifted: boolean?): boolean
		local def = PlayerCatalog.get(result.playerId)
		if not def then
			return false
		end
		local glow = Theme.rarityGlow(def.rarity)
		local holder = frame(gui, {
			Name = "Announce",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -24),
			Size = UDim2.fromOffset(760, 190),
			ZIndex = 30,
		})
		local holderScale = Instance.new("UIScale")
		holderScale.Parent = holder
		local function fit()
			local area = gui.AbsoluteSize
			if area.Y > 0 then
				holderScale.Scale = math.min(math.clamp(area.Y / 720, 0.6, 1.5), area.X * 0.96 / 760)
				local lift = if lifted then area.Y * 0.2 + 12 else 0
				holder.Position = UDim2.new(0.5, 0, 1, -24 - lift)
			end
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()

		-- Ruban : nuit + dégradé de la rareté, filet de rareté en bas.
		local ribbon = C.slant(holder, Vector2.new(700, 96), color.night, 0.04)
		ribbon.frame.Position = UDim2.fromOffset(10, 0)
		local tint = Instance.new("Frame")
		tint.BorderSizePixel = 0
		tint.BackgroundColor3 = glow
		tint.Size = UDim2.fromScale(1, 1)
		tint.Parent = ribbon.body
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(0.35, 0.95)
		gradient.Parent = tint
		local line = frame(holder, {
			Position = UDim2.fromOffset(10, 93),
			Size = UDim2.fromOffset(720, 3),
			BackgroundColor3 = glow,
			ZIndex = 3,
		})
		line.Name = "Filet"

		local levelPill = frame(holder, {
			Position = UDim2.fromOffset(52, 18),
			Size = UDim2.fromOffset(62, 60),
			BackgroundColor3 = color.orange,
			ZIndex = 4,
		})
		local levelValue = C.text({
			text = tostring(result.level or 1),
			font = font.title,
			size = 28,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = levelPill,
		})
		levelValue.AutomaticSize = Enum.AutomaticSize.None
		levelValue.Size = UDim2.new(1, 0, 0, 40)
		levelValue.ZIndex = 5
		local levelTag = C.text({
			text = "NIV.",
			font = font.ui,
			size = 12,
			color = color.white,
			align = Enum.TextXAlignment.Center,
			parent = levelPill,
		})
		levelTag.AutomaticSize = Enum.AutomaticSize.None
		levelTag.Position = UDim2.fromOffset(0, 38)
		levelTag.Size = UDim2.new(1, 0, 0, 16)
		levelTag.ZIndex = 5

		local name = C.text({
			text = string.upper(def.displayName),
			font = font.title,
			size = 34,
			color = color.white,
			parent = holder,
		})
		name.AutomaticSize = Enum.AutomaticSize.None
		name.Position = UDim2.fromOffset(134, 12)
		name.Size = UDim2.fromOffset(560, 42)
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.ZIndex = 4
		local sub = C.text({
			text = ("%s · %s · %s"):format(
				roleShort[def.role] or Recruitment.ROLE_NAME[def.role],
				string.upper(Rarities.INFO[def.rarity].displayName),
				def.origin
			),
			font = font.ui,
			size = 14,
			color = color.dim,
			parent = holder,
		})
		sub.AutomaticSize = Enum.AutomaticSize.None
		sub.Position = UDim2.fromOffset(136, 56)
		sub.Size = UDim2.fromOffset(420, 20)
		sub.TextWrapped = false
		sub.TextTruncate = Enum.TextTruncate.AtEnd
		sub.ZIndex = 4
		local stars = C.stars(holder, Theme.RARITY_STARS[def.rarity], glow, 18, 0)
		stars.AnchorPoint = Vector2.new(1, 0)
		stars.Position = UDim2.fromOffset(700, 58)
		stars.ZIndex = 4

		local continueButton =
			C.pressButton(holder, Vector2.new(228, 64), color.cyan, color.cyanDeep, "CONTINUER")
		continueButton.frame.Position = UDim2.fromOffset(if allowAgain then 222 else 460, 114)
		local againButton =
			C.pressButton(holder, Vector2.new(236, 64), color.yellow, color.yellowDeep, "RECRUTER À NOUVEAU")
		againButton.frame.Position = UDim2.fromOffset(474, 114)
		againButton.frame.Visible = allowAgain
		C.popIn(holder)

		local done, again = false, false
		continueButton.button.Activated:Connect(function()
			done = true
		end)
		againButton.button.Activated:Connect(function()
			if againButton.button.Active then
				again = true
				done = true
			end
		end)
		while not done do
			task.wait()
		end
		holder:Destroy()
		return again
	end

	local again = false -- « recruter à nouveau » (bandeau ×1 ou récapitulatif ×5)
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
				local canAgainHere = #sorted == 1 and options.packId ~= nil and options.canAgain ~= false
				again = announce(result, canAgainHere, finishCinematic ~= nil) or again
				if finishCinematic then
					finishCinematic()
					backdrop.BackgroundTransparency = 0.08
				end
			end
		end
	end

	-- Récapitulatif ×5 (spec § 4, règles de rangées § 10).
	if #sorted > 1 then
		local L = Layout.attach(gui)
		local pack = if options.packId then RecruitPacks.BY_ID[options.packId] else nil
		local accent = if pack then Theme.Accent[pack.accent] or color.cyan else color.cyan

		-- Fond plein écran : image du pack (cover) + voile + halo couleur du pack.
		-- Il vit DANS le ScreenGui du pack (ZIndex 0) : le fond créé par `Layout` dans un ScreenGui séparé
		-- n'est pas composé sous le pack dans Studio (la couche du pack masque la couche du dessous).
		L.background.BackgroundTransparency = 1
		-- Barre Roblox au-dessus de la zone utile : le fond du récap la couvre aussi.
		local okTopbar, topbar = pcall(function()
			return GuiService.TopbarInset
		end)
		local safeInset = if okTopbar and typeof(topbar) == "Rect" then math.ceil(topbar.Max.Y) else 0
		local recapBackground = Instance.new("Frame")
		recapBackground.Name = "RecapBackground"
		recapBackground.BackgroundColor3 = color.abyss
		recapBackground.BorderSizePixel = 0
		recapBackground.Position = UDim2.fromOffset(0, -safeInset)
		recapBackground.Size = UDim2.new(1, 0, 1, safeInset)
		recapBackground.ZIndex = 0
		recapBackground.Parent = gui
		local imageId = if pack then UIImages.get(pack.image) else nil
		if imageId then
			local art = Instance.new("ImageLabel")
			art.Name = "Art"
			art.BackgroundTransparency = 1
			art.Size = UDim2.fromScale(1, 1)
			art.ScaleType = Enum.ScaleType.Crop
			art.Image = imageId
			art.Parent = recapBackground
		end
		-- Voile sombre marqué (maquette Arene_Recap5) : le décor derrière les cartes reste très atténué.
		frame(recapBackground, {
			Name = "Veil",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Color3.fromHex("03060F"),
			BackgroundTransparency = 0.2,
			ZIndex = 2,
		})
		-- Halo doux (sprite glow_radial) à la couleur du pack, comme la maquette Arene_Recap5 (pas de cercles durs).
		local glowId = UIImages.get("sprite_glow")
		if glowId then
			local halo = Instance.new("ImageLabel")
			halo.Name = "Halo"
			halo.BackgroundTransparency = 1
			halo.AnchorPoint = Vector2.new(0.5, 0.5)
			halo.Position = UDim2.fromScale(0.5, 0.53)
			halo.Size = UDim2.fromScale(1.3, 1.3)
			halo.Image = glowId
			halo.ImageColor3 = accent
			halo.ImageTransparency = 0.35
			halo.ZIndex = 3
			local aspect = Instance.new("UIAspectRatioConstraint")
			aspect.DominantAxis = Enum.DominantAxis.Height
			aspect.Parent = halo
			halo.Parent = recapBackground
		end
		backdrop.BackgroundTransparency = 1

		-- Bandeau-titre orange penché + filet cyan (TopLeft).
		local header = C.slant(L.groups.TopLeft, Vector2.new(640, 64), color.orange, 0)
		header.frame.Position = UDim2.fromOffset(-30, 40)
		local headerLabel = C.text({
			text = "RECRUES OBTENUES",
			font = font.title,
			size = 34,
			color = color.white,
			parent = header.frame,
		})
		headerLabel.AutomaticSize = Enum.AutomaticSize.None
		headerLabel.Position = UDim2.fromOffset(70, 0)
		headerLabel.Size = UDim2.fromOffset(560, 64)
		headerLabel.TextYAlignment = Enum.TextYAlignment.Center
		frame(L.groups.TopLeft, {
			Position = UDim2.fromOffset(0, 104),
			Size = UDim2.fromOffset(660, 3),
			BackgroundColor3 = color.cyan,
		})

		-- Cartes : rangée centrée (TopCenter). Tailles selon la largeur de référence (§ 10).
		local deck = frame(L.groups.TopCenter, {
			Name = "Deck",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 150),
		})
		local deckScale = Instance.new("UIScale")
		deckScale.Parent = deck

		-- Parallélogramme de pente libre (cartes : décalage haut 34 pour 300 de haut).
		local capLeft = UIImages.get("sprite_slant_left")
		local capRight = UIImages.get("sprite_slant_right")
		local function shape(
			parent: Instance,
			w: number,
			h: number,
			skew: number,
			tint: Color3,
			transparency: number,
			zIndex: number,
			gradient: NumberSequence?
		): Frame
			local holder = frame(parent, {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(w + skew, h),
				ZIndex = zIndex,
			})
			local function addGradient(target: GuiObject)
				if gradient then
					local g = Instance.new("UIGradient")
					g.Rotation = 90
					g.Transparency = gradient
					g.Parent = target
				end
			end
			local body = frame(holder, {
				Position = UDim2.fromOffset(if capLeft then skew else 0, 0),
				Size = UDim2.fromOffset(if capLeft then w - skew else w + skew, h),
				BackgroundColor3 = tint,
				BackgroundTransparency = transparency,
				ZIndex = zIndex,
			})
			addGradient(body)
			if capLeft and capRight then
				for side, id in { capLeft, capRight } do
					local cap = Instance.new("ImageLabel")
					cap.BackgroundTransparency = 1
					cap.ScaleType = Enum.ScaleType.Stretch
					cap.Image = id
					cap.ImageColor3 = tint
					cap.ImageTransparency = transparency
					cap.Size = UDim2.fromOffset(skew, h)
					cap.Position = UDim2.fromOffset(if side == 1 then 0 else w, 0)
					cap.ZIndex = zIndex
					cap.Parent = holder
					addGradient(cap)
				end
			end
			return holder
		end

		local roleCode = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }
		local featuredId = UIImages.get("featured_recruit")
		local cards: { Frame } = {}

		local function buildDeck()
			for _, card in cards do
				card:Destroy()
			end
			table.clear(cards)
			local twoRows = L.width < 900
			local small = L.width < 1180
			-- Maquette Arene_Recap5 : cartes 190×300 (160×252 sur écran étroit), écart 12.
			local w = if small then 160 else 190
			local h = if small then 252 else 300
			local step = w + 12
			local skew = math.floor(34 * h / 300)
			local perRow = if twoRows then 3 else #sorted
			local rows = math.ceil(#sorted / perRow)
			deck.Size =
				UDim2.fromOffset((math.min(perRow, #sorted) - 1) * step + w + skew, rows * (h + 34) - 34)
			deckScale.Scale = if twoRows then 0.82 else 1

			for index, result in sorted do
				local def = PlayerCatalog.get(result.playerId)
				if not def then
					continue
				end
				local row = math.floor((index - 1) / perRow)
				local col = (index - 1) % perRow
				local inRow = math.min(perRow, #sorted - row * perRow)
				-- Rangée incomplète (3 + 2) : centrée sous la première.
				local rowOffset = (math.min(perRow, #sorted) - inRow) * step / 2
				local glow = Theme.rarityGlow(def.rarity)
				local card = frame(deck, {
					Name = "Card" .. index,
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(rowOffset + col * step, row * (h + 34)),
					Size = UDim2.fromOffset(w + skew, h),
					ZIndex = 2,
				})
				table.insert(cards, card)
				local content = frame(card, {
					Name = "Content",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 2,
				})
				-- Ombre (+8), contour blanc 2 px, fond nuit, dégradé de rareté (0,65 → 0), voile nuit 0,75.
				shape(content, w, h, skew, Color3.new(0, 0, 0), 0.55, 1).Position = UDim2.fromOffset(8, 8)
				shape(content, w + 4, h + 4, skew, color.white, 0, 1).Position = UDim2.fromOffset(-2, -2)
				shape(content, w, h, skew, color.night, 0, 2)
				shape(
					content,
					w,
					h,
					skew,
					glow,
					0,
					3,
					NumberSequence.new({
						NumberSequenceKeypoint.new(0, 0.65),
						NumberSequenceKeypoint.new(1, 0),
					})
				)
				shape(content, w, h, skew, color.night, 0.75, 4)
				-- Recrue (vue provisoire : `featured_recruit` en attendant les vraies vues par joueur).
				if featuredId then
					local view = Instance.new("ImageLabel")
					view.Name = "View"
					view.BackgroundTransparency = 1
					view.Image = featuredId
					view.ScaleType = Enum.ScaleType.Fit
					view.Position = UDim2.fromOffset(10 + skew / 2, math.floor(30 * h / 300))
					view.Size = UDim2.fromOffset(w - 20, math.floor(240 * h / 300))
					view.ZIndex = 5
					view.Parent = content
				end
				-- Bas de carte abyss 0,15 sur 70 px (décalage 16).
				local foot = shape(content, w, 70, 16, color.abyss, 0.15, 6)
				foot.Position = UDim2.fromOffset(0, h - 70)
				-- Pastille de niveau penchée orange (nombre 900i 18), « NIV. » sous la pastille, à l'extérieur.
				local levelPill = C.slant(content, Vector2.new(56, 32), color.orange, 0, 7)
				levelPill.frame.Name = "Level"
				levelPill.frame.Position = UDim2.fromOffset(skew + 10, 8)
				levelPill.frame.ZIndex = 7
				local levelValue = C.text({
					text = tostring(result.level or 1),
					font = font.title,
					size = 18,
					color = color.white,
					align = Enum.TextXAlignment.Center,
					parent = levelPill.frame,
				})
				levelValue.AutomaticSize = Enum.AutomaticSize.None
				levelValue.Size = UDim2.new(1, 0, 1, 0)
				levelValue.TextYAlignment = Enum.TextYAlignment.Center
				levelValue.ZIndex = 8
				local levelTag = C.text({
					text = "NIV.",
					font = font.title,
					size = 10,
					color = color.white,
					align = Enum.TextXAlignment.Left,
					parent = content,
				})
				levelTag.AutomaticSize = Enum.AutomaticSize.None
				levelTag.Position = UDim2.fromOffset(skew + 12, 42)
				levelTag.Size = UDim2.fromOffset(48, 14)
				levelTag.ZIndex = 8
				local levelScale = Instance.new("UIScale")
				levelScale.Parent = levelPill.frame
				-- Pastille de poste (couleur de rareté), code nuit 13.
				local rolePill = frame(content, {
					Name = "Role",
					Position = UDim2.fromOffset(skew + w - 56 - skew / 2, 12),
					Size = UDim2.fromOffset(54, 24),
					BackgroundColor3 = glow,
					ZIndex = 7,
				})
				local roleLabel = C.text({
					text = roleCode[def.role] or def.role,
					font = font.title,
					size = 13,
					color = color.night,
					align = Enum.TextXAlignment.Center,
					parent = rolePill,
				})
				roleLabel.AutomaticSize = Enum.AutomaticSize.None
				roleLabel.Size = UDim2.fromScale(1, 1)
				roleLabel.TextYAlignment = Enum.TextYAlignment.Center
				roleLabel.ZIndex = 8
				-- Nom blanc 16 et étoiles.
				local nameLabel = C.text({
					text = string.upper(def.displayName),
					font = font.title,
					size = if small then 14 else 16,
					color = color.white,
					parent = content,
				})
				nameLabel.AutomaticSize = Enum.AutomaticSize.None
				nameLabel.Position = UDim2.fromOffset(16, h - 46)
				nameLabel.Size = UDim2.fromOffset(w - 16, 20)
				nameLabel.TextWrapped = false
				nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
				nameLabel.ZIndex = 8
				local stars = C.stars(content, Theme.RARITY_STARS[def.rarity], glow, 17, 0)
				stars.Position = UDim2.fromOffset(18, h - 26)
				stars.ZIndex = 8
				-- Étoiles = sprites (ImageLabel) ; on anime leur `ImageTransparency` une à une.
				for _, star in stars:GetChildren() do
					if star:IsA("ImageLabel") then
						star.ZIndex = 8
						star.ImageTransparency = 1
					elseif star:IsA("TextLabel") then
						star.ZIndex = 8
						star.TextTransparency = 1
					end
				end
				-- « NOUVEAU » seulement pour une recrue absente de l'effectif avant ce tirage.
				-- Ruban plat et penché (pas incliné) : parallélogramme rouge, texte horizontal (maquette).
				if result.isNew then
					local badge = shape(content, 120, 26, 8, color.red, 0, 9)
					badge.Name = "New"
					badge.Position = UDim2.fromOffset(30, -22)
					badge.ZIndex = 9
					local badgeLabel = C.text({
						text = "NOUVEAU",
						font = font.title,
						size = 13,
						color = color.white,
						align = Enum.TextXAlignment.Center,
						parent = badge,
					})
					badgeLabel.AutomaticSize = Enum.AutomaticSize.None
					badgeLabel.Position = UDim2.fromOffset(4, 0)
					badgeLabel.Size = UDim2.new(1, -8, 1, 0)
					badgeLabel.TextYAlignment = Enum.TextYAlignment.Center
					badgeLabel.ZIndex = 10
				end

				-- Entrée : de gauche à droite (80 ms), +60 px et −8° → 0 (0,3 s Back Out),
				-- la pastille de niveau « tape » (1,4 → 1), puis les étoiles une à une (80 ms).
				local delay = (index - 1) * 0.08
				content.Position = UDim2.fromOffset(60, 0)
				content.Rotation = -8
				content.Visible = Theme.reducedMotion
				task.delay(delay, function()
					content.Visible = true
					Theme.tween(
						content,
						Theme.Tween.featured,
						{ Position = UDim2.fromOffset(0, 0), Rotation = 0 }
					)
					task.wait(if Theme.reducedMotion then 0 else 0.25)
					levelScale.Scale = 1.4
					Theme.tween(levelScale, Theme.Tween.bounce, { Scale = 1 })
					for _, star in stars:GetChildren() do
						if star:IsA("ImageLabel") then
							Theme.tween(star, Theme.Tween.fade, { ImageTransparency = 0 })
							task.wait(if Theme.reducedMotion then 0 else 0.08)
						elseif star:IsA("TextLabel") then
							Theme.tween(star, Theme.Tween.fade, { TextTransparency = 0 })
							task.wait(if Theme.reducedMotion then 0 else 0.08)
						end
					end
				end)
			end
		end
		buildDeck()
		local lastSmall, lastTwoRows = L.width < 1180, L.width < 900
		L.onChanged(function()
			local small, twoRows = L.width < 1180, L.width < 900
			if small ~= lastSmall or twoRows ~= lastTwoRows then
				lastSmall, lastTwoRows = small, twoRows
				buildDeck()
			end
		end)

		-- Boutons aux places de la bannière (BottomRight) : CONTINUER (cyan) et RECRUTER ×5 (jaune).
		local buttons = frame(L.groups.BottomRight, {
			Name = "Buttons",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(1, 1),
			Size = UDim2.fromOffset(1280, 720),
		})
		-- Maquette Arene_Recap5 : boutons 247×69, double chevron, coût à l'étoile (sprite).
		local continueButton =
			C.pressButton(buttons, Vector2.new(247, 69), color.cyan, color.cyanDeep, "CONTINUER")
		continueButton.frame.Position = UDim2.fromOffset(724, 616)
		local againButton =
			C.pressButton(buttons, Vector2.new(247, 69), color.yellow, color.yellowDeep, "RECRUTER ×5")
		againButton.frame.Position = UDim2.fromOffset(990, 616)
		if pack then
			againButton.setStarCost(C.thousands(pack.cost.multi))
		end
		againButton.setEnabled(options.packId ~= nil and options.canAgain ~= false)

		local closed = false
		continueButton.button.Activated:Connect(function()
			closed = true
		end)
		againButton.button.Activated:Connect(function()
			if againButton.button.Active then
				again = true
				closed = true
			end
		end)
		while not closed do
			task.wait()
		end
	end

	backdrop.BackgroundTransparency = 1
	gui:Destroy()
	return again
end

return PackOpening
