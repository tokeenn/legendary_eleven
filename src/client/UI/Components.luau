--!strict
-- Composants de l'UI « Le carnet du coach ». Toutes les couleurs/polices viennent de Theme.

local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.Theme)
local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Schools = require(Config:WaitForChild("Schools"))
local Countries = require(Config:WaitForChild("Countries"))

local C = {}

local color = Theme.Color

-- ─── Primitives ────────────────────────────────────────────────────────────

function C.stroke(parent: GuiObject, strokeColor: Color3?, thickness: number?): UIStroke
	local s = Instance.new("UIStroke")
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Miter
	s.Color = strokeColor or color.ink
	s.Thickness = thickness or Theme.STROKE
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

-- Petit trait d'encre horizontal (séparateur de section / soulignement de formulaire).
function C.rule(parent: Instance, order: number, ruleColor: Color3?, thickness: number?): Frame
	local r = Instance.new("Frame")
	r.Size = UDim2.new(1, 0, 0, thickness or 2)
	r.BackgroundColor3 = ruleColor or color.ink
	r.BorderSizePixel = 0
	r.LayoutOrder = order
	r.Parent = parent
	return r
end

-- Coins arrondis (style « Campus »).
function C.corner(target: GuiObject, radius: number?): UICorner
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or Theme.CORNER)
	c.Parent = target
	return c
end

-- ─── Fiche : panneau blanc arrondi, ombre marine nette ─────────────────────

-- Renvoie (holder, card) : holder se positionne, card reçoit le contenu.
function C.paperCard(parent: Instance, fill: Color3?): (Frame, Frame)
	local holder = Instance.new("Frame")
	holder.Name = "CardHolder"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Parent = parent

	local shadow = Instance.new("Frame")
	shadow.Name = "Shadow"
	shadow.BackgroundColor3 = color.ink
	shadow.BackgroundTransparency = Theme.SHADOW_TRANSPARENCY
	shadow.BorderSizePixel = 0
	shadow.Position = UDim2.fromOffset(0, Theme.SHADOW)
	-- Taille en Scale : suit la carte à toute échelle et n'entre pas dans l'AutomaticSize du holder.
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.ZIndex = 1
	shadow.Parent = holder
	C.corner(shadow)

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BackgroundColor3 = fill or color.paper
	card.BorderSizePixel = 0
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.ZIndex = 2
	card.Parent = holder
	C.corner(card)
	C.stroke(card, color.rule, 2)

	return holder, card
end

-- Ancienne pince de porte-bloc (DA « carnet ») : retirée du style « Campus ». Conservée pour compatibilité.
function C.clip(_holder: Frame) end

-- ─── Bandeau de l'école ────────────────────────────────────────────────────

function C.banner(parent: Instance, order: number): (TextLabel, TextLabel, Frame)
	local slot = Instance.new("Frame")
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.new(1, 0, 0, 74)
	slot.LayoutOrder = order
	slot.Parent = parent

	local band = Instance.new("Frame")
	band.AnchorPoint = Vector2.new(0.5, 0.5)
	band.Position = UDim2.fromScale(0.5, 0.5)
	band.Size = UDim2.new(1, 0, 0, 66)
	band.BorderSizePixel = 0
	band.Parent = slot
	Theme.bindSchool(band, "BackgroundColor3", "primary")
	C.corner(band, Theme.CORNER_SMALL)
	C.padding(band, 16, 6)

	-- Petit trait d'accent sous le titre (couleur secondaire de l'école).
	local stripe = Instance.new("Frame")
	stripe.AnchorPoint = Vector2.new(0, 1)
	stripe.Position = UDim2.new(0, 0, 1, -2)
	stripe.Size = UDim2.fromOffset(56, 4)
	stripe.BorderSizePixel = 0
	stripe.Parent = band
	Theme.bindSchool(stripe, "BackgroundColor3", "secondary")
	C.corner(stripe, 2)

	local subtitle = C.text({
		text = "",
		font = Theme.Font.label,
		size = 14,
		parent = band,
	})
	subtitle.Position = UDim2.fromOffset(0, 0)
	Theme.bindSchool(subtitle, "TextColor3", "secondary")

	local title = C.text({
		text = "",
		font = Theme.Font.display,
		size = 30,
		color = color.white,
		parent = band,
	})
	title.Position = UDim2.fromOffset(0, 18)
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.TextWrapped = false

	return title, subtitle, band
end

-- ─── Bouton physique (la face descend sur son ombre) ───────────────────────

