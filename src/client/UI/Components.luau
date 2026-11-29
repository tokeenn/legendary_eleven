--!strict
-- Composants de l'UI « Gala » (docs/design/ART_DIRECTION.md, section 4). Couleurs, polices et tweens : Theme.
-- Les API historiques (paperCard, button, banner, stamp…) sont conservées et restylées ;
-- composants Gala : creamButton, secondaryButton, currency, tag, ornament, veil, stars, parchment, closeButton.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Schools = require(Config:WaitForChild("Schools"))
local Countries = require(Config:WaitForChild("Countries"))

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

-- ─── Ornement : filet or, losange à chaque bout, losange évidé au centre ───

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
	-- Ombre douce tout autour (nuit 0,5).
	local shadow = frame(holder, {
		Name = "Shadow",
		BackgroundColor3 = color.night,
		BackgroundTransparency = Theme.SHADOW_TRANSPARENCY,
		Position = UDim2.fromOffset(-Theme.SHADOW, -Theme.SHADOW + 2),
		Size = UDim2.new(1, Theme.SHADOW * 2, 1, Theme.SHADOW * 2),
		ZIndex = 1,
	})
	C.corner(shadow, Theme.CORNER + Theme.SHADOW)

	local card = frame(holder, {
		Name = "Card",
		BackgroundColor3 = fill or color.cream,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		ZIndex = 2,
	})
	C.corner(card)
	-- Filet intérieur or foncé (inset 6 px).
	local inner = frame(card, {
		Name = "Inset",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(6, 6),
		Size = UDim2.new(1, -12, 1, -12),
		ZIndex = 2,
	})
	C.corner(inner, Theme.CORNER - 4)
	C.stroke(inner, color.goldDeep, 1).Transparency = 0.35
	return holder, card
end

-- Ancienne pince de porte-bloc : retirée. Conservée pour compatibilité.
function C.clip(_holder: Frame) end

