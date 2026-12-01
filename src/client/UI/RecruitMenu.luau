--!strict
-- Écran « Recrutement » — charte Arène v4, mesures de assets/blender/PROMPT_Studio_Arene.md § 2 (1280×720).
-- Plein écran illustré (stade/pack), grand panneau diagonal à la couleur du pack, en-tête penché, onglets,
-- colonne d'info avec lignes de rareté, boutons physiques cyan (×1) / jaune (×5), plaque « recrue vedette ».
-- Mise en page responsive (Layout, § 10) : couches en px de maquette 1280×720 accrochées aux bords des groupes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)

local COMPACT_BELOW = 1240
-- Pastilles de touche → icônes sur écran tactile sans clavier (§ 10).
local TOUCH_ICON: { [string]: string } = { B = "←", Y = "i", X = "≡" }

local color = Theme.Color
local font = Theme.Font

export type Screen = {
	open: (profile: any) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	setBusy: (busy: boolean) -> (),
	oneButton: TextButton,
	fiveButton: TextButton,
	onPull: (callback: (packId: string, count: number) -> ()) -> (),
	onRobux: (callback: (packId: string, count: number) -> ()) -> (),
	onClosed: (callback: () -> ()) -> (),
}

local RecruitMenu = {}

-- Noms courts d'onglets (spec § 2.7).
local TAB_SHORT: { [string]: string } = {
	tilleuls = "TILLEULS",
	elite = "ÉLITE",
	tournoi = "TOURNOI",
	cible = "CIBLÉ",
}

