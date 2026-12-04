--!strict
-- Briques communes des écrans HUD v2 de Desktop (repère 1920 × 1080, assets/blender/PROMPT_UI_*_v3.md) :
-- calque 1920 réduit à l'écran, image découpée, zone de texte qui ne déborde jamais, plaque de monnaie, gros bouton.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")

local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local HudV2 = {}

HudV2.REF_W, HudV2.REF_H = 1920, 1080
HudV2.INK = Color3.fromHex("0B1430")
HudV2.DIM = Color3.fromHex("C9CFDA")
HudV2.GOLD = Color3.fromHex("FFD23F")
-- Monnaies : la spec donne 1556 et 1742, mais 1742 + 196 = 1938 dépasse 1920 (« + » coupé) ; décalées de 24 px.
HudV2.CURRENCY_X = { 1532, 1718 }

-- Calque 1920 × 1080 sous la barre Roblox, centré, réduit à l'écran (le ScreenGui doit ignorer l'inset).
function HudV2.canvas(gui: ScreenGui, zIndex: number?): Frame
	local canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.BackgroundTransparency = 1
	canvas.AnchorPoint = Vector2.new(0.5, 0)
	canvas.Size = UDim2.fromOffset(HudV2.REF_W, HudV2.REF_H)
	canvas.ZIndex = zIndex or 3
	canvas.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = canvas
	local function relayout()
		local screen = gui.AbsoluteSize
		if screen.X <= 0 or screen.Y <= 0 then
			return
		end
		local inset = GuiService:GetGuiInset().Y
		scale.Scale = math.min(screen.X / HudV2.REF_W, (screen.Y - inset) / HudV2.REF_H)
		canvas.Position = UDim2.new(0.5, 0, 0, inset)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	gui:GetPropertyChangedSignal("Enabled"):Connect(relayout)
	relayout()
	return canvas
end

-- Calque 1920 × 1080 accroché à un coin de la zone utile (`anchor` = (0,0) haut gauche, (1,0) haut droite, (1,1) bas
-- droite…) : les éléments du hub collent aux bords quel que soit le format. Échelle = hauteur utile / 1080 [0,6 ; 1,5],
-- bornée par la largeur.
function HudV2.corner(gui: ScreenGui, anchor: Vector2, zIndex: number?): Frame
	local layer = Instance.new("Frame")
	layer.Name = "Corner" .. anchor.X .. anchor.Y
	layer.BackgroundTransparency = 1
	layer.AnchorPoint = anchor
	layer.Size = UDim2.fromOffset(HudV2.REF_W, HudV2.REF_H)
	layer.ZIndex = zIndex or 3
	layer.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = layer
	local function relayout()
		local screen = gui.AbsoluteSize
		if screen.X <= 0 or screen.Y <= 0 then
			return
		end
		local inset = if gui.IgnoreGuiInset then GuiService:GetGuiInset().Y else 0
		local usable = screen.Y - inset
		scale.Scale = math.min(math.clamp(usable / HudV2.REF_H, 0.6, 1.5), screen.X / HudV2.REF_W)
		layer.Position = UDim2.new(anchor.X, 0, anchor.Y, inset * (1 - anchor.Y))
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	gui:GetPropertyChangedSignal("Enabled"):Connect(relayout)
	relayout()
	return layer
end

