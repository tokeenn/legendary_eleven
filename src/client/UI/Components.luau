--!strict
-- Composants de l'UI « Gala » (docs/design/ART_DIRECTION.md, section 4). Couleurs, polices et tweens : Theme.
-- Les API historiques (paperCard, button, banner, stamp…) sont conservées et restylées ;
-- composants Gala : creamButton, secondaryButton, currency, tag, ornament, veil, stars, parchment, closeButton.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Schools = require(Config:WaitForChild("Schools"))
local Countries = require(Config:WaitForChild("Countries"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Rarities = require(Config:WaitForChild("Rarities"))

local C = {}

local color = Theme.Color
local font = Theme.Font

-- ─── Primitives ────────────────────────────────────────────────────────────

function C.stroke(parent: GuiObject, strokeColor: Color3?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Color = strokeColor or color.gold
	s.Thickness = thickness or Theme.STROKE
	s.Transparency = if strokeColor == nil then Theme.STROKE_TRANSPARENCY else 0
	s.Parent = parent
	return s
end

export type IconOptions = {
	name: string?,
	order: number?,
	position: UDim2?,
	anchor: Vector2?,
	disabled: boolean?,
	badge: boolean?,
	badgeCyan: boolean?,
	transparency: number?,
}

-- Icône UI v2 (guide `docs/design/INTEGRATION_ICONES.md`) : taille en px de référence, carrée, jamais
-- déformée, plancher téléphone 20 px réels (l'échelle du Layout la plus proche est prise en compte).
function C.icon(parent: Instance, key: string, size: number, opts: IconOptions?): ImageLabel
	local options = opts or {}
	local scale = 1
	local ancestor: Instance? = parent
	while ancestor do
		local uiScale = ancestor:FindFirstChildWhichIsA("UIScale") :: UIScale?
		if uiScale then
			scale = uiScale.Scale
			break
		end
		ancestor = ancestor.Parent
	end
	local actual = math.max(size, 20 / math.max(scale, 0.01))
	local image = Instance.new("ImageLabel")
	image.Name = options.name or "Icon"
	image.BackgroundTransparency = 1
	image.BorderSizePixel = 0
	image.Size = UDim2.fromOffset(actual, actual)
	image.ScaleType = Enum.ScaleType.Fit
	image.Image = UIImages.get(key) or ""
	image.ImageColor3 = Color3.new(1, 1, 1)
	image.ImageTransparency = if options.disabled
		then 0.5
		elseif options.transparency then options.transparency
		else 0
	image.LayoutOrder = options.order or 0
	if options.position then
		image.Position = options.position
	end
	if options.anchor then
		image.AnchorPoint = options.anchor
	end
	image.Parent = parent
	if options.disabled then
		local lock = Instance.new("ImageLabel")
		lock.Name = "Lock"
		lock.BackgroundTransparency = 1
		lock.Size = UDim2.fromOffset(16, 16)
		lock.Position = UDim2.new(1, -16, 1, -16)
		lock.Image = UIImages.get("ui_cadenas") or ""
		lock.Parent = image
	end
	if options.badge then
		local dot = Instance.new("ImageLabel")
		dot.Name = "Badge"
		dot.BackgroundTransparency = 1
		dot.Size = UDim2.fromOffset(12, 12)
		dot.Position = UDim2.new(1, -12, 0, 0)
		dot.Image = UIImages.get(if options.badgeCyan then "notif_dot_cyan" else "notif_dot") or ""
		dot.Parent = image
	end
	return image
end

function C.padding(parent: Instance, x: number, y: number?)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, x)
	p.PaddingRight = UDim.new(0, x)
	p.PaddingTop = UDim.new(0, y or x)
	p.PaddingBottom = UDim.new(0, y or x)
	p.Parent = parent
end

function C.list(parent: Instance, gap: number, horizontal: boolean?): UIListLayout
	local l = Instance.new("UIListLayout")
	l.Padding = UDim.new(0, gap)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	l.FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	l.Parent = parent
	return l
end

export type TextProps = {
	text: string,
	font: Font,
	size: number,
	color: Color3?,
	align: Enum.TextXAlignment?,
	order: number?,
	parent: Instance?,
}

-- Texte qui tient dans sa zone : part de `maxSize` et réduit jusqu'à ce qu'il tienne (puis troncature « … »).
-- Remplace TextScaled, qui tombe à 4–6 px sous un UIScale (constaté en jeu, menu v2 et Recrutement v2).
function C.fit(label: TextLabel, maxSize: number, minSize: number?)
	local floor = minSize or 8
	label.TextScaled = false
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	local function refit()
		if label.AbsoluteSize.X <= 0 then
			return
		end
		local size = maxSize
		label.TextSize = size
		while not label.TextFits and size > floor do
			size -= 1
			label.TextSize = size
		end
	end
	label:GetPropertyChangedSignal("Text"):Connect(refit)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	label:GetPropertyChangedSignal("FontFace"):Connect(refit)
	label.TextSize = maxSize
	task.defer(refit)
end

function C.text(props: TextProps): TextLabel
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 0, 0)
	l.AutomaticSize = Enum.AutomaticSize.Y
	l.BackgroundTransparency = 1
	l.FontFace = props.font
	l.TextSize = props.size
	l.TextColor3 = props.color or color.ink
	l.TextXAlignment = props.align or Enum.TextXAlignment.Left
	l.TextWrapped = true
	l.Text = props.text
	l.LayoutOrder = props.order or 0
	l.Parent = props.parent
	return l
end

-- Filet fin (séparateur).
function C.rule(parent: Instance, order: number, ruleColor: Color3?, thickness: number?): Frame
	local r = Instance.new("Frame")
	r.Size = UDim2.new(1, 0, 0, thickness or 1)
	r.BackgroundColor3 = ruleColor or color.creamLine
	r.BorderSizePixel = 0
	r.LayoutOrder = order
	r.Parent = parent
	return r
end

function C.corner(target: GuiObject, radius: number?): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.CORNER)
	c.Parent = target
	return c
end

local function pill(target: GuiObject)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0.5, 0)
	c.Parent = target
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

-- ─── Parallélogramme « Arène » (pente 0,32) ────────────────────────────────
-- Corps rectangulaire + deux embouts. Si les sprites sont téléversés (Config/UIImages), les embouts sont des
-- ImageLabel teintés ; sinon un UIGradient à arête nette découpe le triangle (repli sans asset).
export type Slant = {
	frame: Frame,
	body: Frame,
	setColor: (tint: Color3) -> (),
	setTransparency: (transparency: number) -> (),
	setCapTransparency: (left: number, right: number) -> (),
}

