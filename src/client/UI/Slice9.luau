--!strict
-- Outils communs aux écrans construits à l'échelle d'une maquette de Design (1920 × 1080) : images 9-slice des
-- découpes `quetes_hud` (enregistrées à 2× la taille affichée ; tailles et bords dans slices.json), textes, boutons,
-- canevas à UIScale. Couleurs et polices viennent uniquement de Theme.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))
local Theme = require(script.Parent:WaitForChild("Theme"))

local Slice9 = {}

Slice9.REF = Vector2.new(1920, 1080)

local SLICES: { [string]: { size: Vector2, slice: { number } } } = {
	qb_panel = { size = Vector2.new(1560, 860), slice = { 60, 110, 60, 40 } },
	qb_tab = { size = Vector2.new(230, 58), slice = { 24, 0, 24, 0 } },
	qb_tab_sel = { size = Vector2.new(230, 58), slice = { 24, 0, 24, 0 } },
	qb_card = { size = Vector2.new(600, 118), slice = { 40, 30, 30, 30 } },
	qb_card_sel = { size = Vector2.new(600, 118), slice = { 40, 30, 30, 30 } },
	qb_card_done = { size = Vector2.new(600, 118), slice = { 40, 30, 30, 30 } },
	qb_detail = { size = Vector2.new(800, 680), slice = { 40, 40, 40, 40 } },
	bar_track = { size = Vector2.new(320, 14), slice = { 7, 0, 7, 0 } },
	bar_fill = { size = Vector2.new(320, 14), slice = { 7, 0, 7, 0 } },
	reward_slot = { size = Vector2.new(96, 96), slice = { 20, 20, 20, 20 } },
	btn_yellow = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	btn_navy = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	btn_grey = { size = Vector2.new(320, 80), slice = { 30, 20, 30, 20 } },
	qt_card = { size = Vector2.new(460, 170), slice = { 30, 56, 30, 20 } },
	qt_hint = { size = Vector2.new(460, 50), slice = { 24, 0, 24, 0 } },
	qt_toast = { size = Vector2.new(560, 96), slice = { 40, 20, 40, 20 } },
	dlg_box = { size = Vector2.new(1240, 230), slice = { 60, 70, 60, 40 } },
	dlg_choice = { size = Vector2.new(420, 64), slice = { 30, 0, 30, 0 } },
	dlg_choice_sel = { size = Vector2.new(420, 64), slice = { 30, 0, 30, 0 } },
}

-- Capitales avec accents (string.upper ne touche pas aux lettres accentuées).
local ACCENTS: { [string]: string } = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ç"] = "Ç",
	["ô"] = "Ô",
	["û"] = "Û",
	["î"] = "Î",
	["ï"] = "Ï",
}
function Slice9.upper(value: string): string
	local out = {}
	for _, code in utf8.codes(value) do
		local ch = utf8.char(code)
		table.insert(out, ACCENTS[ch] or string.upper(ch))
	end
	return table.concat(out)
end

function Slice9.img(key: string): string
	return UIImages.get(key) or ""
end

-- Roblox réduit toute image téléversée à 1024 px de côté au plus : les bords sont ramenés à la taille réelle (f).
function Slice9.apply(i: ImageLabel | ImageButton, key: string)
	local spec = SLICES[key]
	local w, h = spec.size.X * 2, spec.size.Y * 2
	local f = math.min(1, 1024 / math.max(w, h))
	local s = spec.slice
	i.Image = Slice9.img(key)
	i.ScaleType = Enum.ScaleType.Slice
	i.SliceCenter = Rect.new(s[1] * 2 * f, s[2] * 2 * f, (w - s[3] * 2) * f, (h - s[4] * 2) * f)
	i.SliceScale = 0.5 / f
end

function Slice9.panel(parent: Instance, key: string, pos: Vector2, size: Vector2, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	Slice9.apply(i, key)
	i.Position = UDim2.fromOffset(pos.X, pos.Y)
	i.Size = UDim2.fromOffset(size.X, size.Y)
	i.ZIndex = z
	i.Parent = parent
	return i
end

function Slice9.image(parent: Instance, key: string, center: Vector2, size: Vector2, z: number): ImageLabel
	local i = Instance.new("ImageLabel")
	i.BackgroundTransparency = 1
	i.Image = Slice9.img(key)
	i.AnchorPoint = Vector2.new(0.5, 0.5)
	i.Position = UDim2.fromOffset(center.X, center.Y)
	i.Size = UDim2.fromOffset(size.X, size.Y)
	i.ZIndex = z
	i.ScaleType = Enum.ScaleType.Fit
	i.Parent = parent
	return i
end

function Slice9.text(
	parent: Instance,
	value: string,
	pos: Vector2,
	size: Vector2,
	font: Font,
	textSize: number,
	color: Color3,
	align: Enum.TextXAlignment?,
	z: number?
): TextLabel
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = UDim2.fromOffset(pos.X, pos.Y)
	t.Size = UDim2.fromOffset(size.X, size.Y)
	t.FontFace = font
	t.TextSize = textSize
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Center
	t.TextWrapped = true
	t.Text = value
	t.ZIndex = z or 5
	t.Parent = parent
	return t
end

function Slice9.button(
	parent: Instance,
	key: string,
	label: string,
	pos: Vector2,
	size: Vector2,
	color: Color3,
	textSize: number?
): ImageButton
	local b = Instance.new("ImageButton")
	b.BackgroundTransparency = 1
	Slice9.apply(b, key)
	b.Position = UDim2.fromOffset(pos.X, pos.Y)
	b.Size = UDim2.fromOffset(size.X, size.Y)
	b.ZIndex = 6
	b.AutoButtonColor = true
	b.Parent = parent
	Slice9.text(
		b,
		label,
		Vector2.new(0, -4),
		size,
		Theme.Font.title,
		textSize or 34,
		color,
		Enum.TextXAlignment.Center,
		7
	)
	return b
end

-- Canevas 1920 × 1080 centré, réduit par un UIScale pour tenir dans l'écran.
function Slice9.canvas(gui: ScreenGui): Frame
	local design = Instance.new("Frame")
	design.Name = "Design"
	design.BackgroundTransparency = 1
	design.AnchorPoint = Vector2.new(0.5, 0.5)
	design.Position = UDim2.fromScale(0.5, 0.5)
	design.Size = UDim2.fromOffset(Slice9.REF.X, Slice9.REF.Y)
	design.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = design
	local function refit()
		local v = gui.AbsoluteSize
		if v.X > 0 and v.Y > 0 then
			scale.Scale = math.min(v.X / Slice9.REF.X, v.Y / Slice9.REF.Y)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
	refit()
	return design
end

return Slice9