function HudV2.image(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number,
	tint: Color3?,
	slice: Rect?
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = key
	img.BackgroundTransparency = 1
	img.Position = UDim2.fromOffset(x, y)
	img.Size = UDim2.fromOffset(w, h)
	img.Image = UIImages.get(key) or ""
	img.ImageColor3 = tint or Color3.new(1, 1, 1)
	img.ZIndex = z
	if slice then
		img.ScaleType = Enum.ScaleType.Slice
		img.SliceCenter = slice
	end
	img.Parent = parent
	return img
end

-- Zone de texte : exactement la taille de la zone ; taille max puis réduction (C.fit), troncature « … ».
function HudV2.zone(
	parent: Instance,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	maxSize: number,
	face: Font,
	tint: Color3,
	align: Enum.TextXAlignment?,
	z: number?
): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(x, y)
	l.Size = UDim2.fromOffset(w, h)
	l.FontFace = face
	l.Text = text
	l.TextColor3 = tint
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.ZIndex = z or 5
	l.Parent = parent
	C.fit(l, maxSize)
	return l
end

-- Bouton transparent couvrant `parent` (zone cliquable des images).
function HudV2.hit(parent: GuiObject, z: number): TextButton
	local button = Instance.new("TextButton")
	button.Name = "Hit"
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.ZIndex = z
	button.Parent = parent
	return button
end

function HudV2.thousands(n: number): string
	if n > 999999 then
		return (("%.1f M"):format(n / 1e6):gsub("%.", ","))
	end
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
end

-- Plaque de monnaie (Hub § 9.3) : 196 × 63 ; icône 36 px en (16, 19) ; « + » 58 × 54 en (134, 4) ;
-- montant (52, 12, 78, 40) 23.
function HudV2.currency(parent: Instance, x: number, y: number, iconKey: string): TextLabel
	local plate = HudV2.image(parent, "hub_currency_plate", x, y, 196, 63, 4, nil, Rect.new(24, 8, 156, 55))
	HudV2.image(plate, iconKey, 16, 19, 36, 36, 5).ScaleType = Enum.ScaleType.Fit
	HudV2.image(plate, "hub_currency_plus_normal", 134, 4, 58, 54, 5)
	return HudV2.zone(plate, "0", 52, 12, 78, 40, 23, Theme.Font.title, Color3.new(1, 1, 1), nil, 6)
end

export type BigButton = {
	frame: ImageLabel,
	button: TextButton,
	setAction: (text: string) -> (),
	setCost: (text: string?) -> (),
	setEnabled: (enabled: boolean) -> (),
}

-- Gros bouton 432 × 108 (`match_btn_<couleur>_<état>`) : action (50, 12, 332, 48) 30 ; coût centré (110, 62, 212, 32)
-- = icône Notoriété 26 + nombre 21. Sans coût, l'action occupe (50, 14, 332, 66).
function HudV2.bigButton(
	parent: Instance,
	prefix: string,
	x: number,
	y: number,
	label: string,
	textColor: Color3?
): BigButton
	local ink = textColor or HudV2.INK
	local face = HudV2.image(parent, prefix .. "_normal", x, y, 432, 108, 6)
	face.Name = "Face"
	local action =
		HudV2.zone(face, label, 50, 12, 332, 48, 30, Theme.Font.title, ink, Enum.TextXAlignment.Center, 7)
	local cost = Instance.new("Frame")
	cost.Name = "Cost"
	cost.BackgroundTransparency = 1
	cost.Position = UDim2.fromOffset(110, 62)
	cost.Size = UDim2.fromOffset(212, 32)
	cost.ZIndex = 7
	cost.Parent = face
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = cost
	local coin = HudV2.image(cost, "cur_notoriete", 0, 0, 26, 26, 8)
	coin.ScaleType = Enum.ScaleType.Fit
	coin.LayoutOrder = 1
	local costText = Instance.new("TextLabel")
	costText.BackgroundTransparency = 1
	costText.AutomaticSize = Enum.AutomaticSize.X
	costText.Size = UDim2.fromOffset(0, 32)
	costText.FontFace = Theme.Font.title
	costText.TextSize = 21
	costText.TextColor3 = ink
	costText.ZIndex = 8
	costText.LayoutOrder = 2
	costText.Parent = cost

	local button = HudV2.hit(face, 9)
	local enabled = true
	local hovered, pressed = false, false
	local function paint()
		local state = if not enabled
			then "_grise"
			elseif pressed then "_presse"
			elseif hovered then "_survol"
			else "_normal"
		face.Image = UIImages.get(prefix .. state) or UIImages.get(prefix .. "_normal") or ""
		local fade = if enabled then 0 else 0.5
		action.TextTransparency = fade
		costText.TextTransparency = fade
		coin.ImageTransparency = fade
	end
	button.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	button.MouseLeave:Connect(function()
		hovered, pressed = false, false
		paint()
	end)
	button.MouseButton1Down:Connect(function()
		pressed = true
		paint()
	end)
	button.MouseButton1Up:Connect(function()
		pressed = false
		paint()
	end)
	local function setCost(text: string?)
		cost.Visible = text ~= nil
		costText.Text = text or ""
		if text then
			action.Position, action.Size = UDim2.fromOffset(50, 12), UDim2.fromOffset(332, 48)
		else
			action.Position, action.Size = UDim2.fromOffset(50, 14), UDim2.fromOffset(332, 66)
		end
	end
	setCost(nil)
	return {
		frame = face,
		button = button,
		setAction = function(text)
			action.Text = text
		end,
		setCost = setCost,
		setEnabled = function(value)
			enabled = value
			button.Active = value
			button.Interactable = value
			paint()
		end,
	}
end

return HudV2