local function makeCap(
	parent: Frame,
	side: "left" | "right",
	width: number,
	height: number,
	x: number,
	tint: Color3,
	transparency: number
): GuiObject
	local id = UIImages.get(if side == "left" then "sprite_slant_left" else "sprite_slant_right")
	if id then
		local img = Instance.new("ImageLabel")
		img.Name = if side == "left" then "CapLeft" else "CapRight"
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Stretch
		img.Image = id
		img.ImageColor3 = tint
		img.ImageTransparency = transparency
		img.Size = UDim2.fromOffset(width, height)
		img.Position = UDim2.fromOffset(x, 0)
		img.ZIndex = 2
		img.Parent = parent
		return img
	end
	local cap = Instance.new("Frame")
	cap.Name = if side == "left" then "CapLeft" else "CapRight"
	cap.BorderSizePixel = 0
	cap.BackgroundColor3 = tint
	cap.BackgroundTransparency = transparency
	cap.Size = UDim2.fromOffset(width, height)
	cap.Position = UDim2.fromOffset(x, 0)
	cap.ZIndex = 2
	local gradient = Instance.new("UIGradient")
	gradient.Rotation = if side == "left" then 135 else -45
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.49, 0),
		NumberSequenceKeypoint.new(0.5, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = cap
	cap.Parent = parent
	return cap
end

function C.slant(parent: Instance, size: Vector2, tint: Color3, transparency: number?, order: number?): Slant
	local t = transparency or 0
	local s = math.max(1, math.floor(size.Y * Theme.SKEW))
	local hasSprites = UIImages.get("sprite_slant_left") ~= nil and UIImages.get("sprite_slant_right") ~= nil
	local root = frame(parent, {
		Name = "Slant",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size.X + (if hasSprites then s else 0), size.Y),
		LayoutOrder = order or 0,
	})
	local body = frame(root, {
		Name = "Body",
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromOffset(size.X, size.Y),
		BackgroundColor3 = tint,
		BackgroundTransparency = t,
		ZIndex = 1,
	})
	local caps = {}
	-- Sans les sprites (ids à 0), on garde un rectangle propre ; avec les sprites, les embouts donnent la pente.
	if hasSprites then
		-- `size.X` = largeur du bas ; le haut est décalé de s vers la droite ; total = W + s.
		body.Position = UDim2.fromOffset(s, 0)
		body.Size = UDim2.fromOffset(math.max(0, size.X - s), size.Y) -- corps de s à W (sans chevaucher l’embout droit)
		caps = {
			makeCap(root, "left", s, size.Y, 0, tint, t),
			makeCap(root, "right", s, size.Y, size.X, tint, t),
		}
	end
	local function setCapTransparency(left: number, right: number)
		local values = { left, right }
		for index, cap in caps do
			if cap:IsA("ImageLabel") then
				cap.ImageTransparency = values[index]
			else
				(cap :: Frame).BackgroundTransparency = values[index]
			end
		end
	end
	return {
		frame = root,
		body = body,
		setCapTransparency = setCapTransparency,
		setColor = function(value: Color3)
			body.BackgroundColor3 = value
			for _, cap in caps do
				if cap:IsA("ImageLabel") then
					cap.ImageColor3 = value
				else
					(cap :: Frame).BackgroundColor3 = value
				end
			end
		end,
		setTransparency = function(value: number)
			body.BackgroundTransparency = value
			for _, cap in caps do
				if cap:IsA("ImageLabel") then
					cap.ImageTransparency = value
				else
					(cap :: Frame).BackgroundTransparency = value
				end
			end
		end,
	}
end

-- ─── En-tête de section Arène : plaque nuit, bloc orange, titre blanc, filet cyan ──
function C.sectionHeader(parent: Instance, title: string, order: number?): Frame
	local header = frame(parent, {
		Name = "SectionHeader",
		Size = UDim2.new(1, 0, 0, 66),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.05,
		LayoutOrder = order or 0,
	})
	frame(header, {
		Name = "IconBlock",
		Size = UDim2.fromOffset(92, 66),
		BackgroundColor3 = color.orange,
	})
	-- Étoile = sprite `star.png` (Montserrat n'a pas le glyphe « ★ »).
	local starId = UIImages.get("sprite_star")
	if starId then
		local star = Instance.new("ImageLabel")
		star.Name = "Star"
		star.BackgroundTransparency = 1
		star.Image = starId
		star.ImageColor3 = color.white
		star.ScaleType = Enum.ScaleType.Fit
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.fromOffset(46, 33)
		star.Size = UDim2.fromOffset(42, 42)
		star.Parent = header
	end
	local label = C.text({
		text = title,
		font = font.title,
		size = Theme.Size.window,
		color = color.white,
		parent = header,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Position = UDim2.fromOffset(106, 0)
	label.Size = UDim2.new(1, -116, 1, 0)
	label.TextYAlignment = Enum.TextYAlignment.Center
	frame(header, {
		Name = "CyanRule",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 3),
		BackgroundColor3 = color.cyan,
	})
	return header
end

-- ─── Ligne de rareté Arène : bloc plein, étoiles nuit, nom blanc, gros chiffre orange ──
function C.rarityRow(
	parent: Instance,
	rarity: Rarities.Rarity,
	labelText: string,
	value: string,
	order: number?
): Frame
	local glow = Theme.rarityGlow(rarity)
	local row = frame(parent, {
		Name = "RarityRow",
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		LayoutOrder = order or 0,
	})
	local bg = frame(row, {
		Name = "Fill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = glow,
		BackgroundTransparency = 0.15,
		ZIndex = 1,
	})
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.05),
		NumberSequenceKeypoint.new(1, 0.75),
	})
	gradient.Parent = bg
	frame(row, {
		Name = "Block",
		Size = UDim2.fromOffset(120, 38),
		BackgroundColor3 = glow,
		ZIndex = 2,
	})
	-- Gemme de rareté v2 (24 px) dans le bloc, devant les étoiles.
	local gemId = UIImages.get("rarity_" .. string.lower(rarity))
	if gemId then
		local gem = Instance.new("ImageLabel")
		gem.Name = "Gem"
		gem.BackgroundTransparency = 1
		gem.Position = UDim2.fromOffset(4, 7)
		gem.Size = UDim2.fromOffset(24, 24)
		gem.ScaleType = Enum.ScaleType.Fit
		gem.Image = gemId
		gem.ZIndex = 3
		gem.Parent = row
	end
	local stars = C.stars(row, Theme.RARITY_STARS[rarity], color.night, 14, 1)
	stars.AnchorPoint = Vector2.new(0, 0.5)
	stars.Position = UDim2.fromOffset(if gemId then 32 else 20, 19)
	stars.ZIndex = 3
	local nameShadow = C.text({
		text = labelText,
		font = font.title,
		size = 17,
		color = color.abyss,
		parent = row,
	})
	nameShadow.AutomaticSize = Enum.AutomaticSize.None
	nameShadow.Position = UDim2.fromOffset(133, 1)
	nameShadow.Size = UDim2.new(1, -260, 1, 0)
	nameShadow.TextYAlignment = Enum.TextYAlignment.Center
	nameShadow.TextTransparency = 0.35
	nameShadow.ZIndex = 2
	local name = C.text({
		text = labelText,
		font = font.title,
		size = 17,
		color = color.white,
		parent = row,
	})
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Position = UDim2.fromOffset(132, 0)
	name.Size = UDim2.new(1, -260, 1, 0)
	name.TextYAlignment = Enum.TextYAlignment.Center
	name.ZIndex = 3
	-- Pourcentage blanc avec ombre ; orange réservé à Mythique (maquettes Arene_*).
	local amountColor = if rarity == "Mythic" then color.orange else color.white
	local amountShadow = C.text({
		text = value,
		font = font.title,
		size = 26,
		color = color.abyss,
		align = Enum.TextXAlignment.Right,
		parent = row,
	})
	amountShadow.AutomaticSize = Enum.AutomaticSize.None
	amountShadow.AnchorPoint = Vector2.new(1, 0)
	amountShadow.Position = UDim2.new(1, 1, 0, 1)
	amountShadow.Size = UDim2.new(0, 110, 1, 0)
	amountShadow.TextYAlignment = Enum.TextYAlignment.Center
	amountShadow.TextTransparency = 0.35
	amountShadow.ZIndex = 2
	local amount = C.text({
		text = value,
		font = font.title,
		size = 26,
		color = amountColor,
		align = Enum.TextXAlignment.Right,
		parent = row,
	})
	amount.AutomaticSize = Enum.AutomaticSize.None
	amount.AnchorPoint = Vector2.new(1, 0)
	amount.Position = UDim2.fromScale(1, 0)
	amount.Size = UDim2.new(0, 110, 1, 0)
	amount.TextYAlignment = Enum.TextYAlignment.Center
	amount.ZIndex = 3
	return row
end

function C.ornament(parent: Instance, order: number, tint: Color3?, width: UDim?): Frame
	local ink = tint or color.gold
	local root = frame(parent, {
		Name = "Ornament",
		BackgroundTransparency = 1,
		Size = UDim2.new(width or UDim.new(1, 0), UDim.new(0, 12)),
		LayoutOrder = order,
	})
	frame(root, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.new(1, -8, 0, 1.2),
		BackgroundColor3 = ink,
	})
	local function diamond(x: UDim, size: number, hollow: boolean)
		local d = frame(root, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(x, UDim.new(0.5, 0)),
			Size = UDim2.fromOffset(size, size),
			Rotation = 45,
			BackgroundColor3 = if hollow then color.night else ink,
			BackgroundTransparency = if hollow then 1 else 0,
			ZIndex = 2,
		})
		if hollow then
			C.stroke(d, ink, 1.2)
		end
	end
	diamond(UDim.new(0, 4), 4, false)
	diamond(UDim.new(1, -4), 4, false)
	diamond(UDim.new(0.5, 0), 5.5, true)
	return root
