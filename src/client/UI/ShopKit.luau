--!strict
-- Briques communes des écrans du lot D de Design (boutique, récompense quotidienne, codes ; spec
-- assets/blender/PROMPT_UI_Boutique_v3.md). Repère 1920 × 1080 (HudV2.canvas), découpes enregistrées à 1× de ce repère :
-- tailles et bords 9-slice dans assets/blender/ui/boutique/slices.json (copiés ici). Couleurs et polices : Theme seulement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local HudV2 = require(script.Parent.HudV2)

local ShopKit = {}

ShopKit.INK = HudV2.INK
ShopKit.DIM = HudV2.DIM
ShopKit.GOLD = HudV2.GOLD
ShopKit.GREEN = Color3.fromHex("3FD68A")
ShopKit.VIOLET = Color3.fromHex("9B5CF0")
ShopKit.ROBUX_ICON = "rbxasset://textures/ui/common/robux@3x.png"

-- { largeur, hauteur, gauche, haut, droite, bas } en pixels de l'image téléversée (avant réduction à 1024 px).
local SPEC: { [string]: { number } } = {
	bou_card_frame = { 872, 512, 40, 40, 40, 40 },
	bou_card_gradient = { 872, 252, 40, 0, 40, 0 },
	bou_row_plate = { 572, 99, 24, 0, 24, 0 },
	bou_section_header = { 522, 66, 24, 0, 24, 0 },
	bou_btn_prix_cyan_normal = { 237, 78, 30, 0, 30, 0 },
	bou_btn_prix_cyan_survol = { 237, 78, 30, 0, 30, 0 },
	bou_btn_prix_cyan_actif = { 237, 78, 30, 0, 30, 0 },
	bou_btn_prix_jaune_normal = { 237, 78, 30, 0, 30, 0 },
	bou_btn_prix_jaune_survol = { 237, 78, 30, 0, 30, 0 },
	bou_btn_prix_jaune_actif = { 237, 78, 30, 0, 30, 0 },
	bou_mult_row = { 422, 105, 30, 0, 30, 0 },
	bou_popup_frame = { 1062, 747, 60, 60, 60, 60 },
	bou_streak_plate = { 482, 102, 40, 0, 30, 0 },
	bou_code_field_normal = { 597, 96, 40, 20, 40, 20 },
	bou_code_field_actif = { 597, 96, 40, 20, 40, 20 },
	bou_code_field_erreur = { 597, 96, 40, 20, 40, 20 },
	bou_result_chip = { 212, 48, 14, 0, 14, 0 },
	ges_tag_white = { 202, 42, 14, 0, 14, 0 },
	ges_screen_header = { 772, 102, 60, 0, 60, 0 },
	match_btn_primaire_normal = { 432, 108, 44, 0, 44, 0 },
	match_btn_primaire_survol = { 432, 108, 44, 0, 44, 0 },
	match_btn_primaire_presse = { 432, 108, 44, 0, 44, 0 },
	match_btn_primaire_grise = { 432, 108, 44, 0, 44, 0 },
	match_btn_secondaire_normal = { 432, 108, 44, 0, 44, 0 },
	match_btn_secondaire_survol = { 432, 108, 44, 0, 44, 0 },
	match_btn_secondaire_grise = { 432, 108, 44, 0, 44, 0 },
	match_btn_jaune_normal = { 432, 108, 44, 0, 44, 0 },
	match_btn_jaune_survol = { 432, 108, 44, 0, 44, 0 },
	match_btn_jaune_presse = { 432, 108, 44, 0, 44, 0 },
	match_btn_jaune_grise = { 432, 108, 44, 0, 44, 0 },
}

-- Roblox réduit toute image téléversée à 1024 px de côté au plus : les bords sont ramenés à la taille réelle (f).
local function applySlice(label: ImageLabel | ImageButton, key: string)
	local spec = SPEC[key]
	label.Image = UIImages.get(key) or ""
	if not spec then
		return
	end
	local w, h = spec[1], spec[2]
	local f = math.min(1, 1024 / math.max(w, h))
	label.ScaleType = Enum.ScaleType.Slice
	label.SliceCenter = Rect.new(spec[3] * f, spec[4] * f, (w - spec[5]) * f, (h - spec[6]) * f)
	label.SliceScale = 1 / f
