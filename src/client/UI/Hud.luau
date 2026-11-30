--!strict
-- HUD du hub — charte Arène v4 (spec § 5) : plaque du club, capsules de monnaie, menu en cellules à coins
-- coupés avec icônes et infobulles, bouton principal cyan en bas à droite, toasts.
-- API conservée : buttons (ids coach/squad/field/office + training/recruit/shop), setMode, setClub,
-- setWallet, setLocked, setEnabled, onPressed, toast.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)

local color = Theme.Color
local font = Theme.Font

export type ButtonId = "coach" | "squad" | "training" | "field" | "recruit" | "shop" | "office"
export type Mode = "Office" | "Field" | "Academy" | "Stadium"

export type Hud = {
	gui: ScreenGui,
	buttons: { [ButtonId]: TextButton },
	onPressed: (callback: (id: ButtonId) -> ()) -> (),
	setLocked: (allowed: string?) -> (),
	setEnabled: (enabled: boolean) -> (),
	setMode: (mode: Mode) -> (),
	setClub: (clubName: string, coachName: string, palette: any, crest: any) -> (),
	setWallet: (prestige: string, notoriety: string) -> (),
	toast: (message: string, isError: boolean?) -> (),
}

type CellDef = {
	id: ButtonId,
	label: string,
	color: Color3,
	icon: string,
	modes: { [Mode]: boolean },
}

-- Cellules : ordre de la spec (Coach, Effectif, Entraînement, Terrain, Recrutement, Boutique).
local CELLS: { CellDef } = {
	{
		id = "coach",
		label = "COACH",
		color = color.orange,
		icon = "icon_coach",
		modes = { Office = true },
	},
	{
		id = "squad",
		label = "EFFECTIF",
		color = Color3.fromHex("2F7BFF"),
		icon = "icon_squad",
		modes = { Office = true, Field = true, Academy = true, Stadium = true },
	},
	{
		id = "training",
		label = "ENTRAÎNEMENT",
		color = Color3.fromHex("3FD6A8"),
		icon = "icon_training",
		modes = { Office = true, Field = true, Academy = true, Stadium = true },
	},
	{
		id = "field",
		label = "TERRAIN",
		color = Color3.fromHex("3FB8FF"),
		icon = "icon_field",
		modes = { Office = true, Academy = true, Stadium = true },
	},
	{
		id = "recruit",
		label = "RECRUTEMENT",
		color = Color3.fromHex("FF5A36"),
		icon = "icon_recruit",
		modes = { Office = true, Field = true },
	},
	{
		id = "shop",
		label = "BOUTIQUE",
		color = color.yellow,
		icon = "icon_shop",
		modes = { Office = true, Field = true, Academy = true, Stadium = true },
	},
	{
		id = "office",
		label = "BUREAU",
		color = color.cyan,
		icon = "icon_field",
		modes = { Field = true, Academy = true, Stadium = true },
	},
}

local PRIMARY: { [Mode]: { id: ButtonId, label: string } } = {
	Office = { id = "field", label = "ALLER AU TERRAIN" },
	Field = { id = "office", label = "RETOUR AU BUREAU" },
	Academy = { id = "field", label = "RETOUR AU TERRAIN" },
	Stadium = { id = "field", label = "RETOUR AU TERRAIN" },
}

local CELL_SIZE = 84
local CELL_GAP = 12
local Hud = {}

local function box(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	fill: Color3?,
	t: number?
): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = UDim2.fromOffset(x, y)
	f.Size = UDim2.fromOffset(w, h)
	f.BackgroundColor3 = fill or color.night
	f.BackgroundTransparency = t or 0
	f.Parent = parent
	return f
end