end

-- ─── Voiles nuit (lisibilité) ──────────────────────────────────────────────
-- side : "left" (0,95 → 0), "bottom" (0 → 0,9), "top" (0,8 → 0), "full" (uniforme).

function C.veil(parent: Instance, side: string, strength: number?, tint: Color3?): Frame
	local f = frame(parent, {
		Name = "Veil_" .. side,
		BackgroundColor3 = tint or color.night,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 1,
	})
	local s = strength or 1
	if side == "full" then
		f.BackgroundTransparency = 1 - (strength or (1 - Theme.VEIL))
		return f
	end
	local gradient = Instance.new("UIGradient")
	-- Roblox exige qu'une NumberSequence se termine à t = 1 : on garde le palier puis on prolonge.
	if side == "left" then
		gradient.Rotation = 0
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - 0.95 * s),
			NumberSequenceKeypoint.new(0.55, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
	elseif side == "bottom" then
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.45, 1),
			NumberSequenceKeypoint.new(1, 1 - 0.9 * s),
		})
	else -- top
		gradient.Rotation = 90
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1 - 0.8 * s),
			NumberSequenceKeypoint.new(0.3, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
	gradient.Parent = f
	return f
end

-- ─── Fiche « parchemin » (API historique paperCard) ────────────────────────
-- Renvoie (holder, card) : holder se positionne, card reçoit le contenu.

function C.paperCard(parent: Instance, fill: Color3?): (Frame, Frame)
	local holder = frame(parent, {
		Name = "CardHolder",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
	})
	-- Ombre nette décalée (Arène) : abyss 0,5.
	frame(holder, {
		Name = "Shadow",
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = Theme.SHADOW_TRANSPARENCY,
		Position = UDim2.fromOffset(Theme.SHADOW, Theme.SHADOW),
		Size = UDim2.new(1, 0, 1, 0),
		ZIndex = 1,
	})

	local card = frame(holder, {
		Name = "Card",
		BackgroundColor3 = fill or color.night,
		BackgroundTransparency = 0.04,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 2,
	})
	C.corner(card, Theme.CORNER)
	-- Contour blanc 35 % (Arène).
	C.stroke(card, color.white, 2).Transparency = 0.35
	return holder, card
end

-- Ancienne pince de porte-bloc : retirée. Conservée pour compatibilité.
function C.clip(_holder: Frame) end

-- ─── En-tête de fiche (API historique banner) ──────────────────────────────
-- Étiquette (Montserrat 800i, capitales) → titre → ornement aux couleurs de l'école.

function C.banner(parent: Instance, order: number): (TextLabel, TextLabel, Frame)
	local slot = frame(parent, {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	})
	C.list(slot, 4)

	local subtitle = C.text({
		text = "",
		font = font.uiBold,
		size = Theme.Size.tag,
		color = color.cyan,
		order = 1,
		parent = slot,
	})
	local title = C.text({
		text = "",
		font = font.title,
		size = Theme.Size.window,
		color = color.white,
		order = 2,
		parent = slot,
	})
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextWrapped = false
	local band = C.ornament(slot, 3, color.goldDeep)
	-- Le losange central prend la couleur de l'école (l'école change l'accent de l'UI).
	for _, child in band:GetChildren() do
		local stroke = child:FindFirstChildOfClass("UIStroke")
		if stroke then
			Theme.bindSchool(stroke, "Color", "primary")
		end
	end
	return title, subtitle, band
end

-- ─── Boutons ───────────────────────────────────────────────────────────────
-- API historique : C.button(parent, libellé, couleur, ordre) → TextButton.
-- Style choisi d'après la couleur : claire → bouton principal crème ; sombre → bouton secondaire nuit.

local function pressFeedback(face: GuiButton, scale: UIScale, baseColor: () -> Color3, lift: (boolean) -> ())
	face.MouseEnter:Connect(function()
		if face.Active then
			face.BackgroundColor3 = Theme.lighten(baseColor(), 0.04)
			lift(true)
		end
	end)
	face.MouseLeave:Connect(function()
		face.BackgroundColor3 = baseColor()
		lift(false)
		Theme.tween(scale, Theme.Tween.pressUp, { Scale = 1 })
	end)
	face.MouseButton1Down:Connect(function()
		if face.Active then
			Theme.tween(scale, Theme.Tween.pressDown, { Scale = 0.95 })
		end
	end)
	local function release()
		Theme.tween(scale, Theme.Tween.pressUp, { Scale = 1 })
	end
	face.MouseButton1Up:Connect(release)
	face.Activated:Connect(release) -- tactile : MouseButton1Up n'est pas garanti
end

function C.button(parent: Instance, label: string, fill: Color3, order: number): TextButton
	local primary = fill == color.cyan or fill == color.yellow
	local root = frame(parent, {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 48 + Theme.BUTTON_DEPTH),
		LayoutOrder = order,
	})
	local face = Instance.new("TextButton")
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.new(0.5, 0, 0.5, 0)
	face.Size = UDim2.new(1, -4, 1, -Theme.BUTTON_DEPTH)
	face.BorderSizePixel = 0
	face.AutoButtonColor = false
	face.Text = label
	face.ZIndex = 2
	face:SetAttribute("Fill", fill)
	face:SetAttribute("Primary", primary)
	face.Parent = root
	C.corner(face, Theme.CORNER_SMALL)
	local scale = Instance.new("UIScale")
	scale.Parent = face

	-- Tranche « physique » du bouton Arène (face posée dessus).
	local tranche = frame(root, {
		Name = "Tranche",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, Theme.BUTTON_DEPTH / 2),
		Size = UDim2.new(1, -4, 1, -Theme.BUTTON_DEPTH),
		BackgroundColor3 = if primary then color.cyanDeep else color.nightLight,
		BackgroundTransparency = if primary then 0 else 0.2,
		ZIndex = 1,
	})
	C.corner(tranche, Theme.CORNER_SMALL)
	face.ZIndex = 2

	local stroke: UIStroke
	if primary then
		face.BackgroundColor3 = fill
		face.FontFace = font.title
		face.TextSize = 22
		face.TextColor3 = color.night
		-- Chevrons Arène à gauche.
		local chevrons = C.text({
			text = "››",
			font = font.title,
			size = 24,
			color = color.night,
			parent = face,
		})
		chevrons.AutomaticSize = Enum.AutomaticSize.None
		chevrons.AnchorPoint = Vector2.new(0, 0.5)
		chevrons.Position = UDim2.new(0, 12, 0.5, 0)
		chevrons.Size = UDim2.fromOffset(28, 24)
		chevrons.TextXAlignment = Enum.TextXAlignment.Left
		chevrons.ZIndex = 3
		local inner = frame(
			face,
			{ BackgroundTransparency = 1, Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -6) }
		)
		C.corner(inner, Theme.CORNER_SMALL)
		C.stroke(inner, color.white, 1.2).Transparency = 0.15
		stroke = C.stroke(face, color.white, 2)
		stroke.Transparency = 0.1
	else
		face.BackgroundColor3 = color.abyss
		face.BackgroundTransparency = 0.15
		face.FontFace = font.uiBold
		face.TextSize = 14
		face.TextColor3 = color.white
		stroke = C.stroke(face, color.white, 1.5)
		stroke.Transparency = 0.5
	end
	local function baseColor(): Color3
		return if primary then fill else color.abyss
	end
	pressFeedback(face, scale, baseColor, function(hover)
		if primary then
			stroke.Color = color.white
			stroke.Transparency = if hover then 0 else 0.2
		else
			stroke.Transparency = if hover then 0 else Theme.STROKE_TRANSPARENCY
		end
	end)
	-- Couleur d'école appliquée après coup : on garde le style, l'accent passe dans le filet (secondaire).
	face:GetAttributeChangedSignal("Fill"):Connect(function()
		local newFill = face:GetAttribute("Fill")
		if not primary and typeof(newFill) == "Color3" then
			stroke.Color = Theme.lighten(newFill, 0.35)
		end
	end)
	return face
end