end

-- Image à sa place (pas de 9-slice) ; l'image remplit exactement le rectangle donné.
function ShopKit.img(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number,
	tint: Color3?
): ImageLabel
	local label = HudV2.image(parent, key, x, y, w, h, z, tint)
	label.ScaleType = Enum.ScaleType.Fit
	return label
end

-- Image 9-slice (bords dans SPEC).
function ShopKit.sliced(
	parent: Instance,
	key: string,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number,
	tint: Color3?
): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = key
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.ImageColor3 = tint or Color3.new(1, 1, 1)
	label.ZIndex = z
	applySlice(label, key)
	label.Parent = parent
	return label
end

-- Cadre de carte : la découpe a 6 px de marge transparente, le cadre est donc posé 6 px plus large que la zone.
function ShopKit.card(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	tint: Color3,
	gradientHeight: number?,
	z: number?
): Frame
	local level = z or 1
	local holder = Instance.new("Frame")
	holder.Name = "Card"
	holder.BackgroundTransparency = 1
	holder.Position = UDim2.fromOffset(x, y)
	holder.Size = UDim2.fromOffset(w, h)
	holder.ZIndex = level
	holder.Parent = parent
	-- Les découpes sont teintées par multiplication : le fond marine serait noirci, il est donc redessiné sous le contour.
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = Theme.Color.night
	fill.BackgroundTransparency = 0.04
	fill.BorderSizePixel = 0
	fill.Position = UDim2.fromOffset(4, 4)
	fill.Size = UDim2.new(1, -8, 1, -8)
	fill.ZIndex = level
	fill.Parent = holder
	if gradientHeight then
		local gradient =
			ShopKit.sliced(holder, "bou_card_gradient", -6, -6, w + 12, gradientHeight, level + 1, tint)
		gradient.Name = "Gradient"
		gradient.ImageTransparency = 0.7
	end
	local frame = ShopKit.sliced(holder, "bou_card_frame", -6, -6, w + 12, h + 12, level + 2, tint)
	frame.Name = "Frame"
	return holder
end

function ShopKit.text(
	parent: Instance,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	size: number,
	face: Font,
	tint: Color3,
	align: Enum.TextXAlignment?,
	z: number?
): TextLabel
	return HudV2.zone(parent, text, x, y, w, h, size, face, tint, align, z or 8)
end

-- Étiquette blanche teintée (ges_tag_white) avec son texte.
function ShopKit.tag(
	parent: Instance,
	text: string,
	x: number,
	y: number,
	w: number,
	h: number,
	tint: Color3,
	textColor: Color3?,
	z: number?
): ImageLabel
	local level = z or 6
	local tag = ShopKit.sliced(parent, "ges_tag_white", x, y, w, h, level, tint)
	tag.Name = "Tag"
	ShopKit.text(
		tag,
		text,
		10,
		0,
		w - 20,
		h,
		math.max(12, math.floor(h * 0.42)),
		Theme.Font.title,
		textColor or Color3.new(1, 1, 1),
		Enum.TextXAlignment.Center,
		level + 1
	)
	return tag
end

export type Button = {
	frame: ImageLabel,
	hit: TextButton,
	setEnabled: (enabled: boolean) -> (),
	setVisible: (visible: boolean) -> (),
}

-- Bouton image à états : `keys` = { normal, hover, pressed, disabled? } ; clic = Activated du `hit`.
local function stateButton(
	parent: Instance,
	keys: { normal: string, hover: string, pressed: string, disabled: string? },
	x: number,
	y: number,
	w: number,
	h: number,
	z: number,
	sliced: boolean
): Button
	local face = if sliced
		then ShopKit.sliced(parent, keys.normal, x, y, w, h, z)
		else ShopKit.img(parent, keys.normal, x, y, w, h, z)
	face.Name = "Button"
	local hit = HudV2.hit(face, z + 3)
	local enabled, hovered, pressed = true, false, false
	local function paint()
		local key = if not enabled and keys.disabled
			then keys.disabled
			elseif pressed then keys.pressed
			elseif hovered then keys.hover
			else keys.normal
		applySlice(face, key)
		if not sliced then
			face.ScaleType = Enum.ScaleType.Fit
		end
		face.ImageTransparency = if enabled or keys.disabled then 0 else 0.45
	end
	hit.MouseEnter:Connect(function()
		hovered = true
		paint()
	end)
	hit.MouseLeave:Connect(function()
		hovered, pressed = false, false
		paint()
	end)
	hit.MouseButton1Down:Connect(function()
		pressed = true
		paint()
	end)
	hit.MouseButton1Up:Connect(function()
		pressed = false
		paint()
	end)
	return {
		frame = face,
		hit = hit,
		setEnabled = function(value)
			enabled = value
			hit.Active = value
			hit.Interactable = value
			paint()
		end,
		setVisible = function(value)
			face.Visible = value
		end,
	}
