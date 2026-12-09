--!strict
-- Boutique Robux (SHOP-001, UI-022 lot D) : onglets Offres / Recrutement / Prestige / Game pass, pack de démarrage,
-- popup « + » des monnaies, fenêtre des taux. Spec assets/blender/PROMPT_UI_Boutique_v3.md, maquettes
-- assets/blender/ui/renders/shop_live/. Tout vient de Config/Monetization (noms, prix, contenus).
-- Le client n'envoie que des intentions (PromptPurchase, MarkStarterSeen) : le serveur valide, ouvre l'achat Robux et
-- crédite dans ProcessReceipt. Un produit sans identifiant (id = 0) ou non servi s'affiche « BIENTÔT ».

local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Items = require(Config:WaitForChild("Items"))
local Monetization = require(Config:WaitForChild("Monetization"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local Rarities = require(Config:WaitForChild("Rarities"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))
local K = require(script.Parent:WaitForChild("ShopKit"))

local ShopUI = {}

export type Deps = {
	prompt: (kind: string, key: string) -> any, -- PromptPurchase : { ok, error? }
	markStarterSeen: () -> (),
	openCodes: () -> (),
	openDaily: () -> (),
	notify: (message: string, isError: boolean?) -> (),
}

export type Handle = {
	open: (tab: string?) -> (),
	openPlus: (missing: number?) -> (),
	openStarter: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	starterAvailable: () -> boolean,
	onClosed: (callback: () -> ()) -> (),
}

local color = Theme.Color
local font = Theme.Font
local WHITE = Color3.new(1, 1, 1)
local INK, DIM, GOLD = K.INK, K.DIM, K.GOLD

local TABS = {
	{ id = "offers", label = "OFFRES", icon = "shop_tab_offres" },
	{ id = "recruit", label = "RECRUTEMENT", icon = "shop_tab_recrutement" },
	{ id = "prestige", label = "PRESTIGE", icon = "shop_tab_prestige" },
	{ id = "gamepass", label = "GAME PASS", icon = "shop_tab_gamepass" },
}

local BOOSTS = {
	{ key = "xp2_30m", icon = "boost_xp2_30m" },
	{ key = "xp3_30m", icon = "boost_xp3_30m" },
	{ key = "notoriety2_1h", icon = "boost_notoriety2_1h" },
	{ key = "finish_training", icon = "boost_finish_training" },
	{ key = "finish_all_training", icon = "boost_finish_training" },
}
local MATCH_ITEMS = { "isotonic_pack", "bento_pack" }
local PRESTIGE_ICON = {
	prestige_small = "prestige_small",
	prestige_medium = "prestige_medium",
	prestige_large = "prestige_large",
}
-- Clés Robux ×10 de chaque pack (×1 et ×5 viennent de Config/RecruitPacks).
local TEN_KEY = { tilleuls = "recruit_10", elite = "recruit_elite_10", tournoi = "recruit_tournoi_10" }

local ERRORS: { [string]: string } = {
	product_unavailable = "Bientôt disponible.",
	already_owned = "Pack déjà acheté : offre unique.",
	paid_random_restricted = "Cet achat n'est pas disponible dans ton pays.",
	cooldown = "Patiente un instant.",
	invalid = "Achat impossible.",
}

local function upper(text: string): string
	return S.upper(text)
end

local function clear(instance: Instance)
	for _, child in instance:GetChildren() do
		child:Destroy()
	end
end

-- Produit servi par le serveur et déjà créé sur le Creator Hub ?
local function productState(key: string?): (Monetization.Product?, boolean)
	local product = if key then Monetization.PRODUCT_BY_KEY[key] else nil
	local soon = product == nil or product.id == 0 or Monetization.IMPLEMENTED_PRODUCTS[key :: string] ~= true
	return product, soon
end

local function wrapped(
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
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(x, y)
	label.Size = UDim2.fromOffset(w, h)
	label.FontFace = face
	label.TextSize = size
	label.TextColor3 = tint
	label.TextWrapped = true
	label.TextXAlignment = align or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Text = text
	label.ZIndex = z or 8
	label.Parent = parent
	return label
end

function ShopUI.mount(playerGui: PlayerGui, deps: Deps): Handle
	local player = Players.LocalPlayer
	local gui, canvas = K.screen(playerGui, "ShopUI", 40, 0.2)
	local profile: any = nil
	local tab = "offers"
	local opened = false
	local closedCallback: (() -> ())? = nil
	local lastPrestige: number? = nil
	local paidRandomRestricted = false
	local ownedPasses: { [string]: boolean } = {}

	-- ─── Fixe : en-tête, onglets, fermer ────────────────────────────────────
	local prestigeLabel, notorietyLabel = K.header(
		canvas,
		"BOUTIQUE",
		"ACHATS EN ROBUX · CONTENU ACCORDÉ PAR LE SERVEUR",
		color.orange,
		"menu_boutique"
	)
	local closeButton = K.closeButton(canvas, 1833, 114)
	local tabLayer = Instance.new("Frame")
	tabLayer.Name = "Tabs"
	tabLayer.BackgroundTransparency = 1
	tabLayer.Size = UDim2.fromScale(1, 1)
	tabLayer.Parent = canvas
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.BackgroundTransparency = 1
	content.Size = UDim2.fromScale(1, 1)
	content.ZIndex = 3
	content.Parent = canvas
	local popups = Instance.new("Frame")
	popups.Name = "Popups"
	popups.BackgroundTransparency = 1
	popups.Size = UDim2.fromScale(1, 1)
	popups.ZIndex = 30
	popups.Parent = canvas

	local function closePopups()
		clear(popups)
	end

	local function paidRandomShown(): boolean
		return not paidRandomRestricted
	end

	local function buy(kind: string, key: string)
		local ok, result = pcall(deps.prompt, kind, key)
		if not ok then
			deps.notify("Erreur réseau, réessaie.", true)
		elseif type(result) == "table" and not result.ok then
			deps.notify(ERRORS[result.error] or "Achat impossible.", true)
		end
	end

	-- Bouton de prix relié à un produit.
	local function productButton(
		parent: Instance,
		key: string,
		tone: "cyan" | "jaune",
		x: number,
		y: number,
		w: number,
		h: number,
		z: number?
	): K.PriceButton
		local product, soon = productState(key)
		local button = K.priceButton(parent, tone, x, y, w, h, z)
		button.setPrice(if product then product.price else nil, soon)
		button.hit.Activated:Connect(function()
			buy("product", key)
		end)
		return button
	end

	-- ─── Fenêtres flottantes (taux, starter, « + ») ──────────────────────────
	local function popupShell(width: number, height: number, tint: Color3): (Frame, Frame)
		closePopups()
		local blocker = Instance.new("TextButton")
		blocker.Name = "Blocker"
		blocker.Text = ""
		blocker.AutoButtonColor = false
		blocker.BackgroundColor3 = color.abyss
		blocker.BackgroundTransparency = 0.45
		blocker.BorderSizePixel = 0
		blocker.Size = UDim2.fromScale(1, 1)
		blocker.ZIndex = 30
		blocker.Parent = popups
		local window = Instance.new("Frame")
		window.Name = "Window"
		window.BackgroundTransparency = 1
		window.AnchorPoint = Vector2.new(0.5, 0.5)
		window.Position = UDim2.fromOffset(960, 540)
		window.Size = UDim2.fromOffset(width, height)
		window.ZIndex = 31
		window.Parent = popups
		local scale = Instance.new("UIScale")
		scale.Scale = 0.85
		scale.Parent = window
		Theme.tween(scale, Theme.Tween.reveal, { Scale = 1 })
		K.sliced(window, "bou_popup_frame", -21, -16, width + 42, height + 32, 31, tint:Lerp(WHITE, 0.55))
		return window, blocker
	end

	-- Fenêtre des taux (obligatoire sur tout achat aléatoire).
	local function showRates(pack: RecruitPacks.Pack)
		local window, blocker = popupShell(640, 640, color.cyan)
		blocker.Activated:Connect(closePopups)
		K.text(
			window,
			"TAUX DE RECRUTEMENT",
			30,
			24,
			580,
			54,
			38,
			font.title,
			WHITE,
			Enum.TextXAlignment.Center,
			33
		)
		K.text(
			window,
			upper(`{pack.title} {pack.subtitle}`),
			30,
			80,
			580,
			32,
			22,
			font.uiBold,
			color.cyan,
			Enum.TextXAlignment.Center,
			33
		)
		local y = 140
		for _, rarity in Rarities.ORDER do
			local rate = pack.rates[rarity]
			if rate and rate > 0 then
				K.text(
					window,
					upper(Rarities.INFO[rarity].displayName),
					80,
					y,
					280,
					44,
					26,
					font.title,
					Theme.rarityInk(rarity),
					nil,
					33
				)
				local text = (("%g"):format(rate):gsub("%.", ",")) .. " %"
				K.text(window, text, 360, y, 200, 44, 26, font.title, WHITE, Enum.TextXAlignment.Right, 33)
				y += 56
			end
		end
		wrapped(
			window,
			`Garantie : au moins {Rarities.INFO[pack.pity.minRarity].displayName} sur {pack.pity.threshold} tirages sans l'obtenir.`,
			40,
			y + 10,
			560,
			60,
			18,
			font.body,
			DIM,
			Enum.TextXAlignment.Center,
			33
		)
		local back = K.bigButton(window, "secondaire", "FERMER", 200, 560, 240, 64, WHITE, 33)
		back.hit.Activated:Connect(closePopups)
	end

	local function starterRows(): { { icon: string, text: string } }
		local rows = {}
		local starter = Monetization.STARTER
		table.insert(rows, { icon = "pack_tilleuls", text = `{starter.draws} × DOSSIER DE RECRUTEMENT` })
		table.insert(rows, { icon = "cur_prestige", text = `{K.thousands(starter.prestige)} PRESTIGE` })
		for itemId, count in starter.items do
			local item = Items.get(itemId)
			if item then
				table.insert(
					rows,
					{ icon = "item_" .. itemId, text = upper(`{count} × {item.displayName}`) }
				)
			end
		end
		return rows
	end

	-- Pack de démarrage en popup (après le tutoriel, une seule fois) ; PLUS TARD / croix = reste dans Offres.
	local function showStarter()
		local product, soon = productState("starter_pack")
		local window, blocker = popupShell(1020, 720, GOLD)
		local function dismiss()
			closePopups()
		end
		blocker.Activated:Connect(dismiss)
		local clip = Instance.new("Frame")
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Size = UDim2.fromOffset(1020, 720)
		clip.ZIndex = 31
		clip.Parent = window
		local haloImage = K.img(clip, "bou_halo", 20, 90, 520, 520, 32, GOLD)
		haloImage.ImageTransparency = 0.55
		Theme.tween(
			haloImage,
			TweenInfo.new(20, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
			{ Rotation = 360 }
		)
		local gift = K.img(window, "offer_starter", 70, 160, 420, 420, 34)
		gift.Name = "Gift"
		Theme.tween(
			gift,
			TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Position = UDim2.fromOffset(70, 142) }
		)
		K.tag(window, "OFFRE DE BIENVENUE", 250, -26, 520, 52, color.orange, INK, 36)
		K.text(window, "PACK DE", 520, 76, 460, 50, 36, font.title, WHITE, nil, 34)
		K.text(window, "DÉMARRAGE", 520, 124, 480, 84, 64, font.title, GOLD, nil, 34)
		for i, row in starterRows() do
			local y = 236 + (i - 1) * 70
			K.img(window, row.icon, 520, y, 52, 52, 34)
			K.text(window, row.text, 590, y, 400, 52, 22, font.title, WHITE, nil, 34)
		end
		K.tag(window, "PROPOSÉ UNE SEULE FOIS", 60, 620, 380, 46, color.red, WHITE, 34)
		local chip = K.ratesChip(window, 520, 462, 180, 46, 34)
		chip.Activated:Connect(function()
			local pack = RecruitPacks.get("tilleuls")
			if pack then
				showRates(pack)
			end
		end)
		local later = K.bigButton(window, "secondaire", "PLUS TARD", 500, 590, 220, 84, WHITE, 34)
		later.hit.Activated:Connect(dismiss)
		local get = K.priceButton(window, "jaune", 740, 584, 250, 96, 34)
		get.setPrice(if product then product.price else nil, soon)
		get.hit.Activated:Connect(function()
			buy("product", "starter_pack")
		end)
		local close = K.closeButton(window, 940, -30, 38)
		close.hit.Activated:Connect(dismiss)
		-- Le cadeau a été proposé : le serveur retient qu'il ne faut plus l'imposer.
		deps.markStarterSeen()
	end

	-- Popup « + » / pas assez de Prestige : trois sacs, le plus petit suffisant est mis en avant.
	local buildTab: (id: string) -> ()
	local function showPlus(missing: number?)
		local window, blocker = popupShell(930, 705, color.cyan)
		blocker.Activated:Connect(closePopups)
		K.text(
			window,
			if missing then "PAS ASSEZ DE PRESTIGE" else "AJOUTER DU PRESTIGE",
			30,
			26,
			870,
			64,
			44,
			font.title,
			WHITE,
			Enum.TextXAlignment.Center,
			33
		)
		if missing then
			K.text(
				window,
				`Il te manque {K.thousands(missing)} Prestige pour cette action.`,
				30,
				92,
				870,
				34,
				22,
				font.uiBold,
				DIM,
				Enum.TextXAlignment.Center,
				33
			)
		else
			K.text(
				window,
				"Choisis un sac, le contenu est accordé tout de suite.",
				30,
				92,
				870,
				34,
				22,
				font.uiBold,
				DIM,
				Enum.TextXAlignment.Center,
				33
			)
		end
		local keys = {}
		for key in Monetization.PRESTIGE_PACKS do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return Monetization.PRESTIGE_PACKS[a] < Monetization.PRESTIGE_PACKS[b]
		end)
		local suitable: string? = nil
		if missing then
			for _, key in keys do
				if Monetization.PRESTIGE_PACKS[key] >= missing then
					suitable = key
					break
				end
			end
		end
		for i, key in keys do
			local product = Monetization.PRODUCT_BY_KEY[key]
			local x = 39 + (i - 1) * 291
			local highlighted = key == suitable
			local card = K.card(window, x, 150, 270, 345, if highlighted then GOLD else color.cyan, nil, 32)
			K.img(card, PRESTIGE_ICON[key] or "prestige_small", 50, 14, 170, 150, 34)
			K.text(
				card,
				upper(if product then product.displayName else key),
				10,
				170,
				250,
				34,
				20,
				font.title,
				WHITE,
				Enum.TextXAlignment.Center,
				34
			)
			K.img(card, "cur_prestige", 36, 214, 44, 44, 34)
			K.text(
				card,
				K.thousands(Monetization.PRESTIGE_PACKS[key]),
				88,
				210,
				160,
				52,
				34,
				font.title,
				GOLD,
				nil,
				34
			)
			productButton(card, key, if highlighted then "jaune" else "cyan", 28, 268, 214, 64, 34)
			if highlighted then
				K.tag(card, "SUFFISANT", 60, -22, 150, 36, K.GREEN, INK, 36)
			end
		end
		local shop = K.bigButton(window, "secondaire", "VOIR LA BOUTIQUE", 285, 560, 360, 84, WHITE, 33)
		shop.label.TextSize = 24
		shop.hit.Activated:Connect(function()
			closePopups()
			tab = "prestige"
			buildTab(tab)
		end)
		K.text(
			window,
			"Gagne aussi du Prestige en jouant : matchs, quêtes, récompense du jour.",
			30,
			660,
			870,
			30,
			17,
			font.note,
			DIM,
			Enum.TextXAlignment.Center,
			33
		)
	end

	-- ─── Onglets ──────────────────────────────────────────────────────────────
	local function statusLine(text: string, y: number, x: number?)
		K.text(content, text, x or 420, y, 1400, 36, 18, font.note, DIM, nil, 8)
	end

	local function sideNote()
		wrapped(
			content,
			"Les tirages payants affichent leurs taux.\nCoupés si les objets aléatoires payants sont restreints dans ton pays.",
			51,
			888,
			330,
			100,
			16,
			font.body,
			DIM
		)
	end

	local function buildOffers()
		-- Vedette : pack de démarrage (carte payante aléatoire : masquée si restreinte).
		local starterProduct, starterSoon = productState("starter_pack")
		if paidRandomShown() then
			local card = K.card(content, 420, 144, 840, 495, GOLD, 200, 1)
			local clip = Instance.new("Frame")
			clip.BackgroundTransparency = 1
			clip.ClipsDescendants = true
			clip.Size = UDim2.fromOffset(840, 495)
			clip.ZIndex = 3
			clip.Parent = card
			local haloImage = K.img(clip, "bou_halo", 225, -60, 600, 600, 3, GOLD)
			haloImage.ImageTransparency = 0.55
			haloImage.Position = UDim2.fromOffset(-75, -53)
			haloImage.Size = UDim2.fromOffset(600, 600)
			Theme.tween(
				haloImage,
				TweenInfo.new(20, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, -1),
				{ Rotation = 360 }
			)
			local gift = K.img(card, "offer_starter", 45, 96, 360, 360, 6)
			Theme.tween(
				gift,
				TweenInfo.new(1.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ Position = UDim2.fromOffset(45, 82) }
			)
			K.tag(card, "UNE SEULE FOIS", -11, 21, 311, 45, color.red, WHITE, 6)
			K.text(card, "PACK DE", 437, 82, 380, 48, 33, font.title, WHITE, nil, 8)
			K.text(card, "DÉMARRAGE", 437, 128, 400, 78, 51, font.title, GOLD, nil, 8)
			for i, row in starterRows() do
				local y = 190 + (i - 1) * 62
				K.img(card, row.icon, 442, y, 44, 44, 8)
				K.text(card, row.text, 500, y, 330, 44, 21, font.title, WHITE, nil, 8)
			end
			local chip = K.ratesChip(card, 435, 391, 190, 49, 8)
			chip.Activated:Connect(function()
				local pack = RecruitPacks.get("tilleuls")
				if pack then
					showRates(pack)
				end
			end)
			local price = K.priceButton(card, "jaune", 630, 385, 225, 92, 8)
			price.setPrice(if starterProduct then starterProduct.price else nil, starterSoon)
			price.hit.Activated:Connect(function()
				buy("product", "starter_pack")
			end)
		end

		-- Boosts (colonne de droite).
		K.sliced(content, "bou_section_header", 1305, 144, 510, 66, 2)
		K.text(content, "BOOSTS", 1335, 150, 200, 54, 24, font.title, color.cyan, nil, 8)
		K.text(
			content,
			"CUMULABLES AVEC LES GAME PASS",
			1500,
			156,
			290,
			42,
			15,
			font.uiBold,
			DIM,
			Enum.TextXAlignment.Right,
			8
		)
		for i, boost in BOOSTS do
			local product = Monetization.PRODUCT_BY_KEY[boost.key]
			local y = 213 + (i - 1) * 99
			K.sliced(content, "bou_row_plate", 1305, y, 572, 99, 2)
			K.img(content, boost.icon, 1335, y + 14, 72, 72, 4)
			local name, duration = "", "INSTANTANÉ"
			if product then
				local base, inside = product.displayName:match("^(.-)%s*%((.-)%)$")
				name = base or product.displayName
				duration = if inside then upper(inside) else "INSTANTANÉ"
			end
			K.text(content, upper(name), 1420, y + 16, 270, 36, 22, font.title, WHITE, nil, 8)
			K.text(content, duration, 1420, y + 54, 270, 28, 16, font.uiBold, DIM, nil, 8)
			productButton(content, boost.key, "cyan", 1680, y + 18, 165, 63, 6)
		end

		-- Objets de match.
		K.sliced(content, "bou_section_header", 420, 672, 855, 66, 2)
		K.text(content, "OBJETS DE MATCH", 450, 678, 400, 54, 24, font.title, color.cyan, nil, 8)
		K.text(content, "HORS PVP", 1000, 684, 250, 42, 15, font.uiBold, DIM, Enum.TextXAlignment.Right, 8)
		for i, key in MATCH_ITEMS do
			local product = Monetization.PRODUCT_BY_KEY[key]
			local x = 420 + (i - 1) * 426
			local card = K.card(content, x, 746, 416, 225, color.cyan, nil, 1)
			local itemId = next(Monetization.ITEM_PACKS[key] or {})
			if itemId then
				K.img(card, "item_" .. itemId, 20, 40, 120, 120, 6)
			end
			if product then
				K.text(card, upper(product.displayName), 160, 30, 240, 70, 20, font.title, WHITE, nil, 8)
				K.text(card, product.description, 160, 100, 240, 30, 16, font.body, DIM, nil, 8)
			end
			productButton(card, key, "cyan", 190, 140, 200, 66, 6)
		end
		sideNote()
	end

	local function buildRecruit()
		if not paidRandomShown() then
			K.text(
				content,
				"Les dossiers payants ne sont pas disponibles dans ton pays.",
				420,
				480,
				1400,
				60,
				30,
				font.title,
				DIM,
				Enum.TextXAlignment.Center,
				8
			)
			return
		end
		local x = 0
		for _, pack in RecruitPacks.LIST do
			if pack.id == "cible" or pack.soon then
				continue
			end
			local tint = Theme.Accent[pack.accent] or color.cyan
			local left = 420 + x * 477
			x += 1
			local card = K.card(content, left, 150, 452, 840, tint, 360, 1)
			K.tag(card, pack.tag, 28, 23, 232, 38, tint, INK, 6)
			K.img(card, pack.image, 76, 44, 300, 300, 4)
			K.text(card, upper(pack.title), 40, 370, 260, 40, 27, font.title, WHITE, nil, 8)
			K.text(card, upper(pack.subtitle), 40, 408, 260, 50, 36, font.title, tint, nil, 8)
			local chip = K.ratesChip(card, 290, 376, 150, 39, 8)
			chip.Activated:Connect(function()
				showRates(pack)
			end)
			local open = RecruitPacks.isOpen(pack, os.time())
			local rows = {
				{ mult = "×1", key = pack.robux.single },
				{ mult = "×5", key = pack.robux.multi },
				{ mult = "×10", key = TEN_KEY[pack.id] },
			}
			for i, row in rows do
				local y = 480 + (i - 1) * 111
				K.sliced(card, "bou_mult_row", 18, y, 422, 105, 3)
				K.text(card, row.mult, 56, y + 18, 130, 70, 42, font.title, WHITE, nil, 8)
				local button = productButton(
					card,
					row.key :: string,
					if i == 3 then "jaune" else "cyan",
					212,
					y + 14,
					214,
					69,
					6
				)
				if not open then
					button.setPrice(nil, true)
				end
				if i == 3 then
					K.tag(card, "MEILLEUR PRIX", 150, y - 14, 172, 30, color.red, WHITE, 8)
				end
			end
		end
		statusLine(
			"Tirage gratuit et tirages en Notoriété : écran de recrutement (bus → invocation).",
			1012,
			750
		)
	end

	local function buildPrestige()
		local keys = {}
		for key in Monetization.PRESTIGE_PACKS do
			table.insert(keys, key)
		end
		table.sort(keys, function(a, b)
			return Monetization.PRESTIGE_PACKS[a] < Monetization.PRESTIGE_PACKS[b]
		end)
		local baseProduct = Monetization.PRODUCT_BY_KEY[keys[1]]
		local baseRate = if baseProduct then Monetization.PRESTIGE_PACKS[keys[1]] / baseProduct.price else 1
		for i, key in keys do
			local product = Monetization.PRODUCT_BY_KEY[key]
			local top = i == #keys
			local tint = if top then GOLD else color.cyan
			local left = 420 + (i - 1) * 477
			local card = K.card(content, left, 195, 452, 660, tint, nil, 1)
			K.img(card, PRESTIGE_ICON[key] or "prestige_small", 76, 62, 300, 300, 4)
			K.text(
				card,
				upper(if product then product.displayName else key),
				20,
				386,
				412,
				40,
				22,
				font.title,
				WHITE,
				Enum.TextXAlignment.Center,
				8
			)
			K.img(card, "cur_prestige", 60, 432, 64, 64, 8)
			K.text(
				card,
				K.thousands(Monetization.PRESTIGE_PACKS[key]),
				136,
				432,
				280,
				70,
				54,
				font.title,
				GOLD,
				nil,
				8
			)
			productButton(card, key, if top then "jaune" else "cyan", 93, 552, 266, 90, 6)
			if product and baseProduct and i > 1 then
				local bonus =
					math.floor((Monetization.PRESTIGE_PACKS[key] / product.price / baseRate - 1) * 100 + 0.5)
				if bonus > 0 then
					K.tag(card, `+{bonus} %`, 288, 22, 150, 39, K.GREEN, INK, 8)
				end
			end
			if top then
				K.tag(card, "POPULAIRE", 22, 22, 205, 39, color.red, WHITE, 8)
			end
		end
		statusLine(
			"Le Prestige achète les améliorations du club, les objets et les cosmétiques (jamais un match gagné).",
			915,
			600
		)
	end

	local function buildGamePass()
		for i, pass in Monetization.GAMEPASSES do
			local col, row = (i - 1) % 4, (i - 1) // 4
			local isVip = pass.key == "vip"
			local tint = if isVip then GOLD else K.VIOLET
			local card = K.card(content, 420 + col * 348, 150 + row * 435, 327, 414, tint, 150, 1)
			K.img(card, `gp_{pass.key}_512`, 66, 24, 195, 195, 4)
			K.text(
				card,
				upper(pass.displayName),
				12,
				226,
				303,
				36,
				22,
				font.title,
				WHITE,
				Enum.TextXAlignment.Center,
				8
			)
			wrapped(card, pass.description, 24, 266, 279, 76, 16, font.body, DIM, Enum.TextXAlignment.Center)
			local soon = pass.id == 0 or Monetization.IMPLEMENTED_GAMEPASSES[pass.key] ~= true
			if ownedPasses[pass.key] then
				local owned = K.img(card, "bou_gp_owned", 22, 336, 282, 72, 6)
				K.img(owned, "daily_day_claimed", 40, 9, 54, 54, 7)
				K.text(owned, "POSSÉDÉ", 100, 0, 170, 72, 24, font.title, INK, nil, 8)
			elseif soon then
				local badge = K.img(card, "bou_gp_soon", 22, 336, 282, 72, 6)
				K.text(badge, "BIENTÔT", 0, 0, 282, 72, 24, font.title, DIM, Enum.TextXAlignment.Center, 8)
			else
				local button = K.priceButton(card, if isVip then "jaune" else "cyan", 45, 336, 237, 72, 6)
				button.setPrice(pass.price, false)
				button.hit.Activated:Connect(function()
					buy("pass", pass.key)
				end)
			end
		end
		local card = K.card(content, 420 + 3 * 348, 150 + 435, 327, 414, color.cyan, nil, 1)
		K.text(
			card,
			"PERMANENTS",
			12,
			150,
			303,
			50,
			34,
			font.title,
			color.cyan,
			Enum.TextXAlignment.Center,
			8
		)
		wrapped(
			card,
			"Un game pass s'achète une seule fois et reste à toi pour toujours.",
			30,
			210,
			267,
			100,
			18,
			font.body,
			DIM,
			Enum.TextXAlignment.Center
		)
	end

	local tabButtons: { [string]: ImageLabel } = {}
	local function paintTabs()
		clear(tabLayer)
		tabButtons = {}
		for i, def in TABS do
			local active = def.id == tab
			local y = 150 + (i - 1) * 138
			local x = if active then 63 else 45
			local image = K.img(
				tabLayer,
				if active then "bou_shop_tab_actif" else "bou_shop_tab_normal",
				x,
				y,
				357,
				132,
				4
			)
			image.Name = "Tab_" .. def.id
			tabButtons[def.id] = image
			K.img(image, def.icon, 27, 18, 84, 84, 5)
			K.text(image, def.label, 130, 36, 210, 60, 22, font.title, if active then INK else WHITE, nil, 6)
			if def.id == "offers" and profile and profile.starterSeen ~= true then
				K.img(image, "notif_dot", 290, 14, 30, 30, 7)
			end
			local hit = Instance.new("TextButton")
			hit.Name = "Hit"
			hit.Text = ""
			hit.AutoButtonColor = false
			hit.BackgroundTransparency = 1
			hit.Size = UDim2.fromScale(1, 1)
			hit.ZIndex = 9
			hit.Parent = image
			hit.MouseEnter:Connect(function()
				if def.id ~= tab then
					image.Image = S.img("bou_shop_tab_survol")
				end
			end)
			hit.MouseLeave:Connect(function()
				if def.id ~= tab then
					image.Image = S.img("bou_shop_tab_normal")
				end
			end)
			hit.Activated:Connect(function()
				if tab ~= def.id then
					tab = def.id
					closePopups()
					buildTab(tab)
				end
			end)
		end
		-- Accès rapides : récompense du jour et codes.
		local daily = K.bigButton(tabLayer, "secondaire", "CADEAU DU JOUR", 45, 716, 330, 74, WHITE, 6)
		daily.label.TextSize = 24
		daily.hit.Activated:Connect(deps.openDaily)
		local codes = K.bigButton(tabLayer, "secondaire", "CODES", 45, 796, 330, 74, WHITE, 6)
		codes.label.TextSize = 24
		codes.hit.Activated:Connect(deps.openCodes)
	end

	buildTab = function(id: string)
		tab = id
		clear(content)
		paintTabs()
		if id == "offers" then
			buildOffers()
		elseif id == "recruit" then
			buildRecruit()
		elseif id == "prestige" then
			buildPrestige()
		else
			buildGamePass()
		end
	end

	local function refreshOwnership()
		task.spawn(function()
			for _, pass in Monetization.GAMEPASSES do
				if pass.id > 0 and Monetization.IMPLEMENTED_GAMEPASSES[pass.key] == true then
					local ok, owns = pcall(function()
						return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
					end)
					ownedPasses[pass.key] = ok and owns == true
				end
			end
			if opened and tab == "gamepass" then
				buildTab(tab)
			end
		end)
	end

	-- PolicyService : affichage seulement (le serveur refuse déjà un achat aléatoire restreint).
	task.spawn(function()
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if ok and type(info) == "table" then
			paidRandomRestricted = info.ArePaidRandomItemsRestricted == true
		else
			paidRandomRestricted = not RunService:IsStudio()
		end
		if opened then
			buildTab(tab)
		end
	end)

	local function updateWallet()
		if profile then
			prestigeLabel.Text = K.thousands(profile.prestige or 0)
			notorietyLabel.Text = K.thousands(profile.notoriety or 0)
		end
	end

	local function close()
		if not opened then
			return
		end
		opened = false
		gui.Enabled = false
		closePopups()
		if closedCallback then
			closedCallback()
		end
	end

	local function show(id: string)
		if not opened then
			opened = true
			gui.Enabled = true
			refreshOwnership()
		end
		updateWallet()
		buildTab(id)
	end

	closeButton.hit.Activated:Connect(close)
	UserInputService.InputBegan:Connect(function(input, processed)
		if opened and not processed and input.KeyCode == Enum.KeyCode.Escape then
			if #popups:GetChildren() > 0 then
				closePopups()
			else
				close()
			end
		end
	end)

	return {
		open = function(id)
			show(id or "offers")
		end,
		openPlus = function(missing)
			show("prestige")
			showPlus(missing)
		end,
		openStarter = function()
			show("offers")
			showStarter()
		end,
		close = close,
		isOpen = function()
			return opened
		end,
		setProfile = function(newProfile)
			profile = newProfile
			if type(newProfile) == "table" then
				local prestige = newProfile.prestige
				if opened and type(prestige) == "number" and lastPrestige and prestige > lastPrestige then
					deps.notify(`+{K.thousands(prestige - lastPrestige)} PRESTIGE`)
				end
				if type(prestige) == "number" then
					lastPrestige = prestige
				end
			end
			updateWallet()
		end,
		starterAvailable = function()
			local product, soon = productState("starter_pack")
			local bought = profile ~= nil and (profile :: any).starterBought == true
			return product ~= nil and not soon and not paidRandomRestricted and not bought
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
	}
end

return ShopUI