-- Bouton secondaire Gala (pilule nuit, filet or).
function C.secondaryButton(parent: Instance, label: string, order: number): TextButton
	return C.button(parent, label, color.night, order)
end

function C.setEnabled(face: TextButton, enabled: boolean)
	face.Active = enabled
	face.Interactable = enabled
	face.TextTransparency = if enabled then 0 else 0.5
	local primary = face:GetAttribute("Primary") == true
	face.BackgroundTransparency = if primary
		then (if enabled then 0 else 0.5)
		else (if enabled then 0.15 else 0.6)
end

-- Bouton principal crème (tirage, « Partir »…) : deux lignes, coût puis action ; badge promo facultatif.
export type CreamButton = {
	button: TextButton,
	setCost: (text: string?, short: boolean?) -> (),
	setAction: (text: string) -> (),
	setBadge: (text: string?) -> (),
	setEnabled: (enabled: boolean) -> (),
}

function C.creamButton(parent: Instance, action: string, order: number, size: Vector2?): CreamButton
	local s = size or Vector2.new(240, 66)
	local face = Instance.new("TextButton")
	face.Name = "CreamButton"
	face.Size = UDim2.fromOffset(s.X, s.Y)
	face.BackgroundColor3 = color.cream
	face.BorderSizePixel = 0
	face.AutoButtonColor = false
	face.Text = ""
	face.LayoutOrder = order
	face.Parent = parent
	C.corner(face, Theme.CORNER_SMALL)
	-- Tranche Arène : bande plus foncée sous la face.
	frame(face, {
		Name = "Tranche",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 5),
		BackgroundColor3 = color.cyanDeep,
		ZIndex = 1,
	})
	local shadow = C.stroke(face, color.white, 2)
	shadow.Transparency = 0.15
	local inner = frame(
		face,
		{ BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -12) }
	)
	C.corner(inner, Theme.CORNER_SMALL)
	local innerStroke = C.stroke(inner, color.white, 1.2)
	innerStroke.Transparency = 0.35
	local chevrons = C.text({
		text = "››",
		font = font.title,
		size = 22,
		color = color.night,
		parent = face,
	})
	chevrons.AutomaticSize = Enum.AutomaticSize.None
	chevrons.AnchorPoint = Vector2.new(0, 0.5)
	chevrons.Position = UDim2.new(0, 12, 0.48, 0)
	chevrons.Size = UDim2.fromOffset(26, 22)
	chevrons.TextXAlignment = Enum.TextXAlignment.Left
	chevrons.ZIndex = 3
	local scale = Instance.new("UIScale")
	scale.Parent = face

	local cost = C.text({
		text = "",
		font = font.ui,
		size = 15,
		color = color.slate,
		align = Enum.TextXAlignment.Center,
		parent = face,
	})
	cost.AutomaticSize = Enum.AutomaticSize.None
	cost.Size = UDim2.new(1, 0, 0.42, 0)
	cost.Position = UDim2.fromScale(0, 0.08)
	cost.TextYAlignment = Enum.TextYAlignment.Bottom
	local act = C.text({
		text = action,
		font = font.title,
		size = Theme.Size.pull,
		color = color.slate,
		align = Enum.TextXAlignment.Center,
		parent = face,
	})
	act.AutomaticSize = Enum.AutomaticSize.None
	act.Size = UDim2.new(1, 0, 0.5, 0)
	act.Position = UDim2.fromScale(0, 0.45)
	act.TextYAlignment = Enum.TextYAlignment.Top

	local badge = Instance.new("TextLabel")
	badge.AnchorPoint = Vector2.new(1, 0.5)
	badge.Position = UDim2.new(1, -6, 0, 2)
	badge.Size = UDim2.fromOffset(56, 22)
	badge.BackgroundColor3 = color.ember
	badge.FontFace = font.uiBold
	badge.TextSize = 12
	badge.TextColor3 = color.text
	badge.Visible = false
	badge.ZIndex = 3
	badge.Parent = face
	pill(badge)

	-- Reflet qui balaie le bouton (toutes les 4 s).
	local shine = frame(face, {
		BackgroundColor3 = color.text,
		BackgroundTransparency = 0.6,
		Size = UDim2.new(0, 24, 1, 0),
		Position = UDim2.new(-0.2, 0, 0, 0),
		Rotation = 18,
		ZIndex = 2,
	})
	face.ClipsDescendants = true
	task.spawn(function()
		while face.Parent do
			if not Theme.reducedMotion and face.Active then
				shine.Position = UDim2.new(-0.2, 0, 0, 0)
				Theme.tween(shine, Theme.Tween.shine, { Position = UDim2.new(1.2, 0, 0, 0) })
			end
			task.wait(4)
		end
	end)

	pressFeedback(face, scale, function()
		return color.cream
	end, function(hover)
		innerStroke.Color = if hover then color.gold else color.creamLine
	end)

	local function setCost(text: string?, short: boolean?)
		cost.Text = text or ""
		cost.TextColor3 = if short then color.ember else color.slate
		if text == nil or text == "" then
			act.Position = UDim2.fromScale(0, 0.25)
		else
			act.Position = UDim2.fromScale(0, 0.45)
		end
	end
	setCost(nil)
	return {
		button = face,
		setCost = setCost,
		setAction = function(text)
			act.Text = text
		end,
		setBadge = function(text)
			badge.Visible = text ~= nil
			badge.Text = text or ""
		end,
		setEnabled = function(enabled)
			face.Active = enabled
			face.BackgroundTransparency = if enabled then 0 else 0.5
			act.TextTransparency = if enabled then 0 else 0.5
		end,
	}
end

-- Bouton fermer rond (encre sur parchemin, crème sur nuit).
function C.closeButton(parent: Instance, _onDark: boolean?): TextButton
	local b = Instance.new("TextButton")
	b.Name = "Close"
	b.Size = UDim2.fromOffset(44, 44)
	-- Arène : carré rouge, croix blanche (onDark conservé pour compatibilité).
	b.BackgroundColor3 = color.red
	b.BackgroundTransparency = 0
	-- Icône v2 (24 px) dans la zone tactile 44 px ; texte « × » en repli si l'asset n'est pas encore là.
	local closeIcon = UIImages.get("ui_fermer")
	b.Text = if closeIcon then "" else "×"
	b.FontFace = font.title
	b.TextSize = 20
	b.TextColor3 = color.white
	b.AutoButtonColor = false
	b.Parent = parent
	if closeIcon then
		local icon = Instance.new("ImageLabel")
		icon.Name = "Icon"
		icon.BackgroundTransparency = 1
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
		icon.Size = UDim2.fromOffset(24, 24)
		icon.Image = closeIcon
		icon.Parent = b
	end
	C.corner(b, Theme.CORNER_SMALL)
	C.stroke(b, color.white, 1.5).Transparency = 0.25
	local scale = Instance.new("UIScale")
	scale.Parent = b
	pressFeedback(b, scale, function()
		return color.red
	end, function() end)
	return b
end

-- ─── Étiquette (capsule dorée) ─────────────────────────────────────────────

function C.tag(parent: Instance, text: string, order: number?): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = "Tag"
	t.AutomaticSize = Enum.AutomaticSize.X
	t.Size = UDim2.fromOffset(0, 26)
	-- Arène : étiquette blanche, texte nuit, capitales italiques.
	t.BackgroundColor3 = color.white
	t.BackgroundTransparency = 0
	t.FontFace = font.uiBold
	t.TextSize = Theme.Size.tag
	t.TextColor3 = color.night
	t.Text = text
	t.LayoutOrder = order or 0
	t.Parent = parent
	C.corner(t, Theme.CORNER_SMALL)
	C.padding(t, 16, 0)
	return t
end

-- ─── Rangée d'étoiles (rareté) ─────────────────────────────────────────────