function C.button(parent: Instance, label: string, fill: Color3, order: number): TextButton
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH)
	root.LayoutOrder = order
	root.Parent = parent

	local shadow = Instance.new("Frame")
	shadow.BackgroundColor3 = color.ink
	shadow.BackgroundTransparency = 0.45
	shadow.BorderSizePixel = 0
	shadow.Position = UDim2.fromOffset(0, Theme.BUTTON_DEPTH)
	shadow.Size = UDim2.new(1, 0, 1, -Theme.BUTTON_DEPTH)
	shadow.Parent = root
	C.corner(shadow, Theme.CORNER_SMALL)

	local face = Instance.new("TextButton")
	face.Size = UDim2.new(1, 0, 1, -Theme.BUTTON_DEPTH)
	face.BackgroundColor3 = fill
	face.BorderSizePixel = 0
	face.AutoButtonColor = false
	face.FontFace = Theme.Font.display
	face.TextSize = 20
	face.TextColor3 = color.white
	face.Text = label
	face.ZIndex = 2
	face:SetAttribute("Fill", fill)
	face.Parent = root
	C.corner(face, Theme.CORNER_SMALL)
	-- La couleur peut changer après coup (boutons aux couleurs de l'école).
	face:GetAttributeChangedSignal("Fill"):Connect(function()
		local newFill = face:GetAttribute("Fill")
		if face.Active and typeof(newFill) == "Color3" then
			face.BackgroundColor3 = newFill
		end
	end)

	local up = UDim2.fromOffset(0, 0)
	local down = UDim2.fromOffset(0, Theme.BUTTON_DEPTH)
	local current: Tween? = nil
	local function move(target: UDim2)
		if current then
			current:Cancel()
		end
		current = TweenService:Create(face, Theme.Tween.snap, { Position = target })
		current:Play()
	end
	face.MouseButton1Down:Connect(function()
		if face.Active then
			move(down)
		end
	end)
	face.MouseButton1Up:Connect(function()
		move(up)
	end)
	face.MouseLeave:Connect(function()
		move(up)
	end)
	-- Sur tactile, MouseButton1Up/MouseLeave ne sont pas garantis : on remonte aussi au clic.
	face.Activated:Connect(function()
		move(up)
	end)

	return face
end

function C.setEnabled(face: TextButton, enabled: boolean)
	face.Active = enabled
	face.Interactable = enabled
	if not enabled then
		face.Position = UDim2.new()
	end
	local fill = face:GetAttribute("Fill")
	face.BackgroundColor3 = if enabled and typeof(fill) == "Color3" then fill else color.pencil
	face.TextTransparency = if enabled then 0 else 0.35
end

-- ─── Badge de rareté (pastille pleine, apparition « pop ») ─────────────────
-- Même interface que l'ancien tampon : set(libellé, couleur) et slam() pour l'apparition.

export type Stamp = {
	frame: Frame,
	set: (label: string, ink: Color3) -> (),
	slam: () -> (),
}

function C.stamp(parent: Instance, width: number?): Stamp
	local frame = Instance.new("Frame")
	frame.Name = "Badge"
	frame.BackgroundColor3 = color.pencil
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(width or 132, 30)
	frame.Parent = parent
	C.corner(frame, 15)

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Font.display
	label.TextSize = 16
	label.TextColor3 = color.white
	label.Text = ""
	label.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Parent = frame

	local function set(text: string, ink: Color3)
		label.Text = text
		frame.BackgroundColor3 = ink
	end

	local slamToken = 0
	local function slam()
		slamToken += 1
		local token = slamToken
		scale.Scale = 1.8
		frame.BackgroundTransparency = 1
		label.TextTransparency = 1
		TweenService:Create(scale, Theme.Tween.slam, { Scale = 0.94 }):Play()
		TweenService:Create(frame, Theme.Tween.slam, { BackgroundTransparency = 0 }):Play()
		TweenService:Create(label, Theme.Tween.slam, { TextTransparency = 0 }):Play()
		task.delay(Theme.Tween.slam.Time, function()
			if token == slamToken then
				TweenService:Create(scale, Theme.Tween.settle, { Scale = 1 }):Play()
			end
		end)
	end

	return { frame = frame, set = set, slam = slam }
end

-- ─── Jauge de stat segmentée (12 crans) ────────────────────────────────────

local SEGMENTS = 12

function C.statRow(parent: Instance, labelText: string, order: number): (value: number, max: number) -> ()
	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, 0, 0, 24)
	row.LayoutOrder = order
	row.Parent = parent

	local name = C.text({ text = labelText, font = Theme.Font.label, size = 15, parent = row })
	name.AutomaticSize = Enum.AutomaticSize.None
	name.Size = UDim2.new(0.34, 0, 1, 0)
	name.TextYAlignment = Enum.TextYAlignment.Center

	local bar = Instance.new("Frame")
	bar.BackgroundTransparency = 1
	bar.AnchorPoint = Vector2.new(0, 0.5)
	bar.Position = UDim2.new(0.34, 0, 0.5, 0)
	bar.Size = UDim2.new(0.52, 0, 0, 14)
	bar.Parent = row
	C.list(bar, 2, true)

	local segments: { Frame } = {}
	for i = 1, SEGMENTS do
		local seg = Instance.new("Frame")
		seg.Size = UDim2.new(1 / SEGMENTS, -2, 1, 0)
		seg.BackgroundColor3 = color.rule
		seg.BorderSizePixel = 0
		seg.LayoutOrder = i
		seg.Parent = bar
		C.corner(seg, 3)
		segments[i] = seg
	end

	local valueLabel = C.text({
		text = "0",
		font = Theme.Font.display,
		size = 20,
		align = Enum.TextXAlignment.Right,
		parent = row,
	})
	valueLabel.AutomaticSize = Enum.AutomaticSize.None
	valueLabel.AnchorPoint = Vector2.new(1, 0)
	valueLabel.Position = UDim2.fromScale(1, 0)
	valueLabel.Size = UDim2.new(0.13, 0, 1, 0)
	valueLabel.TextYAlignment = Enum.TextYAlignment.Center

	return function(value: number, max: number)
		valueLabel.Text = tostring(value)
		local filled = math.clamp(math.round(value / max * SEGMENTS), 0, SEGMENTS)
		for i, seg in segments do
			seg.BackgroundColor3 = if i <= filled then color.schoolBlue else color.rule
		end
	end
