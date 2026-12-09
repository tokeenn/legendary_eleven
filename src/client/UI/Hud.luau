--!strict
-- HUD du hub — charte Arène v4 (spec § 5) : plaque du club, capsules de monnaie, menu en cellules à coins
-- coupés avec icônes et infobulles, bouton principal cyan en bas à droite, toasts.
-- API conservée : buttons (ids coach/squad/field/office + training/recruit/shop), setMode, setClub,
-- setWallet, setLocked, setEnabled, onPressed, toast.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName")) -- upper() qui gère les accents

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local HudV2 = require(script.Parent.HudV2)

local color = Theme.Color
local font = Theme.Font

export type ButtonId = "coach" | "squad" | "training" | "field" | "recruit" | "shop" | "daily" | "office" | "map"
export type Mode = "Office" | "Field" | "Academy" | "Stadium" | "College"

export type Hud = {
	gui: ScreenGui,
	buttons: { [ButtonId]: TextButton },
	onPressed: (callback: (id: ButtonId) -> ()) -> (),
	setLocked: (allowed: string?) -> (),
	setEnabled: (enabled: boolean) -> (),
	setMode: (mode: Mode) -> (),
	setClub: (clubName: string, coachName: string, palette: any, crest: any, crestImageId: string?) -> (),
	setWallet: (prestige: string, notoriety: string) -> (),
	onPlus: (callback: (currency: "prestige" | "notoriety") -> ()) -> (), -- clic sur le « + » d'une monnaie
	setBadge: (id: ButtonId, visible: boolean) -> (), -- pastille de notification sur une cellule
	toast: (message: string, isError: boolean?) -> (),
}

type CellDef = {
	id: ButtonId,
	label: string,
	color: Color3, -- barrette (couleur vive)
	body: Color3, -- corps de la cellule (§ 9.1.7)
	icon: string,
	legacyIcon: string?,
	modes: { [Mode]: boolean },
	always: boolean?, -- toujours actif (carte : accessible à tout moment, même pendant le tutoriel)
}