function C.stars(parent: Instance, count: number, tint: Color3, size: number?, order: number?): Frame
	local s = size or 18
	local row = frame(parent, {
		Name = "Stars",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(count * (s + 2), s),
		LayoutOrder = order or 0,
	})
	C.list(row, 2, true)
	-- Sprite `star.png` (Montserrat n'a pas le glyphe « ★ » : la police de secours le rendait minuscule).
	local starId = UIImages.get("sprite_star")
	for i = 1, count do
		local star: GuiObject
		if starId then
			local image = Instance.new("ImageLabel")
			image.Image = starId
			image.ImageColor3 = tint
			image.ScaleType = Enum.ScaleType.Fit
			star = image
		else
			local text = Instance.new("TextLabel")
			text.FontFace = font.uiBold
			text.TextSize = s
			text.Text = "★"
			text.TextColor3 = tint
			star = text
		end
		star.BackgroundTransparency = 1
		star.Size = UDim2.fromOffset(s, s)
		star.LayoutOrder = i
		star.Parent = row
	end
	return row
end

-- ─── Bouton principal « physique » (spec § 2, PressButton) ─────────────────
-- Tranche foncée décalée de 6 px + face penchée + reflet + chevrons sprite + libellé (+ coût facultatif).
-- `frame` (posé par l'appelant) contient tout ; taille W + pente, H + 6.

export type PressButton = {
	frame: Frame,
	button: TextButton,
	setAction: (text: string) -> (),
	setCost: (text: string) -> (),
	-- Coût en étoile (sprite) : libellé numérique sans le glyphe « ★ ».
	setStarCost: (text: string) -> (),
	setEnabled: (enabled: boolean) -> (),
}

function C.pressButton(
	parent: Instance,
	size: Vector2,
	faceColor: Color3,
	deepColor: Color3,
	action: string
): PressButton
	local w, h = size.X, size.Y
	local skew = math.max(1, math.floor(h * Theme.SKEW))
	local holder = frame(parent, {
		Name = "PressButton",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w + skew, h + 6),
	})
	local edge = C.slant(holder, Vector2.new(w, h), deepColor, 0)
	edge.frame.Position = UDim2.fromOffset(0, 6)
	edge.frame.ZIndex = 1
	local face = C.slant(holder, Vector2.new(w, h), faceColor, 0)
	face.frame.ZIndex = 2
	local shine = frame(face.body, {
		Size = UDim2.new(1, 0, 0.45, 0),
		BackgroundColor3 = color.white,
		BackgroundTransparency = 0.72,
		ZIndex = 3,
	})
	shine.Name = "Shine"
	local chevronId = UIImages.get("sprite_chevron")
	if chevronId then
		-- Double chevron « » (maquettes Arene_*) : deux sprites de 22 px.
		for index, x in { 16, 30 } do
			local chevron = Instance.new("ImageLabel")
			chevron.Name = "Chevron" .. index
			chevron.BackgroundTransparency = 1
			chevron.Image = chevronId
			chevron.ImageColor3 = color.night
			chevron.AnchorPoint = Vector2.new(0, 0.5)
			chevron.Position = UDim2.new(0, x, 0.5, 0)
			chevron.Size = UDim2.fromOffset(22, 22)
			chevron.ZIndex = 4
			chevron.Parent = face.frame
		end
	end
	local actionLabel =
		C.text({ text = action, font = font.title, size = 22, color = color.night, parent = face.frame })
	actionLabel.AutomaticSize = Enum.AutomaticSize.None
	actionLabel.Position = UDim2.fromOffset(46, 0)
	actionLabel.Size = UDim2.new(1, -58, 1, 0)
	actionLabel.TextXAlignment = Enum.TextXAlignment.Center
	actionLabel.TextYAlignment = Enum.TextYAlignment.Center
	actionLabel.ZIndex = 4
	-- Coût libre (sous-titre sans étoile, ex. destination du bus).
	local costLabel =
		C.text({ text = "", font = font.uiBold, size = 17, color = color.night, parent = face.frame })
	costLabel.AutomaticSize = Enum.AutomaticSize.None
	costLabel.Position = UDim2.new(0, 46, 0.62, 0)
	costLabel.Size = UDim2.new(1, -58, 0, 20)
	costLabel.TextXAlignment = Enum.TextXAlignment.Center
	costLabel.ZIndex = 4
	-- Coût en étoile (sprite `star.png`, jamais le glyphe « ★ ») : étoile + nombre 900i 16, centrés.
	local starCost = Instance.new("Frame")
	starCost.Name = "StarCost"
	starCost.BackgroundTransparency = 1
	starCost.AnchorPoint = Vector2.new(0.5, 0)
	starCost.Position = UDim2.fromOffset(w / 2, math.floor(h * 0.62))
	starCost.Size = UDim2.fromOffset(120, 22)
	starCost.ZIndex = 4
	starCost.Visible = false
	starCost.Parent = face.frame
	local starList = Instance.new("UIListLayout")
	starList.FillDirection = Enum.FillDirection.Horizontal
	starList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	starList.VerticalAlignment = Enum.VerticalAlignment.Center
	starList.Padding = UDim.new(0, 5)
	starList.Parent = starCost
	local starIcon = Instance.new("ImageLabel")
	starIcon.Name = "Star"
	starIcon.BackgroundTransparency = 1
	starIcon.Image = UIImages.get("cur_notoriete")
		or UIImages.get("currency_notoriety")
		or UIImages.get("sprite_star")
		or ""
	starIcon.ImageColor3 = color.night
	starIcon.ScaleType = Enum.ScaleType.Fit
	starIcon.Size = UDim2.fromOffset(15, 15)
	starIcon.ZIndex = 5
	starIcon.Parent = starCost
	local starValue =
		C.text({ text = "", font = font.title, size = 16, color = color.night, parent = starCost })
	starValue.AutomaticSize = Enum.AutomaticSize.X
	starValue.Size = UDim2.fromOffset(0, 22)
	starValue.TextYAlignment = Enum.TextYAlignment.Center
	starValue.ZIndex = 5

	local button = Instance.new("TextButton")
	button.Name = "Hit"
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.ZIndex = 6
	button.Parent = holder
	local press = Instance.new("UIScale")
	press.Parent = face.frame
	button.MouseEnter:Connect(function()
		if button.Active then
			face.setColor(Theme.lighten(faceColor, 0.06))
		end
	end)
	button.MouseLeave:Connect(function()
		face.setColor(if button.Active then faceColor else color.nightLight)
		Theme.tween(press, Theme.Tween.pressUp, { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		if button.Active then
			Theme.tween(press, Theme.Tween.pressDown, { Scale = 0.97 })
		end
	end)
	button.MouseButton1Up:Connect(function()
		Theme.tween(press, Theme.Tween.pressUp, { Scale = 1 })
	end)

	local function layoutLabels()
		local hasCost = costLabel.Text ~= "" or starCost.Visible
		actionLabel.Size = if hasCost then UDim2.new(1, -58, 0, 26) else UDim2.new(1, -58, 1, 0)
		actionLabel.Position = if hasCost then UDim2.new(0, 46, 0.28, -6) else UDim2.fromOffset(46, 0)
	end
	return {
		frame = holder,
		button = button,
		setAction = function(text)
			actionLabel.Text = text
			-- Libellé long (« ALLER AU TERRAIN ») : 19 au lieu de 22 (spec § 5).
			actionLabel.TextSize = if (utf8.len(text) or #text) > 14 then 19 else 22
		end,
		setCost = function(text)
			starCost.Visible = false
			costLabel.Visible = true
			costLabel.Text = text
			layoutLabels()
		end,
		setStarCost = function(text)
			costLabel.Visible = false
			costLabel.Text = ""
			starCost.Visible = text ~= ""
			starValue.Text = text
			layoutLabels()
		end,
		setEnabled = function(enabled)
			button.Active = enabled
			button.Interactable = enabled
			face.setColor(if enabled then faceColor else color.nightLight)
			actionLabel.TextTransparency = if enabled then 0 else 0.5
			costLabel.TextTransparency = if enabled then 0 else 0.5
			starValue.TextTransparency = if enabled then 0 else 0.5
			starIcon.ImageTransparency = if enabled then 0 else 0.5
		end,
	}
end

-- ─── Habillage des cinématiques (REC-004) ──────────────────────────────────

-- Bandes cinéma penchées : bandeaux abyss légèrement inclinés (bord intérieur en diagonale) + filet d'accent.
-- Renvoie une fonction pour changer la couleur du filet.
function C.cinemaBars(gui: Instance, accent: Color3, zIndex: number?): (tint: Color3) -> ()
	local lines: { Frame } = {}
	for _, top in { true, false } do
		local bar = frame(gui, {
			Name = if top then "BarTop" else "BarBottom",
			BackgroundColor3 = color.abyss,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, if top then 0 else 1),
			Size = UDim2.fromScale(1.3, 0.2),
			Rotation = -2,
			ZIndex = zIndex or 1,
		})
		local line = frame(bar, {
			Name = "Filet",
			BackgroundColor3 = accent,
			AnchorPoint = Vector2.new(0, if top then 0 else 1),
			Position = UDim2.fromScale(0, if top then 1 else 0),
			Size = UDim2.new(1, 0, 0, 3),
			ZIndex = (zIndex or 1) + 1,
		})
		table.insert(lines, line)
	end
	return function(tint: Color3)
		for _, line in lines do
			line.BackgroundColor3 = tint
		end
	end
end

-- Éclat blanc en diagonale qui traverse l'écran (remplace le flash plein écran). Renvoie flash(force 0..1).
function C.diagonalFlash(gui: Instance, zIndex: number?): (strength: number) -> ()
	local wash = frame(gui, {
		Name = "FlashWash",
		BackgroundColor3 = color.white,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = zIndex or 8,
	})
	local streak = frame(gui, {
		Name = "FlashStreak",
		BackgroundColor3 = color.white,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromScale(0.35, 3),
		Rotation = 22,
		ZIndex = (zIndex or 8) + 1,
	})
	local gradient = Instance.new("UIGradient")
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = streak
	return function(strength: number)
		wash.BackgroundTransparency = 1 - strength * 0.45
		Theme.tween(wash, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
		streak.BackgroundTransparency = 1 - strength
		streak.Position = UDim2.fromScale(-0.3, 0.5)
		Theme.tween(
			streak,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = UDim2.fromScale(1.3, 0.5), BackgroundTransparency = 1 }
		)
	end
end

-- Bande de couleur qui balaie l'écran (alerte Légendaire+ du défilé), de gauche à droite.
function C.colorSweep(gui: Instance, tint: Color3, zIndex: number?)
	local band = frame(gui, {
		Name = "Sweep",
		BackgroundColor3 = tint,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(-0.4, 0.5),
		Size = UDim2.fromScale(0.5, 0.3),
		Rotation = -8,
		ZIndex = zIndex or 9,
	})
	Theme.tween(
		band,
		TweenInfo.new(0.55, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut),
		{ Position = UDim2.fromScale(1.4, 0.5) }
	)
	task.delay(0.6, function()
		band:Destroy()
	end)
end

-- Ruban penché de légende (PAYS / POSTE / CLUB, bandeau du défilé) : texte Montserrat 900i sur la couleur donnée.
export type Ribbon = {
	frame: Frame,
	label: TextLabel,
	set: (text: string, tint: Color3?) -> (),
	hide: () -> (),
}

function C.ribbon(parent: Instance, size: Vector2, tint: Color3, textSize: number?): Ribbon
	local slant = C.slant(parent, size, tint, 0.05)
	slant.frame.Visible = false
	local label = C.text({
		text = "",
		font = font.title,
		size = textSize or 30,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = slant.frame,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Size = UDim2.fromScale(1, 1)
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.ZIndex = 5
	return {
		frame = slant.frame,
		label = label,
		set = function(text: string, newTint: Color3?)
			if newTint then
				slant.setColor(newTint)
			end
			label.Text = ClubName.upper(text)
			slant.frame.Visible = text ~= ""
		end,
		hide = function()
			slant.frame.Visible = false
		end,
	}
end

-- ─── Capsule de monnaie (en haut à droite) ─────────────────────────────────

-- Spec Arène § 9 (UI-008) : barre penchée `night` 150×40, icône 48×48 qui déborde à gauche, nombre Montserrat
-- 900i 18 blanc aligné à droite à 34 px du bord, bloc « + » orange penché 26×30. Survol : +6 % de clarté.
-- À chaque gain : le nombre défile vers sa valeur (0,4 s) et l'icône bondit (1,25 → 1). Robux : jamais en capsule.

export type CurrencyKind = "prestige" | "notoriety"

export type Currency = {
	frame: Frame,
	-- Texte déjà formaté (compatibilité) : s'il contient un nombre, il est animé comme `setValue`.
	set: (value: string) -> (),
	setValue: (value: number) -> (),
	plus: TextButton,
}

-- Taille des capsules de monnaie : calée sur les maquettes Arene_* (deux capsules côte à côte à partir de x 1037).
local CURRENCY_W, CURRENCY_H = 112, 34
local CURRENCY_ICON = 24 -- guide v2 : 24 px dans la capsule

-- Séparateur de milliers (espace simple : l'espace fine n'est pas garantie dans la police embarquée).
function C.thousands(n: number): string
	local s = tostring(math.floor(math.abs(n)))
	local grouped = s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
	return (if n < 0 then "-" else "") .. grouped
end

-- Format court pour les capsules (la zone du nombre fait 76 px) : jusqu'à 999 999 en entier, puis « 1,2 M »,
-- « 3,4 Md » (virgule décimale, une décimale, zéro final retiré).
function C.shortAmount(n: number): string
	local abs = math.abs(n)
	if abs < 1e6 then
		return C.thousands(n)
	end
	local value, suffix = abs / 1e6, " M"
	if abs >= 1e9 then
		value, suffix = abs / 1e9, " Md"
	end
	local text = ("%.1f"):format(math.floor(value * 10) / 10):gsub("%.0$", ""):gsub("%.", ",")
	return (if n < 0 then "-" else "") .. text .. suffix
end

-- `kind` : "prestige" / "notoriety" (les anciens glyphes « ◆ » / « ★ » restent acceptés).
function C.currency(parent: Instance, kind: string, order: number?): Currency
	local resolved: CurrencyKind = if kind == "notoriety" or kind == "★" then "notoriety" else "prestige"
	local capsule = frame(parent, {
		Name = if resolved == "notoriety" then "Notoriety" else "Prestige",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CURRENCY_W, CURRENCY_H),
		LayoutOrder = order or 0,
	})

	local skew = math.max(1, math.floor(CURRENCY_H * Theme.SKEW))
	local bar = C.slant(capsule, Vector2.new(CURRENCY_W - skew, CURRENCY_H), color.night, 0.08)
	bar.frame.ZIndex = 1

	-- Icône + ombre légère, qui débordent à gauche (−14, −4). Clé v2 (cur_*) avec repli sur les anciennes.
	local iconKey = if resolved == "notoriety" then "cur_notoriete" else "cur_prestige"
	local iconId = UIImages.get(iconKey) or UIImages.get("currency_" .. resolved) or ""
	local shadow = Instance.new("ImageLabel")
	shadow.Name = "IconShadow"
	shadow.BackgroundTransparency = 1
	shadow.Image = iconId
	shadow.ImageColor3 = color.abyss
	shadow.ImageTransparency = 0.55
	shadow.Size = UDim2.fromOffset(CURRENCY_ICON, CURRENCY_ICON)
	shadow.Position = UDim2.fromOffset(-12 + 2, -1 + 3)
	shadow.ZIndex = 3
	shadow.Parent = capsule
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Image = iconId
	icon.Size = UDim2.fromOffset(CURRENCY_ICON, CURRENCY_ICON)
	icon.Position = UDim2.fromOffset(-12, -1)
	icon.ZIndex = 4
	icon.Parent = capsule
	local iconScale = Instance.new("UIScale")
	iconScale.Parent = icon

	local value = C.text({ text = "0", font = font.title, size = 15, color = color.white, parent = capsule })
	value.Name = "Value"
	value.AutomaticSize = Enum.AutomaticSize.None
	value.Position = UDim2.fromOffset(CURRENCY_ICON - 8, 0)
	value.Size = UDim2.fromOffset(CURRENCY_W - 34 - (CURRENCY_ICON - 8), CURRENCY_H)
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.TextYAlignment = Enum.TextYAlignment.Center
	value.TextWrapped = false
	value.TextTruncate = Enum.TextTruncate.None
	value.ZIndex = 5

	-- Bloc « + » orange penché 24×26, collé à droite.
	local plusH = 26
	local plusSkew = math.max(1, math.floor(plusH * Theme.SKEW))
	local plus = Instance.new("TextButton")
	plus.Name = "Plus"
	plus.AnchorPoint = Vector2.new(1, 0.5)
	plus.Position = UDim2.new(1, -4, 0.5, 0)
	plus.Size = UDim2.fromOffset(24, plusH)
	plus.BackgroundTransparency = 1
	plus.Text = ""
	plus.AutoButtonColor = false
	plus.ZIndex = 5
	plus.Parent = capsule
	local plusBody = C.slant(plus, Vector2.new(24 - plusSkew, plusH), color.orange, 0)
	plusBody.frame.ZIndex = 5
	local plusLabel = C.text({ text = "+", font = font.title, size = 16, color = color.night, parent = plus })
	plusLabel.AutomaticSize = Enum.AutomaticSize.None
	plusLabel.Size = UDim2.fromScale(1, 1)
	plusLabel.TextXAlignment = Enum.TextXAlignment.Center
	plusLabel.TextYAlignment = Enum.TextYAlignment.Center
	plusLabel.ZIndex = 7
	-- Icône « + » v2 (16 px) ; repli sur le texte « + ».
	local plusIcon = UIImages.get("ui_plus")
	if plusIcon then
		local plusIconLabel = Instance.new("ImageLabel")
		plusIconLabel.Name = "PlusIcon"
		plusIconLabel.BackgroundTransparency = 1
		plusIconLabel.AnchorPoint = Vector2.new(0.5, 0.5)
		plusIconLabel.Position = UDim2.fromScale(0.5, 0.5)
		plusIconLabel.Size = UDim2.fromOffset(16, 16)
		plusIconLabel.ScaleType = Enum.ScaleType.Fit
		plusIconLabel.Image = plusIcon
		plusIconLabel.ZIndex = 8
		plusIconLabel.Parent = plus
		plusLabel.Visible = false
	end

	-- Survol : la capsule s'éclaire de 6 %.
	local hoverColor = color.night:Lerp(color.white, 0.06)
	capsule.MouseEnter:Connect(function()
		bar.setColor(hoverColor)
	end)
	capsule.MouseLeave:Connect(function()
		bar.setColor(color.night)
	end)

	-- Défilement du nombre.
	local shown = Instance.new("NumberValue")
	shown.Name = "Shown"
	shown.Parent = capsule
	local current: number? = nil
	shown.Changed:Connect(function(n: number)
		value.Text = C.shortAmount(math.floor(n + 0.5))
	end)
	local function setValue(n: number)
		local previous = current
		current = n
		if previous == nil or Theme.reducedMotion then
			shown.Value = n
			value.Text = C.shortAmount(n)
			return
		end
		if n == previous then
			return
		end
		Theme.tween(shown, Theme.Tween.count, { Value = n })
		if n > previous then
			iconScale.Scale = 1.25
			Theme.tween(iconScale, Theme.Tween.bounce, { Scale = 1 })
		end
	end

	return {
		frame = capsule,
		set = function(text: string)
			local digits = text:gsub("[^%d%-]", "")
			local n = tonumber(digits)
			if n then
				setValue(n)
			else
				current = nil
				value.Text = text
			end
		end,
		setValue = setValue,
		plus = plus,
	}
end

-- ─── Fenêtre « parchemin » (détails, taux, historique) ─────────────────────
-- Voile abyss derrière, panneau crème, filet or foncé intérieur, titre + sous-titre + ornement, bouton fermer.

export type Parchment = { gui: Frame, body: Frame, close: TextButton, dismiss: () -> () }

function C.parchment(parent: Instance, title: string, subtitle: string?, width: number?): Parchment
	local veil = frame(parent, {
		Name = "Parchment",
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Active = true,
		ZIndex = 40,
	})
	Theme.tween(veil, Theme.Tween.window, { BackgroundTransparency = Theme.WINDOW_VEIL })
	local panel = frame(veil, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width or 820, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.04,
		ZIndex = 41,
	})
	C.corner(panel, Theme.CORNER)
	C.stroke(panel, color.white, 1.5).Transparency = 0.35
	local inset = frame(panel, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		ZIndex = 41,
	})
	C.corner(inset, Theme.CORNER - 2)
	C.stroke(inset, color.cyan, 1.2).Transparency = 0.5
	local scale = Instance.new("UIScale")
	scale.Scale = 0.96
	scale.Parent = panel
	Theme.tween(scale, Theme.Tween.window, { Scale = 1 })

	local body = frame(panel, {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 42,
	})
	C.padding(body, 40, 34)
	C.list(body, 10)
	C.text({
		text = title,
		font = font.title,
		size = Theme.Size.window,
		color = color.white,
		order = 1,
		parent = body,
	})
	if subtitle then
		C.text({
			text = subtitle,
			font = font.subtitle,
			size = 18,
			color = color.cyan,
			order = 2,
			parent = body,
		})
	end
	C.ornament(body, 3, color.cyan)

	local close = C.closeButton(panel)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -26, 0, 26)
	close.ZIndex = 45

	local function dismiss()
		Theme.tween(veil, Theme.Tween.close, { BackgroundTransparency = 1 })
		Theme.tween(scale, Theme.Tween.close, { Scale = 0.96 })
		task.delay(Theme.Tween.close.Time, function()
			veil:Destroy()
		end)
	end
	close.Activated:Connect(dismiss)
	return { gui = veil, body = body, close = close, dismiss = dismiss }
end

-- ─── Badge de rareté (API historique stamp) : étiquette nuit, filet et texte de la rareté ───

export type Stamp = {
	frame: Frame,
	set: (label: string, ink: Color3) -> (),
	slam: () -> (),
}

function C.stamp(parent: Instance, width: number?): Stamp
	local root = frame(parent, {
		Name = "Badge",
		BackgroundColor3 = color.nightLight,
		BackgroundTransparency = 0,
		Size = UDim2.fromOffset(width or 132, 28),
	})
	C.corner(root, Theme.CORNER_SMALL)
	local stroke = C.stroke(root, color.white, 1.5)
	stroke.Transparency = 0.25
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = font.uiBold
	label.TextSize = 13
	label.TextColor3 = color.night
	label.Text = ""
	label.Parent = root
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local function set(text: string, ink: Color3)
		-- Arène : bloc plein de la rareté, texte nuit.
		root.BackgroundColor3 = ink
		label.Text = text
		label.TextColor3 = color.night
		stroke.Color = color.white
	end
	local token = 0
	local function slam()
		token += 1
		local mine = token
		scale.Scale = 1.4
		label.TextTransparency = 1
		Theme.tween(scale, Theme.Tween.reveal, { Scale = 1 })
		Theme.tween(label, Theme.Tween.fade, { TextTransparency = 0 })
		task.delay(Theme.Tween.reveal.Time, function()
			if mine == token then
				scale.Scale = 1
			end
		end)
	end
	return { frame = root, set = set, slam = slam }
end

-- ─── Jauge de stat segmentée (12 crans) ────────────────────────────────────

local SEGMENTS = 12

function C.statRow(parent: Instance, labelText: string, order: number): (value: number, max: number) -> ()
	local row =
		frame(parent, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = order })
	local name = C.text({ text = labelText, font = font.uiBold, size = 14, parent = row })
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Size = UDim2.new(0.34, 0, 1, 0)
	name.TextYAlignment = Enum.TextYAlignment.Center
	local bar = frame(row, {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0.34, 0, 0.5, 0),
		Size = UDim2.new(0.52, 0, 0, 10),
	})
	C.list(bar, 2, true)
	local segments: { Frame } = {}
	for i = 1, SEGMENTS do
		local seg = frame(
			bar,
			{ Size = UDim2.new(1 / SEGMENTS, -2, 1, 0), BackgroundColor3 = color.nightLight, LayoutOrder = i }
		)
		C.corner(seg, 3)
		segments[i] = seg
	end
	local valueLabel =
		C.text({ text = "0", font = font.ui, size = 17, align = Enum.TextXAlignment.Right, parent = row })
	valueLabel.AutomaticSize = Enum.AutomaticSize.None
	valueLabel.AnchorPoint = Vector2.new(1, 0)
	valueLabel.Position = UDim2.fromScale(1, 0)
	valueLabel.Size = UDim2.new(0.13, 0, 1, 0)
	valueLabel.TextYAlignment = Enum.TextYAlignment.Center
	return function(value: number, max: number)
		valueLabel.Text = tostring(value)
		local filled = math.clamp(math.round(value / max * SEGMENTS), 0, SEGMENTS)
		for i, seg in segments do
			seg.BackgroundColor3 = if i <= filled then color.cyan else color.nightLight
		end
	end