end

-- Gros bouton de Design (match_btn_<prefix>_*) à la taille voulue, libellé posé par le jeu.
function ShopKit.bigButton(
	parent: Instance,
	prefix: string,
	label: string,
	x: number,
	y: number,
	w: number,
	h: number,
	textColor: Color3?,
	z: number?
): Button & { label: TextLabel }
	local level = z or 6
	local base = "match_btn_" .. prefix
	local button = stateButton(parent, {
		normal = base .. "_normal",
		hover = base .. "_survol",
		pressed = if SPEC[base .. "_presse"] then base .. "_presse" else base .. "_survol",
		disabled = if SPEC[base .. "_grise"] then base .. "_grise" else nil,
	}, x, y, w, h, level, true)
	local text = ShopKit.text(
		button.frame,
		label,
		0.1 * w,
		0,
		0.8 * w,
		h * 0.9,
		30,
		Theme.Font.title,
		textColor or ShopKit.INK,
		Enum.TextXAlignment.Center,
		level + 1
	)
	return {
		frame = button.frame,
		hit = button.hit,
		setEnabled = button.setEnabled,
		setVisible = button.setVisible,
		label = text,
	}
end

export type PriceButton = Button & { setPrice: (price: number?, soon: boolean) -> () }

-- Bouton de prix : icône Robux officielle + prix ; « BIENTÔT » grisé quand le produit n'a pas encore d'identifiant.
function ShopKit.priceButton(
	parent: Instance,
	tone: "cyan" | "jaune",
	x: number,
	y: number,
	w: number,
	h: number,
	z: number?
): PriceButton
	local level = z or 6
	local base = "bou_btn_prix_" .. tone
	local button = stateButton(parent, {
		normal = base .. "_normal",
		hover = base .. "_survol",
		pressed = base .. "_actif",
	}, x, y, w, h, level, true)
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Position = UDim2.fromOffset(18, 0)
	content.Size = UDim2.new(1, -36, 1, -8)
	content.ZIndex = level + 1
	content.Parent = button.frame
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 8)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = content
	local iconSize = math.floor(h * 0.4)
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Image = ShopKit.ROBUX_ICON
	icon.ImageColor3 = ShopKit.INK
	icon.Size = UDim2.fromOffset(iconSize, iconSize)
	icon.LayoutOrder = 1
	icon.ZIndex = level + 2
	icon.Parent = content
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, h * 0.7)
	label.FontFace = Theme.Font.title
	label.TextSize = math.floor(h * 0.36)
	label.TextColor3 = ShopKit.INK
	label.LayoutOrder = 2
	label.ZIndex = level + 2
	label.Parent = content
	local function setPrice(price: number?, soon: boolean)
		icon.Visible = not soon and price ~= nil
		label.Text = if soon or price == nil then "BIENTÔT" else tostring(price)
		button.frame.ImageTransparency = if soon then 0.45 else 0
		button.hit.Active = not soon
		button.hit.Interactable = not soon
	end
	return {
		frame = button.frame,
		hit = button.hit,
		setEnabled = button.setEnabled,
		setVisible = button.setVisible,
		setPrice = setPrice,
	}
end