-- Cellules : ordre de la spec (Coach, Effectif, Entraînement, Terrain, Recrutement, Boutique).
local CELLS: { CellDef } = {
	{
		id = "coach",
		label = "COACH",
		color = Color3.fromHex("FF8A1F"),
		body = Color3.fromHex("6E2E26"),
		icon = "menu_coach",
		legacyIcon = "icon_coach",
		modes = { Office = true, College = true },
	},
	{
		id = "squad",
		label = "EFFECTIF",
		color = Color3.fromHex("2F7BFF"),
		body = Color3.fromHex("203A8A"),
		icon = "menu_effectif",
		legacyIcon = "icon_squad",
		modes = { Office = true, Field = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "training",
		label = "ENTRAÎNEMENT",
		color = Color3.fromHex("3FD6A8"),
		body = Color3.fromHex("3FD6A8"),
		icon = "menu_entrainement",
		legacyIcon = "icon_training",
		modes = { Office = true, Field = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "field",
		label = "TERRAIN",
		color = Color3.fromHex("3FB8FF"),
		body = Color3.fromHex("28508A"),
		icon = "menu_terrain",
		legacyIcon = "icon_field",
		modes = { Office = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "recruit",
		label = "RECRUTEMENT",
		color = Color3.fromHex("E8333A"),
		body = Color3.fromHex("78302A"),
		icon = "menu_recrutement",
		legacyIcon = "icon_recruit",
		modes = { Office = true, Field = true, College = true },
	},
	{
		id = "shop",
		label = "BOUTIQUE",
		color = Color3.fromHex("FFD23F"),
		body = Color3.fromHex("735A33"),
		icon = "menu_boutique",
		legacyIcon = "icon_shop",
		modes = { Office = true, Field = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "daily",
		label = "CADEAU DU JOUR",
		color = Color3.fromHex("FF8A1F"),
		body = Color3.fromHex("6B4A1F"),
		icon = "daily_chest_closed",
		modes = { Office = true, Field = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "office",
		label = "BUREAU",
		color = Color3.fromHex("C9CFDA"),
		body = Color3.fromHex("3A3F5C"),
		icon = "menu_bureau",
		legacyIcon = "icon_field",
		modes = { Field = true, Academy = true, Stadium = true, College = true },
	},
	{
		id = "map",
		label = "CARTE",
		color = Color3.fromHex("3FD6A8"),
		body = Color3.fromHex("245A55"),
		icon = "menu_carte",
		modes = { Office = true, Field = true, Academy = true, Stadium = true, College = true },
		always = true,
	},
}

local PRIMARY: { [Mode]: { id: ButtonId, label: string } } = {
	Office = { id = "field", label = "ALLER AU TERRAIN" },
	Field = { id = "office", label = "RETOUR AU BUREAU" },
	Academy = { id = "field", label = "RETOUR AU TERRAIN" },
	Stadium = { id = "field", label = "RETOUR AU TERRAIN" },
	College = { id = "office", label = "BUREAU DU COACH" },
}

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

-- Cellule HUD v2 (PROMPT_UI_Hub_v3.md § 9.1) : pile d'images Desktop 140 × 146, cotes en px de référence 1080p.
-- corps (teinté couleur du corps) → ombrage → icône 64 → barrette (couleur vive) ; étiquette de survol à droite.
local CELL_W, CELL_H, CELL_STEP = 140, 146, 144
-- Les PNG du corps de cellule font 152 × 158 (octogone centré en (69,5 ; 70), marge transparente à droite et en bas) :
-- étirés à 140 × 146, l'octogone se retrouvait centré en x = 64 et l'icône (centre x = 70) décalée de 6 px.
-- Posés à leur taille native, octogone, icône (38 + 32) et barrette (16 + 54) partagent le même axe x = 70.
local BODY_W, BODY_H = 152, 158
-- Icônes dont le dessin n'est pas centré dans leur PNG (centre vertical du contenu 0,566 au lieu de 0,508).
local ICON_DY: { [string]: number } = { daily = -4 }
local BODY_LIGHT = { training = true } -- corps clair : texte de l'étiquette en encre

local function zoneText(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	maxSize: number
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.FontFace = font.title
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextColor3 = color.white
	label.Parent = parent
	C.fit(label, maxSize)
	return label
end

local function image(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.BackgroundTransparency = 1
	img.Position = UDim2.fromOffset(x, y)
	img.Size = UDim2.fromOffset(w, h)
	img.Image = UIImages.get(key) or ""
	img.ZIndex = z
	img.Parent = parent
	return img
end

local function makeCell(parent: Instance, x: number, y: number, def: CellDef): (TextButton, Frame, ImageLabel)
	local root = Instance.new("Frame")
	root.Name = "Cell_" .. def.id
	root.BackgroundTransparency = 1
	root.Position = UDim2.fromOffset(x, y)
	root.Size = UDim2.fromOffset(CELL_W, CELL_H)
	root.Parent = parent

	local body = image(root, "menu_cell_normal", 0, 0, BODY_W, BODY_H, 2)
	body.ImageColor3 = def.body
	image(root, "menu_cell_shade", 0, 0, BODY_W, BODY_H, 3)
	local icon = image(root, def.icon, 38, 32 + (ICON_DY[def.id] or 0), 64, 64, 4)
	if icon.Image == "" and def.legacyIcon then
		icon.Image = UIImages.get(def.legacyIcon) or ""
	end
	local bar = image(root, "menu_cell_bar", 16, 110, 108, 21, 5)
	bar.ImageColor3 = def.color
	-- Pastille de notification (attribut Badge de la cellule).
	local badge = image(root, "notif_dot", 100, 6, 30, 30, 6)
	badge.Name = "Badge"
	badge.Visible = false
	root:GetAttributeChangedSignal("Badge"):Connect(function()
		badge.Visible = root:GetAttribute("Badge") == true
	end)

	local button = Instance.new("TextButton")
	button.Name = "Cell_" .. def.id
	button.Text = ""
	button.AutoButtonColor = false
	button.BackgroundTransparency = 1
	button.Size = UDim2.fromScale(1, 1)
	button.ZIndex = 7
	button.Parent = root

	local scale = Instance.new("UIScale")
	scale.Parent = root

	-- Étiquette de survol (§ 9.1.6) : 482 × 66 à droite du panneau, alignée sur la cellule.
	local tooltip = image(root, "menu_label", 0, 37, 482, 66, 8)
	tooltip.Name = "Tooltip"
	tooltip.ImageColor3 = def.body
	tooltip.Visible = false
	local label = zoneText(tooltip, 40, 9, 400, 48, 30)
	label.Text = def.label
	label.ZIndex = 9
	label.TextColor3 = if BODY_LIGHT[def.id] then Color3.fromHex("0B1430") else color.white

	local hovered = false
	local function refreshStyle()
		local active = root:GetAttribute("CellActive") == true
		body.Image = UIImages.get(
			if not active then "menu_cell_grise" elseif hovered then "menu_cell_survol" else "menu_cell_normal"
		) or ""
		scale.Scale = if hovered and active then 1.05 else 1
		tooltip.Visible = hovered
		root.ZIndex = if hovered then 10 else 1 -- étiquette au-dessus des cellules voisines
	end
	root:GetAttributeChangedSignal("CellActive"):Connect(refreshStyle)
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

	-- HUD v2 (PROMPT_UI_Hub_v3.md § 9) : calques 1920 × 1080 accrochés aux coins (cotes de Desktop telles quelles).
	local topLeft = HudV2.corner(gui, Vector2.new(0, 0), 2)
	local topRight = HudV2.corner(gui, Vector2.new(1, 0), 2)
	local bottomRight = HudV2.corner(gui, Vector2.new(1, 1), 2)

	-- ─── Plaque du club (§ 9.2) ───────────────────────────────────────────
	local plaque = HudV2.image(topLeft, "hub_club_plate", 0, 0, 712, 110, 2, nil, Rect.new(60, 0, 652, 110))
	plaque.Name = "Plaque"
	local schoolBlock = HudV2.image(plaque, "hub_club_accent", 0, 0, 112, 110, 3, Theme.School.primary)
	local crest = C.crest(schoolBlock, 78)
	crest.frame.Position = UDim2.fromOffset(14, 10)
	-- Écusson-image du club (ONBOARD-001), prioritaire quand il existe.
	local crestImage = HudV2.image(schoolBlock, "", 14, 10, 78, 78, 4)
	crestImage.Name = "CrestImage"
	crestImage.ScaleType = Enum.ScaleType.Fit
	crestImage.Visible = false
	HudV2.image(plaque, "hub_club_rule", 0, 94, 712, 16, 3, nil, Rect.new(8, 0, 704, 16))
	local clubName = HudV2.zone(plaque, "", 120, 14, 560, 40, 30, font.title, color.white, nil, 4)
	local coachName = HudV2.zone(plaque, "", 122, 58, 560, 26, 18, font.uiBold, HudV2.DIM, nil, 4)

	-- ─── Monnaies (§ 9.3) ─────────────────────────────────────────────────
	local prestigeAmount = HudV2.currency(topRight, HudV2.CURRENCY_X[1], 21, "cur_prestige")
	local notorietyAmount = HudV2.currency(topRight, HudV2.CURRENCY_X[2], 21, "cur_notoriete")
	-- Le « + » des capsules (58 × 54 en (134, 4)) ouvre la boutique.
	local plusCallbacks: { (currency: "prestige" | "notoriety") -> () } = {}
	for _, entry in
		{
			{ amount = prestigeAmount, currency = "prestige" },
			{ amount = notorietyAmount, currency = "notoriety" },
		}
	do
		local plate = entry.amount.Parent
		if plate and plate:IsA("GuiObject") then
			local plus = HudV2.hit(plate, 9)
			plus.Name = "PlusHit"
			plus.Position = UDim2.fromOffset(134, 4)
			plus.Size = UDim2.fromOffset(58, 54)
			plus.Activated:Connect(function()
				for _, callback in plusCallbacks do
					callback(entry.currency :: "prestige" | "notoriety")
				end
			end)
		end
	end

	-- ─── Menu en cellules (2 colonnes, centres x 82 / 178, y 192…) ────────
	-- HUD v2 (§ 9.1) : panneau 9-slice à (24, 150), 312 px de large, hauteur = rangées visibles (plus de trou).
	local menu = box(topLeft, 24, 150, 312, 48, nil, 1)
	menu.Name = "Menu"
	local menuPanel = Instance.new("ImageLabel")
	menuPanel.Name = "Panel"
	menuPanel.BackgroundTransparency = 1
	menuPanel.Size = UDim2.fromScale(1, 1)
	menuPanel.Image = UIImages.get("menu_panel") or ""
	menuPanel.ScaleType = Enum.ScaleType.Slice
	menuPanel.SliceCenter = Rect.new(24, 24, 288, 428)
	menuPanel.ZIndex = 1
	menuPanel.Parent = menu
	-- Mobile : une cellule fait au moins 64 px réels (§ 10) ; le menu grossit depuis son coin haut gauche.
	local menuScale = Instance.new("UIScale")
	menuScale.Parent = menu

	local buttons = {} :: { [ButtonId]: TextButton }
	local roots = {} :: { [ButtonId]: Frame }
	local icons = {} :: { [ButtonId]: ImageLabel }
	local callbacks: { (id: ButtonId) -> () } = {}
	for _, def in CELLS do
		local button, cellRoot, icon = makeCell(menu, 12, 12, def)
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
	-- Bouton contextuel (§ 9.4) : `btn_contexte_<état>` 557 × 123 à (1350, 925) ; texte (140, 14, 380, 90) 33, +7 px pressé.
	local actionFace = HudV2.image(bottomRight, "hub_btn_contexte_normal", 1350, 925, 557, 123, 3)
	actionFace.Name = "PressButton"
	local actionText =
		HudV2.zone(actionFace, "", 140, 14, 380, 90, 33, font.title, HudV2.INK, Enum.TextXAlignment.Left, 4)
	local actionHit = HudV2.hit(actionFace, 5)
	local actionEnabled, actionHover, actionPressed = true, false, false
	local function paintAction()
		local state = if not actionEnabled
			then "grise"
			elseif actionPressed then "presse"
			elseif actionHover then "survol"
			else "normal"
		actionFace.Image = UIImages.get("hub_btn_contexte_" .. state) or ""
		actionText.Position = UDim2.fromOffset(140, if actionPressed then 21 else 14)
		actionText.TextTransparency = if actionEnabled then 0 else 0.5
	end
	actionHit.MouseEnter:Connect(function()
		actionHover = true
		paintAction()
	end)
	actionHit.MouseLeave:Connect(function()
		actionHover, actionPressed = false, false
		paintAction()
	end)
	actionHit.MouseButton1Down:Connect(function()
		actionPressed = true
		paintAction()
	end)
	actionHit.MouseButton1Up:Connect(function()
		actionPressed = false
		paintAction()
	end)
	local primaryAction = {
		button = actionHit,
		setAction = function(text: string)
			actionText.Text = text
		end,
		setEnabled = function(value: boolean)
			actionEnabled = value
			actionHit.Active = value
			actionHit.Interactable = value
			paintAction()
		end,
	}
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

	-- Le menu tient toujours dans la hauteur du repère 1080 (sous la plaque).
	local function fitMenu()
		menuScale.Scale = math.min(1, (HudV2.REF_H - 150 - 12) / math.max(1, menu.Size.Y.Offset))
	end

	local function refreshButtons()
		-- Grille recalculée sur les cellules VISIBLES (§ 9.1) : 2 colonnes, dernière centrée si n impair.
		local visible = {}
		for _, def in CELLS do
			if def.modes[mode] == true then
				table.insert(visible, def)
			end
		end
		local n = #visible
		local rows = math.ceil(n / 2)
		menu.Size = UDim2.fromOffset(312, rows * CELL_STEP + 48)
		fitMenu()
		for i, def in visible do
			local c, r = (i - 1) % 2, math.floor((i - 1) / 2)
			local x = 12 + c * CELL_STEP + (if n % 2 == 1 and i == n then 72 else 0)
			local cellRoot = roots[def.id]
			cellRoot.Position = UDim2.fromOffset(x, 12 + r * CELL_STEP)
			local tooltip = cellRoot:FindFirstChild("Tooltip")
			if tooltip and tooltip:IsA("GuiObject") then
				tooltip.Position = UDim2.fromOffset(322 - x, 37)
			end
		end
		for _, def in CELLS do
			local cellRoot = roots[def.id]
			local shown = def.modes[mode] == true
			cellRoot.Visible = shown
			local active = shown and enabled and (def.always == true or locked == nil or locked == def.id)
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
		fitMenu()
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
		setClub = function(club, coach, palette, crestDef, crestImageId)
			clubName.Text = ClubName.upper(club) -- charte Arène : capitales
			coachName.Text = ClubName.upper(coach)
			if crestImageId then
				crestImage.Image = crestImageId
				crestImage.Visible = true
				crest.frame.Visible = false
			else
				crestImage.Visible = false
				crest.frame.Visible = true
				crest.set(palette, crestDef)
			end
			if palette and palette.primary then
				schoolBlock.ImageColor3 = palette.primary
			end
		end,
		onPlus = function(callback)
			table.insert(plusCallbacks, callback)
		end,
		setBadge = function(id, visible)
			local cellRoot = roots[id]
			if cellRoot then
				cellRoot:SetAttribute("Badge", visible)
			end
		end,
		setWallet = function(prestige, notoriety)
			local function amount(text: string): string
				local n = tonumber((text:gsub("[^%d]", "")))
				return if n then HudV2.thousands(n) else text
			end
			prestigeAmount.Text = amount(prestige)
			notorietyAmount.Text = amount(notoriety)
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