end

-- ─── Jauge continue ────────────────────────────────────────────────────────

function C.meter(parent: Instance, order: number, fill: Color3): (ratio: number) -> ()
	local track = frame(
		parent,
		{ Size = UDim2.new(1, 0, 0, 8), BackgroundColor3 = color.creamLine, LayoutOrder = order }
	)
	pill(track)
	local bar = frame(track, {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = if Theme.luminance(fill) > 0.85 then color.goldDeep else fill,
	})
	pill(bar)
	return function(ratio: number)
		Theme.tween(bar, Theme.Tween.open, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) })
	end
end

-- ─── Effets ────────────────────────────────────────────────────────────────

-- Secousse courte (anticipation / impact). Coupée si « Réduire les animations ».
local shakeTokens: { [GuiObject]: number } = {}

function C.shake(target: GuiObject, amplitude: number, duration: number)
	if Theme.reducedMotion then
		return
	end
	local origin = target:GetAttribute("ShakeOrigin")
	if typeof(origin) ~= "UDim2" then
		origin = target.Position
		target:SetAttribute("ShakeOrigin", origin)
	end
	local rest = origin :: UDim2
	local token = (shakeTokens[target] or 0) + 1
	shakeTokens[target] = token
	task.spawn(function()
		local start = os.clock()
		while os.clock() - start < duration and shakeTokens[target] == token do
			target.Position = rest
				+ UDim2.fromOffset(math.random(-amplitude, amplitude), math.random(-amplitude, amplitude))
			task.wait(0.03)
		end
		if shakeTokens[target] == token then
			target.Position = rest
		end
	end)