-- Cellule à coins coupés : tranche, fond nuit, cœur coloré, contour, icône, infobulle.
local function makeCell(parent: Instance, x: number, y: number, def: CellDef): (TextButton, Frame, ImageLabel)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Position = UDim2.fromOffset(x, y)
	root.Size = UDim2.fromOffset(CELL_SIZE, CELL_SIZE + 6)
	root.Parent = parent

	local tranche = Instance.new("ImageLabel")
	tranche.BackgroundTransparency = 1
	tranche.Position = UDim2.fromOffset(3, 6)
	tranche.Size = UDim2.fromOffset(CELL_SIZE, CELL_SIZE)
	tranche.Image = UIImages.get("sprite_cell") or ""
	tranche.ImageColor3 = color.abyss
	tranche.ImageTransparency = 0.3
	tranche.Parent = root

	local bg = Instance.new("ImageLabel")
	bg.BackgroundTransparency = 1
	bg.Size = UDim2.fromOffset(CELL_SIZE, CELL_SIZE)
	bg.Image = UIImages.get("sprite_cell") or ""
	bg.ImageColor3 = color.night
	bg.ImageTransparency = 0.1
	bg.ZIndex = 2
	bg.Parent = root

	local heart = Instance.new("ImageLabel")
	heart.BackgroundTransparency = 1
	heart.AnchorPoint = Vector2.new(0.5, 0.5)
	heart.Position = UDim2.fromScale(0.5, 0.5)
	heart.Size = UDim2.fromOffset(CELL_SIZE - 16, CELL_SIZE - 16)
	heart.Image = UIImages.get("sprite_cell") or ""
	heart.ImageColor3 = def.color
	heart.ImageTransparency = 0.82
	heart.ZIndex = 3
	heart.Parent = root

	local ring = Instance.new("ImageLabel")
	ring.BackgroundTransparency = 1
	ring.Size = UDim2.fromOffset(CELL_SIZE, CELL_SIZE)
	ring.Image = UIImages.get("sprite_cell_ring") or ""
	ring.ImageColor3 = color.white
	ring.ImageTransparency = 0.25
	ring.ZIndex = 4
	ring.Parent = root

	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(44, 44)
	icon.Image = UIImages.get(def.icon) or ""
	icon.ImageColor3 = color.white
	icon.ZIndex = 5
	icon.Parent = root

	-- Liseré inférieur à la couleur de la cellule.
	local strip = box(root, 15, CELL_SIZE - 10, CELL_SIZE - 30, 5, def.color, 0)
	strip.ZIndex = 6

	local button = Instance.new("TextButton")
	button.Name = "Cell_" .. def.id
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromOffset(CELL_SIZE, CELL_SIZE)
	button.ZIndex = 7
	button.Parent = root

	local scale = Instance.new("UIScale")
	scale.Parent = root

	-- Infobulle (§ 5).
	local tooltip = Instance.new("Frame")
	tooltip.Name = "Tooltip"
	tooltip.BackgroundColor3 = def.color
	tooltip.BorderSizePixel = 0
	tooltip.Position = UDim2.fromOffset(CELL_SIZE + 14, CELL_SIZE / 2 - 18)
	tooltip.Size = UDim2.fromOffset(210, 36)
	tooltip.Visible = false
	tooltip.ZIndex = 8
	tooltip.Parent = root
	C.corner(tooltip, Theme.CORNER_SMALL)
	local label = C.text({
		text = def.label,
		font = font.title,
		size = 17,
		color = color.night,
		align = Enum.TextXAlignment.Center,
		parent = tooltip,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Size = UDim2.fromScale(1, 1)
	label.TextYAlignment = Enum.TextYAlignment.Center

	local selected = false
	local hovered = false
	local function refreshStyle()
		local active = hovered or selected
		bg.ImageColor3 = if active then def.color else color.night
		bg.ImageTransparency = if active then 0 else 0.1
		heart.ImageTransparency = if active then 0.55 else 0.82
		ring.ImageTransparency = if active then 0 else 0.25
		icon.ImageColor3 = if active then color.night else color.white
		tooltip.Visible = hovered
	end
	button.MouseEnter:Connect(function()
		hovered = true
		refreshStyle()
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		refreshStyle()
	end)
	button.MouseButton1Down:Connect(function()
		Theme.tween(scale, Theme.Tween.pressDown, { Scale = 0.96 })
	end)
	button.MouseButton1Up:Connect(function()
		Theme.tween(scale, Theme.Tween.pressUp, { Scale = 1 })
	end)
	button.Activated:Connect(function()
		Theme.tween(scale, Theme.Tween.pressUp, { Scale = 1 })
	end)
	root:SetAttribute("CellActive", false)

	return button, root, icon
end

function Hud.mount(playerGui: PlayerGui): Hud
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.DisplayOrder = 1
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Mise en page responsive (§ 10) : plaque + menu en haut à gauche, monnaies en haut à droite,
	-- action du moment en bas à droite, toasts en haut au centre. La zone de sécurité évite la barre Roblox.
	local L = Layout.attach(gui)
	local groups = L.groups

	-- ─── Dégradés de lisibilité (§ 5) : abyss depuis la gauche (420) et le haut (110), en px de réf. ──
	local function shade(name: string, rotation: number, from: number): Frame
		local shadeFrame = box(L.background, 0, 0, 0, 0, color.abyss, 0)
		shadeFrame.Name = name
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = rotation
		gradient.Transparency = NumberSequence.new(from, 1)
		gradient.Parent = shadeFrame
		return shadeFrame
	end
	local shadeLeft = shade("ShadeLeft", 0, 0.25)
	local shadeTop = shade("ShadeTop", 90, 0.3)

	-- ─── Plaque du club (§ 5, comme l'en-tête du § 2) ─────────────────────
	local plaque = box(groups.TopLeft, -30, 14, 400, 66, nil, 1)
	plaque.Name = "Plaque"
	C.slant(plaque, Vector2.new(400, 66), color.night, 0.05)
	local schoolBlock = box(plaque, 0, 0, 92, 66, Theme.School.primary, 0)
	local crest = C.crest(schoolBlock, 40)
	crest.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	crest.frame.Position = UDim2.new(0.5, 15, 0.5, 0)
	box(plaque, 0, 63, 410, 3, color.cyan, 0)
	local clubName = C.text({ text = "", font = font.title, size = 20, color = color.white, parent = plaque })
	clubName.AutomaticSize = Enum.AutomaticSize.None
	clubName.Position = UDim2.fromOffset(116, 9)
	clubName.Size = UDim2.fromOffset(280, 26)
	clubName.TextWrapped = false
	clubName.TextTruncate = Enum.TextTruncate.AtEnd
	local coachName = C.text({ text = "", font = font.ui, size = 12, color = color.dim, parent = plaque })
	coachName.AutomaticSize = Enum.AutomaticSize.None
	coachName.Position = UDim2.fromOffset(118, 37)
	coachName.Size = UDim2.fromOffset(270, 18)
	coachName.TextWrapped = false
	coachName.TextTruncate = Enum.TextTruncate.AtEnd

	-- ─── Monnaies (haut droite, § 9) ──────────────────────────────────────
	local wallet = Instance.new("Frame")
	wallet.Name = "Wallet"
	wallet.BackgroundTransparency = 1
	wallet.Size = UDim2.fromOffset(0, 40)
	wallet.AutomaticSize = Enum.AutomaticSize.X
	L.place("TopRight", wallet, 24, 26)
	local walletList = C.list(wallet, 22, true) -- écart ≥ débord de l’icône (14) + 8
	walletList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	local prestigeCapsule = C.currency(wallet, "prestige", 1)
	local notorietyCapsule = C.currency(wallet, "notoriety", 2)

	-- ─── Menu en cellules (2 colonnes, centres x 82 / 178, y 192…) ────────
	local menu =
		box(groups.TopLeft, 40, 150, CELL_SIZE * 2 + CELL_GAP, CELL_SIZE * 3 + CELL_GAP * 2 + 6, nil, 1)
	menu.Name = "Menu"
	-- Mobile : une cellule fait au moins 64 px réels (§ 10) ; le menu grossit depuis son coin haut gauche.
	local menuScale = Instance.new("UIScale")
	menuScale.Parent = menu

	local buttons = {} :: { [ButtonId]: TextButton }
	local roots = {} :: { [ButtonId]: Frame }
	local icons = {} :: { [ButtonId]: ImageLabel }
	local callbacks: { (id: ButtonId) -> () } = {}
	for index, def in CELLS do
		local col = (index - 1) % 2
		local rowIndex = math.floor((index - 1) / 2)
		local x = col * (CELL_SIZE + CELL_GAP)
		local y = rowIndex * (CELL_SIZE + CELL_GAP)
		local button, cellRoot, icon = makeCell(menu, x, y, def)
		buttons[def.id] = button
		roots[def.id] = cellRoot
		icons[def.id] = icon
		button.Activated:Connect(function()
			if button.Active then
				for _, callback in callbacks do
					callback(def.id)
				end
			end
		end)
	end

	-- ─── Action du moment (bas droite, cyan) ─────────────────────────────
	local mode: Mode = "Office"
	-- PressButton cyan 236×64 en (986, 622) de la maquette → 38 px du bord droit, 28 du bas.
	-- Maquette Arene_HUD : bouton 247×69, double chevron.
	local primaryAction =
		C.pressButton(groups.BottomRight, Vector2.new(247, 69), color.cyan, color.cyanDeep, "")
	L.place("BottomRight", primaryAction.frame, 38, 28)
	primaryAction.button.Activated:Connect(function()
		if not primaryAction.button.Active then
			return
		end
		local id = PRIMARY[mode].id
		for _, callback in callbacks do
			callback(id)
		end
	end)

	-- ─── Toast (haut centre) ──────────────────────────────────────────────
	local toastHolder = box(groups.TopCenter, 0, 0, 380, 0, color.night, 0.15)
	L.place("TopCenter", toastHolder, 0, 14)
	toastHolder.AutomaticSize = Enum.AutomaticSize.Y
	toastHolder.Visible = false
	toastHolder.ZIndex = 20
	C.corner(toastHolder, Theme.CORNER_SMALL)
	C.stroke(toastHolder, color.white, 1.2).Transparency = 0.5
	C.padding(toastHolder, 16, 10)
	local toastText = C.text({
		text = "",
		font = font.body,
		size = 15,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = toastHolder,
	})
	toastText.AutomaticSize = Enum.AutomaticSize.Y

	local toastToken = 0
	local locked: string? = nil
	local enabled = true

	local function refreshButtons()
		for _, def in CELLS do
			local cellRoot = roots[def.id]
			local shown = def.modes[mode] == true
			cellRoot.Visible = shown
			local active = shown and enabled and (locked == nil or locked == def.id)
			buttons[def.id].Active = active
			buttons[def.id].Interactable = active
			icons[def.id].ImageTransparency = if active then 0 else 0.5
			cellRoot:SetAttribute("CellActive", active)
		end
		local primaryDef = PRIMARY[mode]
		primaryAction.setAction(primaryDef.label)
		primaryAction.setEnabled(enabled and (locked == nil or locked == primaryDef.id))
	end
	refreshButtons()

	-- Recalcul au changement de format : dégradés en px réels, cellules ≥ 64 px, bouton principal ≥ 56 px.
	local function relayout()
		local s = L.scale
		shadeLeft.Size = UDim2.new(0, 420 * s, 1, 0)
		shadeTop.Size = UDim2.new(1, 0, 0, 110 * s)
		menuScale.Scale = math.max(1, 64 / (CELL_SIZE * s))
		local hitHeight = math.max(70, 56 / s)
		primaryAction.button.Size = UDim2.new(1, 0, 0, hitHeight)
		primaryAction.button.Position = UDim2.fromOffset(0, (70 - hitHeight) / 2)
	end
	L.onChanged(relayout)
	relayout()

	return {
		gui = gui,
		buttons = buttons,
		onPressed = function(callback)
			table.insert(callbacks, callback)
		end,
		setLocked = function(allowed)
			locked = allowed
			refreshButtons()
		end,
		setEnabled = function(value)
			enabled = value
			refreshButtons()
		end,
		setMode = function(newMode)
			mode = newMode
			refreshButtons()
		end,
		setClub = function(club, coach, palette, crestDef)
			clubName.Text = string.upper(club) -- charte Arène : capitales
			coachName.Text = string.upper(coach)
			crest.set(palette, crestDef)
			if palette and palette.primary then
				schoolBlock.BackgroundColor3 = palette.primary
			end
		end,
		setWallet = function(prestige, notoriety)
			prestigeCapsule.set(prestige)
			notorietyCapsule.set(notoriety)
		end,
		toast = function(message, isError)
			toastToken += 1
			local token = toastToken
			toastText.Text = message
			toastText.TextColor3 = if isError then color.ember else color.white
			toastHolder.Visible = true
			C.popIn(toastHolder)
			task.delay(2.6, function()
				if token == toastToken then
					toastHolder.Visible = false
				end
			end)
		end,
	}
end

return Hud