-- Majuscules avec accents (string.upper ne traite que l'ASCII).
local function upper(text: string): string
	local mapped = text:gsub("é", "É")
		:gsub("è", "È")
		:gsub("ê", "Ê")
		:gsub("à", "À")
		:gsub("ç", "Ç")
		:gsub("ô", "Ô")
		:gsub("î", "Î")
	return string.upper(mapped)
end

local function thousands(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

local function rateText(rate: number): string
	local text = ("%g"):format(rate)
	return (text:gsub("%.", ",")) .. "%"
end

local function tierRank(id: string): number
	for i, tier in Notoriety.TIERS do
		if tier.id == id then
			return i
		end
	end
	return math.huge
end

local function packUnlocked(profile: any, pack: RecruitPacks.Pack): boolean
	if not pack.requiredTier then
		return true
	end
	local lifetime = if profile and type(profile.notorietyLifetime) == "number"
		then profile.notorietyLifetime
		else 0
	local current = Notoriety.getTier(lifetime)
	return tierRank(current.id) >= tierRank(pack.requiredTier)
end

local function clearChildren(instance: Instance)
	for _, child in instance:GetChildren() do
		child:Destroy()
	end
end

local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	fill: Color3?,
	transparency: number?
): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = fill or color.night
	f.BackgroundTransparency = transparency or 0
	f.Parent = parent
	return f
end

local function label(
	parent: Instance,
	text: string,
	textFont: Font,
	size: number,
	tint: Color3,
	x: number,
	y: number,
	w: number,
	h: number,
	align: Enum.TextXAlignment?
): TextLabel
	local l =
		C.text({ text = text, font = textFont, size = size, color = tint, align = align, parent = parent })
	l.AutomaticSize = Enum.AutomaticSize.None
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = false
	l.TextTruncate = Enum.TextTruncate.AtEnd
	return l
end

-- Lueur : sprite radial blanc teinté si téléversé, sinon disque doux.
local function halo(
	parent: Instance,
	cx: number,
	cy: number,
	diameter: number,
	tint: Color3,
	transparency: number
): GuiObject
	local id = UIImages.get("sprite_glow")
	if not id then
		-- Pas de sprite : aucun halo plutôt qu'un disque dur (spec).
		local empty = Instance.new("Frame")
		empty.BackgroundTransparency = 1
		empty.Size = UDim2.fromOffset(0, 0)
		empty.Parent = parent
		return empty
	end
	if id then
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Size = UDim2.fromOffset(diameter, diameter)
		img.Position = UDim2.fromOffset(cx - diameter / 2, cy - diameter / 2)
		img.Image = id
		img.ImageColor3 = tint
		img.ImageTransparency = transparency
		img.ZIndex = 1
		img.Parent = parent
		return img
	end
	local disc = box(parent, cx - diameter / 2, cy - diameter / 2, diameter, diameter, tint, transparency)
	C.corner(disc, diameter / 2)
	return disc
end

function RecruitMenu.mount(playerGui: PlayerGui): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "RecruitMenu"
	gui.DisplayOrder = 22
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	-- Mise en page responsive (§ 10, UI-006) : chaque couche garde ses coordonnées de maquette (1280×720) mais
	-- est accrochée au bord de son groupe ; la largeur en plus d'un écran large s'ajoute au milieu.
	-- Seuil compact à 1240 (et non 1340) : le 16:9 (1280 de réf.) doit rester la maquette telle quelle.
	local L = Layout.attach(gui, { compactBelow = COMPACT_BELOW })
	L.background.BackgroundColor3 = color.abyss
	L.background.BackgroundTransparency = 0
	local groups = L.groups
	-- Ordre d'affichage entre groupes : le fond diagonal et la colonne (Left) sous le reste.
	for name, group in groups do
		group.ZIndex = if name == "Left" then 1 else 2
	end

	-- Couche 1280×720 accrochée au coin `anchor` d'un groupe.
	local function layer(group: Layout.GroupName, name: string, zIndex: number?): Frame
		local frame = box(groups[group], 0, 0, 1280, 720, nil, 1)
		frame.Name = name
		local anchor = groups[group].AnchorPoint
		frame.AnchorPoint = anchor
		frame.Position = UDim2.fromScale(anchor.X, anchor.Y)
		frame.ZIndex = zIndex or 1
		return frame
	end

	-- ─── Fond plein écran (non mis à l'échelle) : image « cover » + voile ─────
	local cover = box(L.background, 0, 0, 1280, 720, nil, 1)
	cover.Name = "Cover"
	cover.AnchorPoint = Vector2.new(0.5, 0.5)
	cover.Position = UDim2.fromScale(0.5, 0.5)
	cover.ClipsDescendants = false
	local coverScale = Instance.new("UIScale")
	coverScale.Parent = cover
	local artLayer = box(cover, 0, 0, 1280, 720, color.night)
	artLayer.Name = "Art"
	local veil = box(L.background, 0, 0, 0, 0, color.abyss, 0.7)
	veil.Name = "Veil"
	veil.Size = UDim2.fromScale(1, 1)
	veil.ZIndex = 2

	-- ─── Panneau diagonal (Left) et bandeau bas (BottomLeft, étiré sur toute la largeur) ──
	local panelLayer = layer("Left", "Panel", 1)
	local bandLayer = layer("BottomLeft", "Band", 1)

	-- Barre Roblox (menu/chat/micro) : l'en-tête, les onglets et les monnaies démarrent sous elle.
	local topInset = 14
	local function computeTopInset(): number
		local ok, topbar = pcall(function()
			return GuiService.TopbarInset
		end)
		local bottom = if ok and typeof(topbar) == "Rect" then topbar.Max.Y else 58
		-- Hauteur déjà retirée en haut par les insets = écart entre le fond plein écran et la zone de sécurité.
		local removed = L.background.AbsoluteSize.Y - gui.AbsoluteSize.Y
		local below = (bottom - removed) / L.scale
		return math.max(14, math.ceil(below + 6))
	end

	-- ─── En-tête penché (§ 2.6) ───────────────────────────────────────────
	local headerHolder = box(groups.TopLeft, -30, topInset, 470, 66, nil, 1)
	headerHolder.Name = "Header"
	local headerSlant = C.slant(headerHolder, Vector2.new(470, 66), color.night, 0.05)
	headerSlant.frame.Position = UDim2.fromOffset(0, 0)
	box(headerHolder, 0, 0, 92, 66, color.orange)
	-- Étoile = icône de la Notoriété (tuile magenta), repli sur l'étoile générique.
	local headerStarId = UIImages.get("currency_notoriety") or UIImages.get("sprite_star")
	if headerStarId then
		local star = Instance.new("ImageLabel")
		star.Name = "Star"
		star.BackgroundTransparency = 1
		star.Image = headerStarId
		star.ImageColor3 = color.white
		star.ScaleType = Enum.ScaleType.Fit
		star.Size = UDim2.fromOffset(42, 42)
		star.Position = UDim2.fromOffset(25, 12)
		star.ZIndex = 2
		star.Parent = headerHolder
	end
	label(headerHolder, "RECRUTEMENT", font.title, 32, color.white, 106, 0, 340, 66)
	box(headerHolder, 0, 63, 480, 3, color.cyan)

	-- ─── Onglets (§ 2.7) : centrés ; en compact, rangée défilante entre l'en-tête et les monnaies ──
	local tabsCentered = layer("TopCenter", "Tabs", 1)
	local tabsScroll = Instance.new("ScrollingFrame")
	tabsScroll.Name = "TabsScroll"
	tabsScroll.BackgroundTransparency = 1
	tabsScroll.BorderSizePixel = 0
	tabsScroll.ScrollingDirection = Enum.ScrollingDirection.X
	tabsScroll.ScrollBarThickness = 0
	tabsScroll.AutomaticCanvasSize = Enum.AutomaticSize.None
	tabsScroll.Visible = false
	tabsScroll.Parent = groups.TopLeft
	local tabsLayer: GuiObject = tabsCentered

	-- ─── Monnaies (§ 2.8, § 9) : de droite à gauche Notoriété, Prestige ; empilées en compact ──
	local walletLayer = layer("TopRight", "Wallet", 1)
	local notorietyCapsule = C.currency(walletLayer, "notoriety", 0)
	local prestigeCapsule = C.currency(walletLayer, "prestige", 0)

	-- ─── Vedette (Left, recentrée dans l'espace libre) puis colonne d'info (Left, au-dessus) ──
	local featuredLayer = layer("Left", "Featured", 2)
	local infoLayer = layer("Left", "Info", 3)

	-- ─── Plaque « recrue vedette » (Right) ──────────────────────────────────
	local plateLayer = layer("Right", "Plate", 1)

	-- ─── Garantie + boutons secondaires (BottomLeft, au-dessus du bandeau) ──
	local guaranteeLayer = layer("BottomLeft", "Guarantee", 2)
	local secondaryLayer = layer("BottomLeft", "Secondary", 3)

	-- ─── Boutons principaux (§ 2.13, BottomRight) ──────────────────────────
	local primaryLayer = layer("BottomRight", "Primary", 1)

	-- ─── Fenêtres (détails, historique) : zone utile entière, à l'échelle ──
	local overlay = box(gui, 0, 0, 1280, 720, nil, 1)
	overlay.Name = "Overlay"
	overlay.AnchorPoint = Vector2.new(0.5, 0.5)
	overlay.Position = UDim2.fromScale(0.5, 0.5)
	overlay.ZIndex = 10
	local overlayScale = Instance.new("UIScale")
	overlayScale.Parent = overlay
	local root = overlay

	-- Cibles tactiles (§ 10) : hauteur réelle minimale ; la zone cliquable (invisible) grandit autour du visuel.
	local MIN_TARGET_PX, MIN_PRIMARY_PX = 48, 56
	local touchTargets: { [GuiObject]: number } = {}
	local baseRects: { [GuiObject]: { y: number, h: number } } = {}
	local function applyTouchTargets()
		for target, minPx in touchTargets do
			local base = baseRects[target]
			if not base then
				base = { y = target.Position.Y.Offset, h = target.Size.Y.Offset }
				baseRects[target] = base
			end
			local h = math.max(base.h, minPx / L.scale)
			target.Size = UDim2.new(target.Size.X, UDim.new(0, h))
			target.Position = UDim2.new(target.Position.X, UDim.new(0, base.y - (h - base.h) / 2))
		end
	end

	type PackButton = {
		button: TextButton,
		setAction: (text: string) -> (),
		setCost: (text: string) -> (),
		setEnabled: (enabled: boolean) -> (),
		setBadge: (text: string?) -> (),
	}

	-- Bouton principal « physique » : tranche + face penchée + chevrons + libellé/coût.
	local function pressButton(
		x: number,
		y: number,
		w: number,
		h: number,
		faceColor: Color3,
		deepColor: Color3,
		action: string,
		order: number
	): PackButton
		local skew = math.max(1, math.floor(h * Theme.SKEW))
		local edge = C.slant(primaryLayer, Vector2.new(w, h), deepColor, 0, order)
		edge.frame.Position = UDim2.fromOffset(x, y + 6)
		local face = C.slant(primaryLayer, Vector2.new(w, h), faceColor, 0, order + 1)
		face.frame.Position = UDim2.fromOffset(x, y)
		local faceFrame = face.frame
		-- Reflet blanc sur la moitié haute, dans le corps seulement (sinon un bloc gris dépasse de l'embout).
		local shine = box(face.body, 0, 0, face.body.Size.X.Offset, math.floor(h * 0.45), color.white, 0.72)
		shine.ZIndex = 3
		-- Double chevron « » : deux sprites de 22 px (maquettes Arene_*).
		local chevronId = UIImages.get("sprite_chevron")
		if chevronId then
			for index, cx in { 16, 30 } do
				local chevron = Instance.new("ImageLabel")
				chevron.Name = "Chevron" .. index
				chevron.BackgroundTransparency = 1
				chevron.Image = chevronId
				chevron.ImageColor3 = color.night
				chevron.AnchorPoint = Vector2.new(0, 0.5)
				chevron.Position = UDim2.new(0, cx, 0.5, 0)
				chevron.Size = UDim2.fromOffset(22, 22)
				chevron.ZIndex = 4
				chevron.Parent = faceFrame
			end
		else
			label(faceFrame, "››", font.title, 24, color.night, 18, 0, 30, h)
		end
		local actionLabel =
			label(faceFrame, upper(action), font.title, 22, color.night, 46, h * 0.28, w - 58, 26)
		actionLabel.TextXAlignment = Enum.TextXAlignment.Center
		-- Coût en étoile : sprite `star.png` + nombre 900i 16 (jamais le glyphe « ★ »), centrés.
		local costHolder = Instance.new("Frame")
		costHolder.Name = "Cost"
		costHolder.BackgroundTransparency = 1
		costHolder.AnchorPoint = Vector2.new(0.5, 0)
		costHolder.Position = UDim2.fromOffset((skew + w) / 2, math.floor(h * 0.64))
		costHolder.Size = UDim2.fromOffset(130, 22)
		costHolder.ZIndex = 4
		costHolder.Parent = faceFrame
		local costList = Instance.new("UIListLayout")
		costList.FillDirection = Enum.FillDirection.Horizontal
		costList.HorizontalAlignment = Enum.HorizontalAlignment.Center
		costList.VerticalAlignment = Enum.VerticalAlignment.Center
		costList.Padding = UDim.new(0, 5)
		costList.Parent = costHolder
		local costStar = Instance.new("ImageLabel")
		costStar.Name = "Star"
		costStar.BackgroundTransparency = 1
		costStar.Image = UIImages.get("currency_notoriety") or UIImages.get("sprite_star") or ""
		costStar.ImageColor3 = color.night
		costStar.ScaleType = Enum.ScaleType.Fit
		costStar.Size = UDim2.fromOffset(15, 15)
		costStar.ZIndex = 5
		costStar.Parent = costHolder
		local costLabel = label(costHolder, "", font.title, 16, color.night, 0, 0, 0, 22)
		costLabel.AutomaticSize = Enum.AutomaticSize.X
		costLabel.TextYAlignment = Enum.TextYAlignment.Center
		costLabel.ZIndex = 5
		local badge = box(faceFrame, w - 40, -14, 70, 24, color.red)
		badge.Rotation = -6
		badge.Visible = false
		badge.ZIndex = 5
		local badgeLabel =
			label(badge, "", font.title, 13, color.white, 0, 0, 70, 24, Enum.TextXAlignment.Center)
		local button = Instance.new("TextButton")
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundTransparency = 1
		button.Size = UDim2.fromOffset(w, h)
		button.Position = UDim2.fromOffset(x, y)
		button.ZIndex = 6
		button.Parent = primaryLayer
		touchTargets[button] = MIN_PRIMARY_PX
		local scaleBtn = Instance.new("UIScale")
		scaleBtn.Parent = faceFrame
		button.MouseEnter:Connect(function()
			if button.Active then
				face.setColor(Theme.lighten(faceColor, 0.06))
			end
		end)
		button.MouseLeave:Connect(function()
			face.setColor(faceColor)
			Theme.tween(scaleBtn, Theme.Tween.pressUp, { Scale = 1 })
		end)
		button.MouseButton1Down:Connect(function()
			if button.Active then
				Theme.tween(scaleBtn, Theme.Tween.pressDown, { Scale = 0.97 })
			end
		end)
		button.MouseButton1Up:Connect(function()
			Theme.tween(scaleBtn, Theme.Tween.pressUp, { Scale = 1 })
		end)
		return {
			button = button,
			setAction = function(text)
				actionLabel.Text = upper(text)
			end,
			setCost = function(text)
				costLabel.Text = text
			end,
			setEnabled = function(enabled)
				button.Active = enabled
				button.Interactable = enabled
				face.setColor(if enabled then faceColor else color.nightLight)
				actionLabel.TextTransparency = if enabled then 0 else 0.5
				costLabel.TextTransparency = if enabled then 0 else 0.5
				costStar.ImageTransparency = if enabled then 0 else 0.5
			end,
			setBadge = function(text)
				badge.Visible = text ~= nil
				badgeLabel.Text = text or ""
			end,
		}
	end

	local single = pressButton(724, 616, 247, 69, color.cyan, color.cyanDeep, "Recruter ×1", 1)
	local multi = pressButton(990, 616, 247, 69, color.yellow, color.yellowDeep, "Recruter ×5", 3)
	multi.setBadge("-10%")

	-- Ligne « AUSSI EN ROBUX … » (cliquable : ouvre l'achat Robux du pack).
	-- Se termine avant la pastille « -10% » du bouton ×5 (x 1182) pour ne pas la chevaucher.
	local robuxNote =
		label(primaryLayer, "", font.title, 12, color.dim, 724, 600, 446, 16, Enum.TextXAlignment.Right)
	robuxNote.ZIndex = 7
	local robuxHit = Instance.new("TextButton")
	robuxHit.Text = ""
	robuxHit.AutoButtonColor = false
	robuxHit.BackgroundTransparency = 1
	robuxHit.Position = UDim2.fromOffset(724, 597)
	robuxHit.Size = UDim2.fromOffset(446, 22)
	robuxHit.ZIndex = 7
	robuxHit.Parent = primaryLayer

	-- Pastilles de touche : uniquement sur tactile (icône) ou sur console (manette seule, sans clavier).
	-- Studio/PC signale souvent une manette « activée » : avec un clavier présent, on n'affiche rien.
	local showChip = L.touchOnly or (UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled)
	local chipLabels: { [TextLabel]: string } = {}
	local function secondary(x: number, y: number, w: number, key: string, text: string): TextButton
		-- Contour clair 1,5 px (transparence 0,6), penché : un slant blanc un peu plus grand sous le bouton.
		local outline = C.slant(secondaryLayer, Vector2.new(w + 3, 41 + 3), color.white, 0.6)
		outline.frame.Position = UDim2.fromOffset(x - 1.5, y - 1.5)
		outline.frame.ZIndex = 1
		local slant = C.slant(secondaryLayer, Vector2.new(w, 41), color.abyss, 0.15)
		slant.frame.Position = UDim2.fromOffset(x, y)
		slant.frame.ZIndex = 2
		if showChip then
			local chip = box(slant.frame, 14, 10, 20, 20, color.white)
			C.corner(chip, 10)
			local chipLabel =
				label(chip, key, font.title, 12, color.night, 0, 0, 20, 20, Enum.TextXAlignment.Center)
			chipLabels[chipLabel] = key
			label(slant.frame, upper(text), font.title, 15, color.white, 44, 0, w - 52, 41)
		else
			label(
				slant.frame,
				upper(text),
				font.title,
				15,
				color.white,
				0,
				0,
				w,
				41,
				Enum.TextXAlignment.Center
			)
		end
		local button = Instance.new("TextButton")
		button.Text = ""
		button.AutoButtonColor = false
		button.BackgroundTransparency = 1
		button.Size = UDim2.fromOffset(w, 41)
		button.Position = UDim2.fromOffset(x, y)
		button.ZIndex = 4
		button.Parent = secondaryLayer
		touchTargets[button] = MIN_TARGET_PX
		return button
	end
	local function refreshChips()
		for chipLabel, key in chipLabels do
			chipLabel.Text = if L.touchOnly then TOUCH_ICON[key] or key else key
		end
	end
	local backButton = secondary(64, 646, 140, "B", "Retour")
	local detailsButton = secondary(212, 646, 140, "Y", "Détails")
	local historyButton = secondary(368, 646, 140, "X", "Historique")

	-- ─── État ──────────────────────────────────────────────────────────────
	local profile: any = nil
	local selectedId: string = RecruitPacks.LIST[1].id
	local busy = false
	local openParchment: any = nil
	local pullCallbacks: { (packId: string, count: number) -> () } = {}
	local robuxCallbacks: { (packId: string, count: number) -> () } = {}
	local closedCallbacks: { () -> () } = {}

	local function selectedPack(): RecruitPacks.Pack
		return RecruitPacks.BY_ID[selectedId] or RecruitPacks.LIST[1]
	end

	local function openDetails(pack: RecruitPacks.Pack)
		if openParchment then
			openParchment.dismiss()
			openParchment = nil
		end
		local parchment = C.parchment(root, "TAUX DU PACK", upper(pack.title), 900)
		openParchment = parchment
		parchment.gui.Destroying:Once(function()
			if openParchment == parchment then
				openParchment = nil
			end
		end)
		local body = parchment.body
		C.text({
			text = "TAUX PAR TIRAGE — AFFICHÉS AVANT TOUT ACHAT.",
			font = font.uiBold,
			size = 13,
			color = color.cyan,
			order = 4,
			parent = body,
		})
		for index, rarity in Rarities.ORDER do
			local rate = pack.rates[rarity] or 0
			if rate > 0 then
				C.rarityRow(body, rarity, upper(Theme.RARITY_NAME[rarity]), rateText(rate), 10 + index)
			end
		end
		C.text({
			text = ("GARANTIE : %s AU %de TIRAGE · ×%d : AU MOINS UNE %s."):format(
				upper(Theme.RARITY_NAME[pack.pity.minRarity]),
				pack.pity.threshold,
				RecruitPacks.MULTI_COUNT,
				upper(Theme.RARITY_NAME[pack.multiGuarantee])
			),
			font = font.body,
			size = 14,
			color = color.dim,
			order = 40,
			parent = body,
		})
		C.text({
			text = "TIRAGE PAYANT ALÉATOIRE POSSIBLEMENT INDISPONIBLE SELON LA RÉGION ET L'ÂGE.",
			font = font.body,
			size = 12,
			color = color.dim,
			order = 41,
			parent = body,
		})
		-- Gabarit compact : la ligne « AUSSI EN ROBUX » quitte le bandeau et vient ici (§ 10).
		if L.compact and pack.robuxPrice then
			local robuxLine = Instance.new("TextButton")
			robuxLine.Name = "Robux"
			robuxLine.AutoButtonColor = false
			robuxLine.BackgroundColor3 = color.abyss
			robuxLine.BackgroundTransparency = 0.2
			robuxLine.Size = UDim2.new(1, 0, 0, 48)
			robuxLine.FontFace = font.title
			robuxLine.TextSize = 16
			robuxLine.TextColor3 = color.white
			robuxLine.Text = ("AUSSI EN ROBUX  ×1 %d R$ · ×5 %d R$"):format(
				pack.robuxPrice.single,
				pack.robuxPrice.multi
			)
			robuxLine.LayoutOrder = 50
			robuxLine.ZIndex = 43
			robuxLine.Parent = body
			C.stroke(robuxLine, color.cyan, 1.5).Transparency = 0.4
			robuxLine.Activated:Connect(function()
				if busy then
					return
				end
				parchment.dismiss()
				for _, callback in robuxCallbacks do
					callback(pack.id, 1)
				end
			end)
		end
	end

	local render: () -> ()

	local function renderBackground(pack: RecruitPacks.Pack)
		clearChildren(artLayer)
		local accent = Theme.Accent[pack.accent] or color.cyan
		local imageId = UIImages.get(pack.image)
		if imageId then
			local img = Instance.new("ImageLabel")
			img.Size = UDim2.fromScale(1, 1)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Crop
			img.Image = imageId
			img.Parent = artLayer
		else
			box(artLayer, 0, 0, 1280, 720, accent, 0.82)
		end

		-- Rayons (§ 2.2).
		for _, ray in
			{
				{ x = 860, w = 70, angle = -18 },
				{ x = 890, w = 40, angle = -6 },
				{ x = 920, w = 90, angle = 8 },
				{ x = 950, w = 50, angle = 20 },
			}
		do
			local bar = box(artLayer, ray.x, -40, ray.w, 800, accent, 0.88)
			bar.Rotation = ray.angle
			bar.ZIndex = 2
		end
		-- Halos radiaux (§ 2.2).
		halo(artLayer, 870, 380, 720, accent, 0.4)
		halo(artLayer, 870, 360, 340, color.white, 0.8)

		-- Grand panneau diagonal (§ 2.3) : translucide à la couleur du pack (~0,45), comme les maquettes ; plus de
		-- calque nuit presque opaque.
		clearChildren(panelLayer)
		local hasSlant = UIImages.get("sprite_slant_left") ~= nil
			and UIImages.get("sprite_slant_right") ~= nil
		local panel = C.slant(panelLayer, Vector2.new(860, 520), accent, 0.45)
		panel.frame.Position = UDim2.fromOffset(-260, 70)
		panel.frame.ZIndex = 3
		local panelGradient = Instance.new("UIGradient")
		panelGradient.Rotation = 0
		panelGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.32),
			NumberSequenceKeypoint.new(1, 0.55),
		})
		panelGradient.Parent = panel.body
		if hasSlant then
			panel.setCapTransparency(0.32, 0.55)
		end
		-- Filets de bord penchés (§ 2.3) : segments fins tournés (de (596,590) à (766,70)).
		local function filet(midX: number, thickness: number, tint: Color3, transparency: number)
			local length = math.sqrt(520 * 520 + 170 * 170)
			local line = box(panelLayer, 0, 0, length, thickness, tint, transparency)
			line.AnchorPoint = Vector2.new(0.5, 0.5)
			line.Position = UDim2.fromOffset(midX, 330)
			line.Rotation = -72.3
			line.ZIndex = 6
		end
		filet(681, 2.5, color.white, 0.45)
		filet(697, 6, accent, 0.3)

		-- Bandeau bas nuit (§ 2.5).
		-- Bandeau bas nuit (§ 2.5), étiré sur toute la largeur utile.
		clearChildren(bandLayer)
		local bottom = C.slant(bandLayer, Vector2.new(L.width + 80, 132), color.night, 0.12)
		bottom.frame.Position = UDim2.fromOffset(-40, 588)
		bottom.frame.ZIndex = 5
		box(bandLayer, 0, 588, L.width, 3, accent, 0).ZIndex = 6
	end

	local function renderInfo(pack: RecruitPacks.Pack)
		clearChildren(infoLayer)
		clearChildren(guaranteeLayer)
		local accent = Theme.Accent[pack.accent] or color.cyan

		-- Étiquette blanche (§ 2.9).
		-- Le texte démarre après l'embout gauche (sinon la pente le coupe : « PERMANENT » rogné).
		local tagSkew = math.floor(26 * Theme.SKEW)
		local tag = C.slant(
			infoLayer,
			Vector2.new(math.max(128, 10.5 * (utf8.len(pack.tag) or #pack.tag) + 34), 26),
			color.white,
			0
		)
		tag.frame.Position = UDim2.fromOffset(64, 104)
		label(tag.frame, upper(pack.tag), font.title, 13, accent, tagSkew + 12, 0, 260, 26)

		-- Titre (§ 2.9) + ruban.
		label(
			infoLayer,
			upper(pack.title),
			font.title,
			if #pack.title > 9 then 56 else 64,
			color.white,
			60,
			140,
			520,
			76
		)
		local ribbon = C.slant(infoLayer, Vector2.new(470, 42), accent, 0)
		ribbon.frame.Position = UDim2.fromOffset(54, 214)
		local ribbonGradient = Instance.new("UIGradient")
		ribbonGradient.Rotation = 0
		ribbonGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(1, 1),
		})
		ribbonGradient.Parent = ribbon.body
		ribbon.setCapTransparency(0, 1)
		label(infoLayer, upper(pack.subtitle), font.title, 26, color.white, 82, 214, 430, 42)

		-- Lignes de rareté (§ 2.9).
		local y = 284
		for _, rarity in pack.showcase do
			local row = C.rarityRow(
				infoLayer,
				rarity,
				upper(Theme.RARITY_NAME[rarity]),
				rateText(pack.rates[rarity] or 0),
				0
			)
			row.Position = UDim2.fromOffset(64, y)
			row.Size = UDim2.fromOffset(420, 38)
			row.ZIndex = 6
			y += 46
		end

		-- Description (casse normale, Titillium Web) + pastille de durée.
		local desc = label(infoLayer, pack.description, font.body, 16, color.white, 64, y + 10, 420, 48)
		desc.TextWrapped = true
		desc.TextTruncate = Enum.TextTruncate.None
		desc.TextYAlignment = Enum.TextYAlignment.Top
		local duration = "TOUJOURS DISPONIBLE"
		if pack.endsAt then
			duration = "SE TERMINE LE " .. os.date("!%d/%m/%Y", pack.endsAt)
		end
		-- Maquette : 240×28 à x 64, contour 2 px couleur du pack, horloge blanche 16 px, texte 900i 13.
		local pillOutline = C.slant(infoLayer, Vector2.new(244, 32), accent, 0, 5)
		pillOutline.frame.Position = UDim2.fromOffset(62, y + 72)
		pillOutline.frame.ZIndex = 5
		local pill = C.slant(infoLayer, Vector2.new(240, 28), color.abyss, 0.25, 6)
		pill.frame.Position = UDim2.fromOffset(64, y + 74)
		pill.frame.ZIndex = 6
		local clock = box(pill.frame, 10, 6, 16, 16, nil, 1)
		C.corner(clock, 8)
		C.stroke(clock, color.white, 1.5)
		clock.ZIndex = 8
		box(clock, 7, 3, 1.5, 4, color.white, 0).ZIndex = 9 -- aiguille des heures
		box(clock, 8, 7, 3, 1.5, color.white, 0).ZIndex = 9 -- aiguille des minutes
		label(pill.frame, duration, font.title, 13, color.white, 32, 0, 200, 28)

		-- Jauge de garantie + texte (§ 2.11).
		label(
			guaranteeLayer,
			("%s+ GARANTI DANS %d RECRUTEMENTS"):format(
				upper(Theme.RARITY_NAME[pack.pity.minRarity]),
				pack.pity.threshold
			),
			font.title,
			13,
			color.white,
			64,
			598,
			420,
			14
		)
		local filled = math.clamp(10 - math.floor(pack.pity.threshold / 12), 2, 10)
		for i = 0, 9 do
			local seg = C.slant(
				guaranteeLayer,
				Vector2.new(27, 10),
				if i < filled then color.cyan else color.white,
				if i < filled then 0 else 0.8
			)
			seg.frame.Position = UDim2.fromOffset(64 + i * 31, 620)
		end

		-- Monnaies.
		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		local prestige = if profile and type(profile.prestige) == "number" then profile.prestige else 0
		notorietyCapsule.set(thousands(balance))
		prestigeCapsule.set(thousands(prestige))
	end

	local function renderFeatured(pack: RecruitPacks.Pack)
		clearChildren(featuredLayer)
		clearChildren(plateLayer)
		local glow = Theme.rarityGlow(pack.featured)
		-- Recrue vedette détourée (fallback : rien tant que l'image n'est pas téléversée).
		-- Compact (§ 10) : réduite à 260×350 et passée derrière la colonne d'info (transparence 0,2).
		local featuredId = UIImages.get("featured_recruit")
		if L.compact then
			halo(featuredLayer, 330, 420, 300, glow, 0.6)
		else
			halo(featuredLayer, 880, 625, 380, glow, 0.45)
		end
		if featuredId then
			local img = Instance.new("ImageLabel")
			img.Position = if L.compact then UDim2.fromOffset(200, 210) else UDim2.fromOffset(700, 150)
			img.Size = if L.compact then UDim2.fromOffset(260, 350) else UDim2.fromOffset(360, 480)
			img.ImageTransparency = if L.compact then 0.2 else 0
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.Image = featuredId
			img.ZIndex = 3
			img.Parent = featuredLayer
		end
		local plate = C.slant(plateLayer, Vector2.new(250, 40), Theme.Accent[pack.accent] or color.cyan, 0)
		plate.frame.Position = UDim2.fromOffset(1004, 492)
		label(plate.frame, "RECRUE VEDETTE", font.title, 17, color.white, 16, 0, 230, 40)
		local bar = box(plateLayer, 1004, 532, 236, 34, color.night, 0.1)
		bar.ZIndex = 5
		local stars = C.stars(bar, Theme.RARITY_STARS[pack.featured], glow, 14, 0)
		stars.Position = UDim2.fromOffset(10, 10)
		label(bar, upper(Theme.RARITY_NAME[pack.featured]), font.uiBold, 13, glow, 110, 0, 120, 34)
	end

	local function renderTabs(pack: RecruitPacks.Pack)
		clearChildren(tabsCentered)
		clearChildren(tabsScroll)
		tabsLayer = if L.compact then tabsScroll else tabsCentered
		tabsCentered.Visible = not L.compact
		tabsScroll.Visible = L.compact
		local top = if L.compact then 0 else topInset
		local x = if L.compact then 4 else 452
		for _, entry in RecruitPacks.LIST do
			local active = entry.id == pack.id
			local locked = entry.soon == true
			local w = if active then 150 else 128
			local h = if active then 52 else 44
			local y = top + (if active then 8 else 12)
			local tab = Instance.new("TextButton")
			tab.AutoButtonColor = false
			tab.BorderSizePixel = 0
			tab.BackgroundColor3 = color.night
			tab.BackgroundTransparency = 0.15
			tab.Size = UDim2.fromOffset(w, h)
			tab.Position = UDim2.fromOffset(x, y)
			tab.Text = ""
			tab.ZIndex = 8
			tab.Parent = tabsLayer
			local accent = Theme.Accent[entry.accent] or color.cyan
			local imageId = UIImages.get(entry.image)
			if imageId then
				local img = Instance.new("ImageLabel")
				img.Size = UDim2.fromScale(1, 1)
				img.BackgroundTransparency = 1
				img.ScaleType = Enum.ScaleType.Crop
				img.Image = imageId
				img.ImageTransparency = if active then 0 else 0.5
				img.ZIndex = 8
				img.Parent = tab
			else
				box(tab, 0, 0, w, h, accent, if active then 0.35 else 0.65).ZIndex = 8
			end
			C.stroke(tab, color.white, if active then 2.5 else 1.2).Transparency = if active then 0 else 0.7
			label(
				tab,
				upper(if locked then "Bientôt" else TAB_SHORT[entry.id] or entry.tab),
				font.title,
				if active then 14 else 12,
				if active then color.white else color.dim,
				4,
				h - 20,
				w - 8,
				16,
				Enum.TextXAlignment.Center
			).ZIndex =
				9
			if active then
				box(tabsLayer, x, top + 64, w + 4, 5, accent, 0).ZIndex = 9
			end
			tab.Activated:Connect(function()
				if locked or busy or entry.id == pack.id then
					return
				end
				selectedId = entry.id
				render()
			end)
			x += w + 8
		end
		tabsScroll.CanvasSize = UDim2.fromOffset(x, 0)
	end

	local function updateButtons(pack: RecruitPacks.Pack)
		local unlocked = packUnlocked(profile, pack)
		local open = not pack.soon and unlocked and not busy
		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		local singleShort = balance < pack.cost.single
		local multiShort = balance < pack.cost.multi
		single.setAction(
			if pack.soon then "Bientôt" elseif not unlocked then "Verrouillé" else "Recruter ×1"
		)
		single.setCost(thousands(pack.cost.single))
		single.setEnabled(open and not singleShort)
		multi.setAction(
			if pack.soon
				then "Bientôt"
				elseif not unlocked then "Verrouillé"
				else ("Recruter ×%d"):format(RecruitPacks.MULTI_COUNT)
		)
		multi.setCost(thousands(pack.cost.multi))
		multi.setEnabled(open and not multiShort)
		multi.setBadge(if pack.soon or not unlocked then nil else "-10%")
		if pack.robuxPrice and not L.compact then
			robuxNote.Text = ("AUSSI EN ROBUX ×1 %d R$ · ×5 %d R$"):format(
				pack.robuxPrice.single,
				pack.robuxPrice.multi
			)
		else
			robuxNote.Text = ""
		end
	end

	render = function()
		local pack = selectedPack()
		renderBackground(pack)
		renderInfo(pack)
		renderFeatured(pack)
		renderTabs(pack)
		updateButtons(pack)
	end

	-- Recalcule tout ce qui dépend du format (échelle, largeur, gabarit compact, tactile).
	local function relayout()
		topInset = computeTopInset()
		headerHolder.Position = UDim2.fromOffset(-30, topInset)

		-- Fond « cover » : l'illustration 1280×720 couvre tout l'écran, sans bande.
		local screenSize = L.background.AbsoluteSize
		if screenSize.X > 0 and screenSize.Y > 0 then
			coverScale.Scale = math.max(screenSize.X / 1280, screenSize.Y / 720)
		end
		overlay.Size = UDim2.fromOffset(L.width, L.height)
		overlayScale.Scale = L.scale

		-- Maquettes Arene_* : les monnaies commencent à x 1037 (fin des onglets à x ~1024).
		if L.compact then
			notorietyCapsule.frame.Position = UDim2.fromOffset(1155, topInset + 14)
			prestigeCapsule.frame.Position = UDim2.fromOffset(1155, topInset + 54)
		else
			notorietyCapsule.frame.Position = UDim2.fromOffset(1155, topInset + 14)
			prestigeCapsule.frame.Position = UDim2.fromOffset(1037, topInset + 14)
		end
		tabsScroll.Position = UDim2.fromOffset(452, topInset)
		tabsScroll.Size = UDim2.fromOffset(math.max(160, L.width - 452 - 190), 72)
		featuredLayer.Position = UDim2.new(0, if L.compact then 0 else (L.width - 1280) / 2, 0.5, 0)

		applyTouchTargets()
		refreshChips()
		if gui.Enabled then
			render()
		end
	end
	L.onChanged(relayout)
	L.background:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	relayout()

	local screen: Screen

	-- ─── Actions ───────────────────────────────────────────────────────────
	backButton.Activated:Connect(function()
		screen.close()
	end)
	detailsButton.Activated:Connect(function()
		openDetails(selectedPack())
	end)
	historyButton.Activated:Connect(function()
		local parchment = C.parchment(root, "HISTORIQUE", "Bientôt", 640)
		C.text({
			text = "L'HISTORIQUE DES TIRAGES ARRIVERA AVEC LA MISE À JOUR SUIVANTE.",
			font = font.body,
			size = 14,
			color = color.dim,
			order = 4,
			parent = parchment.body,
		})
	end)
	robuxHit.Activated:Connect(function()
		if busy or robuxNote.Text == "" then
			return
		end
		for _, callback in robuxCallbacks do
			callback(selectedPack().id, 1)
		end
	end)
	single.button.Activated:Connect(function()
		if busy or not single.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, 1)
		end
	end)
	multi.button.Activated:Connect(function()
		if busy or not multi.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, RecruitPacks.MULTI_COUNT)
		end
	end)

	screen = {
		open = function(newProfile)
			profile = newProfile
			busy = false
			local picked: string? = nil
			for _, pack in RecruitPacks.LIST do
				if not pack.soon and packUnlocked(profile, pack) then
					picked = pack.id
					break
				end
			end
			if
				picked
				and (RecruitPacks.BY_ID[selectedId] == nil or not packUnlocked(profile, selectedPack()))
			then
				selectedId = picked
			end
			gui.Enabled = true
			local backgroundGui = L.background.Parent
			if backgroundGui and backgroundGui:IsA("ScreenGui") then
				backgroundGui.Enabled = true
			end
			relayout() -- rend l’écran avec le format courant
		end,
		close = function()
			if not gui.Enabled then
				return
			end
			gui.Enabled = false
			-- Le fond plein écran (ScreenGui frère créé par Layout) ne doit jamais rester affiché quand le menu se
			-- ferme : il masquerait le récapitulatif du pack (DisplayOrder 21 > 20).
			local backgroundGui = L.background.Parent
			if backgroundGui and backgroundGui:IsA("ScreenGui") then
				backgroundGui.Enabled = false
			end
			for _, callback in closedCallbacks do
				callback()
			end
		end,
		isOpen = function()
			return gui.Enabled
		end,
		setProfile = function(newProfile)
			profile = newProfile
			if gui.Enabled then
				render()
			end
		end,
		setBusy = function(value)
			busy = value
			if gui.Enabled then
				render()
			end
		end,
		oneButton = single.button,
		fiveButton = multi.button,
		onPull = function(callback)
			table.insert(pullCallbacks, callback)
		end,
		onRobux = function(callback)
			table.insert(robuxCallbacks, callback)
		end,
		onClosed = function(callback)
			table.insert(closedCallbacks, callback)
		end,
	}

	return screen
end

return RecruitMenu