end

-- Ouverture d'un écran : fondu + montée (charte, 0,25 s Quint Out).
function C.popIn(target: GuiObject)
	local scale = target:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = target
	if Theme.reducedMotion then
		scale.Scale = 1
		return
	end
	scale.Scale = 0.96
	TweenService:Create(scale, Theme.Tween.open, { Scale = 1 }):Play()
end

-- ─── Écusson d'école (dessiné sans image) ──────────────────────────────────

export type Crest = {
	frame: Frame,
	set: (palette: Schools.Palette, crest: Schools.Crest) -> (),
}

local function plate(parent: Instance, fill: Color3, zIndex: number): Frame
	return frame(parent, { BackgroundColor3 = fill, ZIndex = zIndex })
end

local function round(target: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
end

function C.crest(parent: Instance, size: number): Crest
	local root = frame(parent, {
		Name = "Crest",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, math.floor(size * 1.15)),
	})
	local content: Frame? = nil

	local function set(palette: Schools.Palette, crest: Schools.Crest)
		if content then
			content:Destroy()
		end
		local holder = frame(root, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
		content = holder
		local emblemCenter = Vector2.new(0.5, 0.5)
		if crest.shape == "round" then
			local body = plate(holder, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size, size)
			round(body)
			C.stroke(body, color.gold, 1.5)
			local ring = plate(body, palette.primary, 2)
			ring.BackgroundTransparency = 1
			ring.Position = UDim2.fromOffset(5, 5)
			ring.Size = UDim2.new(1, -10, 1, -10)
			round(ring)
			C.stroke(ring, palette.secondary, 1.5)
		elseif crest.shape == "diamond" then
			local body = plate(holder, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size * 0.72, size * 0.72)
			body.Rotation = 45
			C.stroke(body, color.gold, 1.5)
			local inner = plate(body, palette.primary, 2)
			inner.BackgroundTransparency = 1
			inner.Position = UDim2.fromOffset(4, 4)
			inner.Size = UDim2.new(1, -8, 1, -8)
			C.stroke(inner, palette.secondary, 1.5)
		elseif crest.shape == "square" then
			local body = plate(holder, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size * 0.9, size * 0.9)
			C.corner(body, 4)
			C.stroke(body, color.gold, 1.5)
			local band = plate(body, palette.secondary, 2)
			band.Position = UDim2.fromScale(0, 0.72)
			band.Size = UDim2.fromScale(1, 0.14)
			emblemCenter = Vector2.new(0.5, 0.42)
		else -- shield
			local height = root.Size.Y.Offset
			local topHeight = math.floor(height * 0.58)
			local point = plate(holder, palette.primary, 1)
			point.AnchorPoint = Vector2.new(0.5, 0.5)
			point.Position = UDim2.fromOffset(size / 2, height - size / 2)
			point.Size = UDim2.fromOffset(size * 0.707, size * 0.707)
			point.Rotation = 45
			C.stroke(point, color.gold, 1.5)
			local top = plate(holder, palette.primary, 2)
			top.Size = UDim2.fromOffset(size, topHeight)
			C.stroke(top, color.gold, 1.5)
			local chief = plate(top, palette.secondary, 3)
			chief.Size = UDim2.new(1, 0, 0, math.max(4, math.floor(size * 0.1)))
			emblemCenter = Vector2.new(0.5, 0.46)
		end
		local emblem = Instance.new("TextLabel")
		emblem.BackgroundTransparency = 1
		emblem.AnchorPoint = Vector2.new(0.5, 0.5)
		emblem.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		emblem.Size = UDim2.fromScale(0.62, 0.42)
		emblem.FontFace = font.title
		emblem.TextScaled = true
		emblem.TextColor3 = palette.secondary
		emblem.Text = crest.emblem
		emblem.ZIndex = 5
		emblem.Parent = holder
	end
	return { frame = root, set = set }
end

-- ─── Drapeau (bandes dessinées) ────────────────────────────────────────────

export type FlagWidget = {
	frame: Frame,
	set: (flag: Countries.Flag) -> (),
}

function C.flag(parent: Instance, width: number, height: number): FlagWidget
	local root = frame(parent, {
		Name = "Flag",
		BackgroundColor3 = color.text,
		Size = UDim2.fromOffset(width, height),
		ClipsDescendants = true,
	})
	C.corner(root, 3)
	C.stroke(root, color.gold, 1.2)
	local content: Frame? = nil

	local function set(flag: Countries.Flag)
		if content then
			content:Destroy()
		end
		local holder = frame(root, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
		content = holder
		local total = 0
		for i in flag.stripes do
			total += if flag.weights then flag.weights[i] else 1
		end
		local offset = 0
		for i, stripeColor in flag.stripes do
			local share = (if flag.weights then flag.weights[i] else 1) / total
			local stripe = plate(holder, stripeColor, 1)
			if flag.vertical then
				stripe.Position = UDim2.fromScale(offset, 0)
				stripe.Size = UDim2.fromScale(share, 1)
			else
				stripe.Position = UDim2.fromScale(0, offset)
				stripe.Size = UDim2.fromScale(1, share)
			end
			offset += share
		end
		if flag.disc then
			local diameter = math.floor(height * 0.6)
			local disc = plate(holder, flag.disc, 2)
			disc.AnchorPoint = Vector2.new(0.5, 0.5)
			disc.Position = UDim2.fromScale(0.5, 0.5)
			disc.Size = UDim2.fromOffset(diameter, diameter)
			round(disc)
		end
		if flag.cross then
			local thickness = math.max(2, math.floor(height * 0.2))
			local horizontal = plate(holder, flag.cross, 2)
			horizontal.AnchorPoint = Vector2.new(0, 0.5)
			horizontal.Position = UDim2.fromScale(0, 0.5)
			horizontal.Size = UDim2.new(1, 0, 0, thickness)
			local vertical = plate(holder, flag.cross, 2)
			vertical.AnchorPoint = Vector2.new(0.5, 0)
			vertical.Position = UDim2.fromScale(0.5, 0)
			vertical.Size = UDim2.new(0, thickness, 1, 0)
		end
	end
	return { frame = root, set = set }
end

return C