-- Pastille TAUX (obligatoire sur tout achat aléatoire payant) : cliquable, ouvre la fenêtre des taux.
function ShopKit.ratesChip(
	parent: Instance,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number?
): TextButton
	local level = z or 6
	local chip = ShopKit.img(parent, "bou_rates_chip", x, y, w, h, level)
	chip.Name = "RatesChip"
	-- La découpe est une plaque vide : rond cyan « i » et libellé posés par le jeu.
	local d = math.floor(h * 0.52)
	local disc = Instance.new("Frame")
	disc.Name = "Disc"
	disc.BackgroundColor3 = Theme.Color.cyan
	disc.BorderSizePixel = 0
	disc.Position = UDim2.fromOffset(math.floor(w * 0.16), math.floor((h - d) / 2))
	disc.Size = UDim2.fromOffset(d, d)
	disc.ZIndex = level + 1
	disc.Parent = chip
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = disc
	ShopKit.text(
		disc,
		"i",
		0,
		0,
		d,
		d,
		math.floor(d * 0.8),
		Theme.Font.title,
		ShopKit.INK,
		Enum.TextXAlignment.Center,
		level + 2
	)
	ShopKit.text(
		chip,
		"TAUX",
		math.floor(w * 0.16) + d + 10,
		0,
		math.floor(w * 0.5),
		h,
		math.floor(h * 0.42),
		Theme.Font.title,
		Theme.Color.cyan,
		nil,
		level + 1
	)
	return HudV2.hit(chip, level + 3)
end

-- Fond commun d'un écran : voile cliquable + calque 1920 × 1080.
function ShopKit.screen(
	playerGui: PlayerGui,
	name: string,
	order: number,
	veilAlpha: number
): (ScreenGui, Frame, TextButton)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.DisplayOrder = order
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui
	local veil = Instance.new("TextButton")
	veil.Name = "Veil"
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Theme.Color.abyss
	veil.BackgroundTransparency = veilAlpha
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.ZIndex = 1
	veil.Parent = gui
	local canvas = HudV2.canvas(gui, 2)
	return gui, canvas, veil
end

-- En-tête d'écran (plaque, bloc d'accent, icône, titre, sous-titre) + capsules de monnaies.
function ShopKit.header(
	canvas: Frame,
	title: string,
	subtitle: string,
	accent: Color3,
	iconKey: string
): (TextLabel, TextLabel)
	ShopKit.sliced(canvas, "ges_screen_header", 0, 0, 772, 102, 2)
	local block = HudV2.image(canvas, "hub_club_accent", 0, 0, 112, 102, 3, accent)
	ShopKit.img(block, iconKey, 18, 16, 66, 66, 4)
	ShopKit.text(canvas, title, 124, 14, 560, 44, 34, Theme.Font.title, Color3.new(1, 1, 1), nil, 4)
	ShopKit.text(canvas, subtitle, 126, 58, 600, 28, 17, Theme.Font.uiBold, ShopKit.DIM, nil, 4)
	local prestige = HudV2.currency(canvas, HudV2.CURRENCY_X[1], 21, "cur_prestige")
	local notoriety = HudV2.currency(canvas, HudV2.CURRENCY_X[2], 21, "cur_notoriete")
	return prestige, notoriety
end

-- Montants des capsules (Prestige, Notoriété) d'après le profil.
function ShopKit.setWallet(prestige: TextLabel, notoriety: TextLabel, profile: any)
	if type(profile) == "table" then
		prestige.Text = ShopKit.thousands(profile.prestige or 0)
		notoriety.Text = ShopKit.thousands(profile.notoriety or 0)
	end
end

function ShopKit.closeButton(parent: Instance, x: number, y: number, z: number?): Button
	local level = z or 8
	local button = stateButton(parent, {
		normal = "bou_btn_fermer_normal",
		hover = "bou_btn_fermer_survol",
		pressed = "bou_btn_fermer_actif",
	}, x, y, 92, 75, level, false)
	button.frame.Name = "CloseButton"
	ShopKit.text(
		button.frame,
		"×",
		0,
		0,
		92,
		75,
		39,
		Theme.Font.title,
		Color3.new(1, 1, 1),
		Enum.TextXAlignment.Center,
		level + 1
	)
	return button
end

function ShopKit.thousands(n: number): string
	return HudV2.thousands(n)
end

-- Secondes restantes jusqu'au prochain minuit UTC (renouvellement du jour côté serveur).
function ShopKit.untilMidnight(): string
	local left = 86400 - (os.time() % 86400)
	return ("%d h %02d"):format(left // 3600, (left % 3600) // 60)
end

function ShopKit.tween(target: Instance, info: TweenInfo, goal: { [string]: any })
	TweenService:Create(target, info, goal):Play()
end

return ShopKit