-- ─── En-tête de fiche (API historique banner) ──────────────────────────────
-- Étiquette (BuilderSans, or foncé, capitales) → titre Merriweather → ornement aux couleurs de l'école.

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
		color = color.goldDeep,
		order = 1,
		parent = slot,
	})
	local title = C.text({
		text = "",
		font = font.title,
		size = Theme.Size.window,
		color = color.ink,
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
	local primary = Theme.luminance(fill) >= 0.6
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
	pill(face)
	local scale = Instance.new("UIScale")
	scale.Parent = face

	local stroke: UIStroke
	if primary then
		face.BackgroundColor3 = color.cream
		face.FontFace = font.title
		face.TextSize = 19
		face.TextColor3 = color.slate
		-- Filet intérieur crème + ombre nuit tout autour.
		local inner = frame(
			face,
			{ BackgroundTransparency = 1, Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -6) }
		)
		pill(inner)
		C.stroke(inner, color.creamLine, 1.2)
		stroke = C.stroke(face, color.night, 3)
		stroke.Transparency = 0.5
	else
		face.BackgroundColor3 = color.night
		face.BackgroundTransparency = 0.4
		face.FontFace = font.ui
		face.TextSize = 15
		face.TextColor3 = color.cream
		stroke = C.stroke(face, color.gold, 1.3)
		stroke.Transparency = Theme.STROKE_TRANSPARENCY
	end
	local function baseColor(): Color3
		return if primary then color.cream else color.night
	end
	pressFeedback(face, scale, baseColor, function(hover)
		if primary then
			stroke.Color = if hover then color.gold else color.night
			stroke.Transparency = if hover then 0.1 else 0.5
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
		else (if enabled then 0.4 else 0.7)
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
	pill(face)
	local shadow = C.stroke(face, color.night, 3)
	shadow.Transparency = 0.5
	local inner = frame(
		face,
		{ BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8) }
	)
	pill(inner)
	local innerStroke = C.stroke(inner, color.creamLine, 1.2)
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
function C.closeButton(parent: Instance, onDark: boolean?): TextButton
	local b = Instance.new("TextButton")
	b.Name = "Close"
	b.Size = UDim2.fromOffset(44, 44)
	b.BackgroundColor3 = if onDark then color.night else color.ink
	b.BackgroundTransparency = if onDark then 0.4 else 0
	b.Text = "✕"
	b.FontFace = font.uiBold
	b.TextSize = 20
	b.TextColor3 = color.cream
	b.AutoButtonColor = false
	b.Parent = parent
	pill(b)
	if onDark then
		C.stroke(b, color.gold, 1.3)
	end
	local scale = Instance.new("UIScale")
	scale.Parent = b
	pressFeedback(b, scale, function()
		return if onDark then color.night else color.ink
	end, function() end)
	return b
end

-- ─── Étiquette (capsule dorée) ─────────────────────────────────────────────

function C.tag(parent: Instance, text: string, order: number?): TextLabel
	local t = Instance.new("TextLabel")
	t.Name = "Tag"
	t.AutomaticSize = Enum.AutomaticSize.X
	t.Size = UDim2.fromOffset(0, 26)
	t.BackgroundColor3 = color.night
	t.BackgroundTransparency = 0.6
	t.FontFace = font.uiBold
	t.TextSize = Theme.Size.tag
	t.TextColor3 = color.gold
	t.Text = text
	t.LayoutOrder = order or 0
	t.Parent = parent
	pill(t)
	C.stroke(t, color.gold, 1.2)
	C.padding(t, 18, 0)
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
	for i = 1, count do
		local star = Instance.new("TextLabel")
		star.BackgroundTransparency = 1
		star.Size = UDim2.fromOffset(s, s)
		star.FontFace = font.uiBold
		star.TextSize = s
		star.Text = "★"
		star.TextColor3 = tint
		star.LayoutOrder = i
		star.Parent = row
	end
	return row
end

-- ─── Capsule de monnaie (en haut à droite) ─────────────────────────────────

export type Currency = { frame: Frame, set: (value: string) -> (), plus: TextButton }

function C.currency(parent: Instance, icon: string, order: number?): Currency
	local capsule = frame(parent, {
		Name = "Currency",
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.38,
		Size = UDim2.fromOffset(150, 36),
		LayoutOrder = order or 0,
	})
	pill(capsule)
	local s = C.stroke(capsule, color.gold, 1.2)
	s.Transparency = 0.45
	local glyph = C.text({ text = icon, font = font.uiBold, size = 18, color = color.gold, parent = capsule })
	glyph.AutomaticSize = Enum.AutomaticSize.None
	glyph.Size = UDim2.fromOffset(26, 36)
	glyph.Position = UDim2.fromOffset(10, 0)
	glyph.TextYAlignment = Enum.TextYAlignment.Center
	local value = C.text({ text = "0", font = font.ui, size = 16, color = color.text, parent = capsule })
	value.AutomaticSize = Enum.AutomaticSize.None
	value.Size = UDim2.new(1, -80, 1, 0)
	value.Position = UDim2.fromOffset(38, 0)
	value.TextYAlignment = Enum.TextYAlignment.Center
	local plus = Instance.new("TextButton")
	plus.AnchorPoint = Vector2.new(1, 0.5)
	plus.Position = UDim2.new(1, -5, 0.5, 0)
	plus.Size = UDim2.fromOffset(26, 26)
	plus.BackgroundColor3 = color.gold
	plus.Text = "+"
	plus.FontFace = font.uiBold
	plus.TextSize = 16
	plus.TextColor3 = color.slate
	plus.AutoButtonColor = true
	plus.Parent = capsule
	pill(plus)
	return {
		frame = capsule,
		set = function(text)
			value.Text = text
		end,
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
		BackgroundColor3 = color.cream,
		ZIndex = 41,
	})
	C.corner(panel, Theme.CORNER)
	local inset = frame(panel, {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 1, -20),
		ZIndex = 41,
	})
	C.corner(inset, Theme.CORNER - 6)
	C.stroke(inset, color.goldDeep, 1.2).Transparency = 0.2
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
		color = color.ink,
		order = 1,
		parent = body,
	})
	if subtitle then
		C.text({
			text = subtitle,
			font = font.subtitle,
			size = 18,
			color = color.goldDeep,
			order = 2,
			parent = body,
		})
	end
	C.ornament(body, 3, color.goldDeep)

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
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.35,
		Size = UDim2.fromOffset(width or 132, 28),
	})
	pill(root)
	local stroke = C.stroke(root, color.gold, 1.3)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = font.uiBold
	label.TextSize = 13
	label.TextColor3 = color.gold
	label.Text = ""
	label.Parent = root
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local function set(text: string, ink: Color3)
		label.Text = text
		label.TextColor3 = Theme.lighten(ink, 0.25)
		stroke.Color = ink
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
			{ Size = UDim2.new(1 / SEGMENTS, -2, 1, 0), BackgroundColor3 = color.creamLine, LayoutOrder = i }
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
			seg.BackgroundColor3 = if i <= filled then color.goldDeep else color.creamLine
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