end

-- ─── Jauge continue (réputation) ───────────────────────────────────────────

function C.meter(parent: Instance, order: number, fill: Color3): (ratio: number) -> ()
	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, 0, 0, 14)
	track.BackgroundColor3 = color.paperShade
	track.BorderSizePixel = 0
	track.LayoutOrder = order
	track.Parent = parent
	C.corner(track, 7)

	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(0, 1)
	bar.BackgroundColor3 = fill
	bar.BorderSizePixel = 0
	bar.Parent = track
	C.corner(bar, 7)

	return function(ratio: number)
		TweenService:Create(bar, Theme.Tween.pop, { Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1) })
			:Play()
	end
end

-- ─── Effets ────────────────────────────────────────────────────────────────

-- Secousse courte (anticipation / impact). Petite et rare, par principe.
-- Position de repos mémorisée une seule fois ; une nouvelle secousse annule la précédente.
local shakeTokens: { [GuiObject]: number } = {}

function C.shake(target: GuiObject, amplitude: number, duration: number)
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

function C.popIn(target: GuiObject)
	local scale = target:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = target
	scale.Scale = 0.86
	TweenService:Create(scale, Theme.Tween.pop, { Scale = 1 }):Play()
end

-- ─── Écusson d'école (tampon d'encre, dessiné sans image) ──────────────────

export type Crest = {
	frame: Frame,
	set: (palette: Schools.Palette, crest: Schools.Crest) -> (),
}

local function plate(parent: Instance, fill: Color3, zIndex: number): Frame
	local f = Instance.new("Frame")
	f.BackgroundColor3 = fill
	f.BorderSizePixel = 0
	f.ZIndex = zIndex
	f.Parent = parent
	return f
end

local function round(target: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
end

function C.crest(parent: Instance, size: number): Crest
	local frame = Instance.new("Frame")
	frame.Name = "Crest"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromOffset(size, math.floor(size * 1.15))
	frame.Rotation = -4
	frame.Parent = parent

	local content: Frame? = nil

	local function set(palette: Schools.Palette, crest: Schools.Crest)
		if content then
			content:Destroy()
		end
		local root = Instance.new("Frame")
		root.BackgroundTransparency = 1
		root.Size = UDim2.fromScale(1, 1)
		root.Parent = frame
		content = root

		local emblemCenter = Vector2.new(0.5, 0.5)
		if crest.shape == "round" then
			local body = plate(root, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size, size)
			round(body)
			C.stroke(body)
			local ring = plate(body, palette.primary, 2)
			ring.BackgroundTransparency = 1
			ring.Position = UDim2.fromOffset(5, 5)
			ring.Size = UDim2.new(1, -10, 1, -10)
			round(ring)
			C.stroke(ring, palette.secondary, 2)
		elseif crest.shape == "diamond" then
			local body = plate(root, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size * 0.72, size * 0.72)
			body.Rotation = 45
			C.stroke(body)
			local inner = plate(body, palette.primary, 2)
			inner.BackgroundTransparency = 1
			inner.Position = UDim2.fromOffset(4, 4)
			inner.Size = UDim2.new(1, -8, 1, -8)
			C.stroke(inner, palette.secondary, 2)
		elseif crest.shape == "square" then
			local body = plate(root, palette.primary, 1)
			body.AnchorPoint = Vector2.new(0.5, 0.5)
			body.Position = UDim2.fromScale(0.5, 0.5)
			body.Size = UDim2.fromOffset(size * 0.9, size * 0.9)
			C.stroke(body)
			local band = plate(body, palette.secondary, 2)
			band.Position = UDim2.fromScale(0, 0.72)
			band.Size = UDim2.fromScale(1, 0.14)
			emblemCenter = Vector2.new(0.5, 0.42)
		else -- shield : un haut rectangulaire posé sur une pointe (carré tourné à 45°)
			local height = frame.Size.Y.Offset
			local topHeight = math.floor(height * 0.58)
			local point = plate(root, palette.primary, 1)
			point.AnchorPoint = Vector2.new(0.5, 0.5)
			point.Position = UDim2.fromOffset(size / 2, height - size / 2)
			point.Size = UDim2.fromOffset(size * 0.707, size * 0.707)
			point.Rotation = 45
			C.stroke(point)
			local top = plate(root, palette.primary, 2)
			top.Size = UDim2.fromOffset(size, topHeight)
			C.stroke(top)
			local chief = plate(top, palette.secondary, 3)
			chief.Size = UDim2.new(1, 0, 0, math.max(4, math.floor(size * 0.1)))
			emblemCenter = Vector2.new(0.5, 0.46)
		end

		local emblem = Instance.new("TextLabel")
		emblem.BackgroundTransparency = 1
		emblem.AnchorPoint = Vector2.new(0.5, 0.5)
		emblem.Position = UDim2.fromScale(emblemCenter.X, emblemCenter.Y)
		emblem.Size = UDim2.fromScale(0.62, 0.42)
		emblem.FontFace = Theme.Font.display
		emblem.TextScaled = true
		emblem.TextColor3 = palette.secondary
		emblem.Text = crest.emblem
		emblem.ZIndex = 5
		emblem.Parent = root
	end

	return { frame = frame, set = set }
end

-- ─── Drapeau (écusson de nationalité, bandes dessinées) ────────────────────

export type FlagWidget = {
	frame: Frame,
	set: (flag: Countries.Flag) -> (),
}

function C.flag(parent: Instance, width: number, height: number): FlagWidget
	local frame = Instance.new("Frame")
	frame.Name = "Flag"
	frame.BackgroundColor3 = color.white
	frame.BorderSizePixel = 0
	frame.Size = UDim2.fromOffset(width, height)
	frame.ClipsDescendants = true
	frame.Parent = parent
	C.stroke(frame, color.ink, 2)

	local content: Frame? = nil

	local function set(flag: Countries.Flag)
		if content then
			content:Destroy()
		end
		local root = Instance.new("Frame")
		root.BackgroundTransparency = 1
		root.Size = UDim2.fromScale(1, 1)
		root.Parent = frame
		content = root

		local total = 0
		for i in flag.stripes do
			total += if flag.weights then flag.weights[i] else 1
		end
		local offset = 0
		for i, stripeColor in flag.stripes do
			local share = (if flag.weights then flag.weights[i] else 1) / total
			local stripe = plate(root, stripeColor, 1)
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
			local disc = plate(root, flag.disc, 2)
			disc.AnchorPoint = Vector2.new(0.5, 0.5)
			disc.Position = UDim2.fromScale(0.5, 0.5)
			disc.Size = UDim2.fromOffset(diameter, diameter)
			round(disc)
		end
		if flag.cross then
			local thickness = math.max(2, math.floor(height * 0.2))
			local horizontal = plate(root, flag.cross, 2)
			horizontal.AnchorPoint = Vector2.new(0, 0.5)
			horizontal.Position = UDim2.fromScale(0, 0.5)
			horizontal.Size = UDim2.new(1, 0, 0, thickness)
			local vertical = plate(root, flag.cross, 2)
			vertical.AnchorPoint = Vector2.new(0.5, 0)
			vertical.Position = UDim2.fromScale(0.5, 0)
			vertical.Size = UDim2.new(0, thickness, 1, 0)
		end
	end

	return { frame = frame, set = set }
end

return C
