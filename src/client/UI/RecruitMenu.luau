--!strict
-- Écran « Recrutement » (DA Gala, maquettes assets/blender/ui/renders/Gacha_*.png) :
-- bannière plein écran illustrée, onglets de pack, colonne d'information à gauche, recrue vedette à droite,
-- paire de boutons crème ×1 / ×5 en bas à droite, et fenêtre parchemin des taux (obligatoire).
-- Le client n'envoie que « pack + nombre » ; le serveur (RecruitService) valide coût, palier et distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local Monetization = require(Config:WaitForChild("Monetization"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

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

local function thousands(n: number): string
	local s = tostring(math.floor(n))
	return (s:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", ""))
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

local function robuxAvailable(pack: RecruitPacks.Pack): boolean
	for _, key in pack.robux do
		if type(key) == "string" then
			local product = Monetization.PRODUCT_BY_KEY[key]
			if product and product.id ~= 0 then
				return true
			end
		end
	end
	return false
end

local function clearChildren(instance: Instance)
	for _, child in instance:GetChildren() do
		child:Destroy()
	end
end

-- Une rangée « nom · étoiles · taux » dans la fenêtre des taux.
local function ratesTable(parent: Instance, pack: RecruitPacks.Pack, order: number)
	local box = Instance.new("Frame")
	box.BackgroundTransparency = 1
	box.Size = UDim2.new(1, 0, 0, 0)
	box.AutomaticSize = Enum.AutomaticSize.Y
	box.LayoutOrder = order
	box.Parent = parent
	C.list(box, 4)

	for index, rarity in Rarities.ORDER do
		local rate = pack.rates[rarity] or 0
		if rate > 0 then
			local row = Instance.new("Frame")
			row.BackgroundColor3 = if index % 2 == 0 then color.creamRow else color.cream
			row.BorderSizePixel = 0
			row.Size = UDim2.new(1, 0, 0, 30)
			row.LayoutOrder = index
			row.Parent = box
			local glow = Theme.rarityGlow(rarity)
			local label = C.text({
				text = Theme.RARITY_NAME[rarity],
				font = font.ui,
				size = 15,
				color = glow,
				parent = row,
			})
			label.AutomaticSize = Enum.AutomaticSize.None
			label.Size = UDim2.new(0.42, 0, 1, 0)
			label.Position = UDim2.fromOffset(12, 0)
			label.TextYAlignment = Enum.TextYAlignment.Center
			local stars = C.stars(row, Theme.RARITY_STARS[rarity], glow, 12)
			stars.AnchorPoint = Vector2.new(0, 0.5)
			stars.Position = UDim2.new(0.42, 0, 0.5, 0)
			local value = C.text({
				text = ("%g %%"):format(rate),
				font = font.uiBold,
				size = 15,
				color = color.ink,
				align = Enum.TextXAlignment.Right,
				parent = row,
			})
			value.AutomaticSize = Enum.AutomaticSize.None
			value.AnchorPoint = Vector2.new(1, 0)
			value.Size = UDim2.new(0.2, -12, 1, 0)
			value.Position = UDim2.fromScale(1, 0)
			value.TextYAlignment = Enum.TextYAlignment.Center
		end
	end
end

-- Image plein écran d'un pack (illustration téléversée, sinon dégradé de l'accent).
local function buildArt(parent: Instance, pack: RecruitPacks.Pack)
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundColor3 = color.night
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.ZIndex = 0
	holder.Parent = parent
	local id = UIImages.get(pack.image)
	if id then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Crop
		img.Image = id
		img.Parent = holder
	else
		local glow = Instance.new("Frame")
		glow.Size = UDim2.fromScale(1, 1)
		glow.BackgroundColor3 = Theme.Accent[pack.accent] or color.gold
		glow.BackgroundTransparency = 0.8
		glow.BorderSizePixel = 0
		glow.Parent = holder
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
		gradient.Parent = glow
	end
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

	local artHolder = Instance.new("Frame")
	artHolder.Size = UDim2.fromScale(1, 1)
	artHolder.BackgroundTransparency = 1
	artHolder.ZIndex = 0
	artHolder.Parent = gui
	C.veil(gui, "left", 1)
	C.veil(gui, "bottom", 1)
	C.veil(gui, "top", 1)
	C.veil(gui, "full", 0.35)

	-- Onglets des packs (haut gauche).
	local tabs = Instance.new("Frame")
	tabs.BackgroundTransparency = 1
	tabs.Position = UDim2.fromOffset(72, 20)
	tabs.Size = UDim2.new(1, -320, 0, 56)
	tabs.ZIndex = 5
	tabs.Parent = gui
	local tabList = C.list(tabs, 10, true)
	tabList.HorizontalAlignment = Enum.HorizontalAlignment.Left

	-- Fermer + monnaie (haut droite).
	local close = C.closeButton(gui, true)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -24, 0, 20)
	close.ZIndex = 12
	local wallet = C.currency(gui, "★", 0)
	wallet.frame.AnchorPoint = Vector2.new(1, 0)
	wallet.frame.Position = UDim2.new(1, -80, 0, 24)
	wallet.frame.ZIndex = 12

	-- Colonne d'information (gauche).
	local info = Instance.new("Frame")
	info.BackgroundTransparency = 1
	info.AnchorPoint = Vector2.new(0, 0.5)
	info.Position = UDim2.new(0, 72, 0.55, 0)
	info.Size = UDim2.new(0, 460, 0, 0)
	info.AutomaticSize = Enum.AutomaticSize.Y
	info.ZIndex = 6
	info.Parent = gui

	-- Recrue vedette (droite).
	local featured = Instance.new("Frame")
	featured.BackgroundTransparency = 1
	featured.AnchorPoint = Vector2.new(1, 0.5)
	featured.Position = UDim2.new(1, -64, 0.5, -20)
	featured.Size = UDim2.fromOffset(460, 600)
	featured.ZIndex = 5
	featured.Parent = gui

	-- Boutons ×1 / ×5 (bas droite).
	local actions = Instance.new("Frame")
	actions.BackgroundTransparency = 1
	actions.AnchorPoint = Vector2.new(1, 1)
	actions.Position = UDim2.new(1, -64, 1, -48)
	actions.Size = UDim2.new(0, 0, 0, 0)
	actions.AutomaticSize = Enum.AutomaticSize.XY
	actions.ZIndex = 10
	actions.Parent = gui
	local actionList = C.list(actions, 14, true)
	actionList.HorizontalAlignment = Enum.HorizontalAlignment.Right
	actionList.VerticalAlignment = Enum.VerticalAlignment.Bottom
	local one = C.creamButton(actions, "Recruter", 1, Vector2.new(250, 68))
	local five = C.creamButton(actions, "Recruter", 2, Vector2.new(250, 68))
	local robuxHolder = Instance.new("Frame")
	robuxHolder.BackgroundTransparency = 1
	robuxHolder.Size = UDim2.fromOffset(150, 52)
	robuxHolder.LayoutOrder = 3
	robuxHolder.Parent = actions
	local robuxButton = C.secondaryButton(robuxHolder, "Robux", 1)

	local detailsHolder = Instance.new("Frame")
	detailsHolder.BackgroundTransparency = 1
	detailsHolder.AnchorPoint = Vector2.new(0, 1)
	detailsHolder.Position = UDim2.new(0, 72, 1, -48)
	detailsHolder.Size = UDim2.fromOffset(300, 52)
	detailsHolder.ZIndex = 10
	detailsHolder.Parent = gui
	local details = C.secondaryButton(detailsHolder, "Détails — taux affichés", 1)

	-- État.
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

	-- Onglets (construits une fois).
	type Tab = { button: TextButton, stroke: UIStroke, id: string, locked: boolean }
	local tabWidgets: { Tab } = {}
	for _, pack in RecruitPacks.LIST do
		local locked = pack.soon == true
		local button = Instance.new("TextButton")
		button.Name = "Tab_" .. pack.id
		button.AutoButtonColor = false
		button.BorderSizePixel = 0
		button.BackgroundColor3 = color.night
		button.BackgroundTransparency = 0.35
		button.Size = UDim2.fromOffset(128, 56)
		button.Text = ""
		button.ClipsDescendants = true
		button.Parent = tabs
		C.corner(button, Theme.CORNER_SMALL)
		local stroke = C.stroke(button, color.gold, 1.3)
		stroke.Transparency = 0.6

		local image = Instance.new("ImageLabel")
		image.Size = UDim2.fromScale(1, 1)
		image.BackgroundColor3 = Theme.Accent[pack.accent] or color.night
		image.BackgroundTransparency = 0.8
		image.BorderSizePixel = 0
		image.ScaleType = Enum.ScaleType.Crop
		image.ZIndex = 1
		image.Parent = button
		local imageId = UIImages.get(pack.image)
		if imageId then
			image.Image = imageId
			image.BackgroundTransparency = 0.2
		end
		local veil = Instance.new("Frame")
		veil.Size = UDim2.fromScale(1, 1)
		veil.BackgroundColor3 = color.night
		veil.BackgroundTransparency = 0.35
		veil.BorderSizePixel = 0
		veil.ZIndex = 2
		veil.Parent = button
		local label = Instance.new("TextLabel")
		label.AnchorPoint = Vector2.new(0, 1)
		label.Position = UDim2.fromScale(0, 1)
		label.Size = UDim2.new(1, 0, 0, 20)
		label.BackgroundTransparency = 1
		label.FontFace = font.uiBold
		label.TextSize = 12
		label.TextColor3 = color.text
		label.Text = if locked then "Bientôt" else pack.tab
		label.TextStrokeTransparency = 0.6
		label.ZIndex = 3
		label.Parent = button

		table.insert(tabWidgets, { button = button, stroke = stroke, id = pack.id, locked = locked })
	end

	-- Rendu (déclaré avant les gestionnaires qui l'appellent).
	local render: () -> ()

	local function openDetails(pack: RecruitPacks.Pack)
		if openParchment then
			openParchment.dismiss()
			openParchment = nil
		end
		local parchment = C.parchment(gui, "Taux de recrutement", pack.title .. " " .. pack.subtitle, 760)
		openParchment = parchment
		parchment.gui.Destroying:Once(function()
			if openParchment == parchment then
				openParchment = nil
			end
		end)
		local body = parchment.body
		C.text({
			text = "Taux par tirage — affichés avant tout achat.",
			font = font.body,
			size = 15,
			color = color.muted,
			order = 4,
			parent = body,
		})
		ratesTable(body, pack, 5)
		C.text({
			text = ("Garantie : %s au %de tirage sans %s."):format(
				Theme.RARITY_NAME[pack.pity.minRarity],
				pack.pity.threshold,
				Theme.RARITY_NAME[pack.pity.minRarity]
			),
			font = font.body,
			size = 14,
			color = color.muted,
			order = 6,
			parent = body,
		})
		C.text({
			text = ("Tirage ×%d : au moins une recrue %s."):format(
				RecruitPacks.MULTI_COUNT,
				Theme.RARITY_NAME[pack.multiGuarantee]
			),
			font = font.body,
			size = 14,
			color = color.muted,
			order = 7,
			parent = body,
		})
		C.text({
			text = "Un tirage payant aléatoire peut être indisponible selon la région et l'âge du joueur.",
			font = font.body,
			size = 13,
			color = color.muted,
			order = 8,
			parent = body,
		})
	end

	local function buildFeatured(pack: RecruitPacks.Pack)
		clearChildren(featured)
		local glowColor = Theme.rarityGlow(pack.featured)
		local halo = Instance.new("Frame")
		halo.AnchorPoint = Vector2.new(0.5, 0.5)
		halo.Position = UDim2.fromScale(0.5, 0.45)
		halo.Size = UDim2.fromOffset(380, 380)
		halo.BackgroundColor3 = glowColor
		halo.BackgroundTransparency = 0.85
		halo.BorderSizePixel = 0
		halo.Parent = featured
		C.corner(halo, 190)
		local featuredId = UIImages.get("featured_recruit")
		if featuredId then
			local img = Instance.new("ImageLabel")
			img.AnchorPoint = Vector2.new(0.5, 0.5)
			img.Position = UDim2.fromScale(0.5, 0.45)
			img.Size = UDim2.fromOffset(420, 560)
			img.BackgroundTransparency = 1
			img.ScaleType = Enum.ScaleType.Fit
			img.Image = featuredId
			img.Parent = featured
		else
			local stars = C.stars(featured, Theme.RARITY_STARS[pack.featured], glowColor, 44)
			stars.AnchorPoint = Vector2.new(0.5, 0.5)
			stars.Position = UDim2.fromScale(0.5, 0.45)
		end
		local caption = C.text({
			text = "RECRUE VEDETTE",
			font = font.uiBold,
			size = 13,
			color = color.gold,
			align = Enum.TextXAlignment.Center,
			parent = featured,
		})
		caption.AnchorPoint = Vector2.new(0.5, 1)
		caption.Position = UDim2.fromScale(0.5, 1)
		caption.Size = UDim2.new(1, 0, 0, 0)
	end

	local function updateButtons(pack: RecruitPacks.Pack)
		local unlocked = packUnlocked(profile, pack)
		local open = not pack.soon and unlocked and not busy
		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		local singleShort = balance < pack.cost.single
		local multiShort = balance < pack.cost.multi
		local verb = if pack.soon then "Bientôt" elseif not unlocked then "Verrouillé" else "Recruter"

		one.setAction(verb)
		one.setCost(("★ %s"):format(thousands(pack.cost.single)), singleShort)
		one.setEnabled(open and not singleShort)

		five.setAction(
			if verb == "Recruter" then ("Recruter ×%d"):format(RecruitPacks.MULTI_COUNT) else verb
		)
		five.setCost(("★ %s"):format(thousands(pack.cost.multi)), multiShort)
		five.setEnabled(open and not multiShort)
	end

	render = function()
		local pack = selectedPack()
		for _, tab in tabWidgets do
			local active = tab.id == pack.id
			tab.stroke.Transparency = if active then 0 else 0.6
			tab.stroke.Thickness = if active then 2 else 1.3
			tab.button.BackgroundTransparency = if active then 0.2 else 0.45
		end

		clearChildren(artHolder)
		buildArt(artHolder, pack)
		buildFeatured(pack)

		clearChildren(info)
		C.list(info, 8)
		local accent = Theme.Accent[pack.accent] or color.gold
		C.tag(info, pack.tag, 1)
		local title = C.text({
			text = pack.title,
			font = font.title,
			size = Theme.Size.title,
			color = color.text,
			order = 2,
			parent = info,
		})
		title.TextWrapped = true
		local subtitle = C.text({
			text = pack.subtitle,
			font = font.subtitle,
			size = Theme.Size.subtitle,
			color = accent,
			order = 3,
			parent = info,
		})
		subtitle.TextWrapped = true
		C.ornament(info, 4, color.gold, UDim.new(1, -8))
		C.text({
			text = pack.highlight,
			font = font.uiBold,
			size = 16,
			color = color.gold,
			order = 5,
			parent = info,
		})
		local nextOrder = 6
		for _, rarity in pack.showcase do
			local row = Instance.new("Frame")
			row.BackgroundTransparency = 1
			row.Size = UDim2.new(1, 0, 0, 24)
			row.LayoutOrder = nextOrder
			row.Parent = info
			nextOrder += 1
			local glow = Theme.rarityGlow(rarity)
			local name = C.text({
				text = Theme.RARITY_NAME[rarity],
				font = font.ui,
				size = 15,
				color = glow,
				parent = row,
			})
			name.AutomaticSize = Enum.AutomaticSize.None
			name.Size = UDim2.new(0.5, 0, 1, 0)
			name.TextYAlignment = Enum.TextYAlignment.Center
			local stars = C.stars(row, Theme.RARITY_STARS[rarity], glow, 16)
			stars.AnchorPoint = Vector2.new(0, 0.5)
			stars.Position = UDim2.new(0.5, 0, 0.5, 0)
		end
		local desc = C.text({
			text = pack.description,
			font = font.body,
			size = Theme.Size.body,
			color = color.dim,
			order = nextOrder,
			parent = info,
		})
		desc.TextWrapped = true
		nextOrder += 1

		if pack.soon then
			C.text({
				text = "Bientôt disponible.",
				font = font.body,
				size = 14,
				color = color.ember,
				order = nextOrder,
				parent = info,
			})
		elseif not packUnlocked(profile, pack) then
			local lifetime = if profile and type(profile.notorietyLifetime) == "number"
				then profile.notorietyLifetime
				else 0
			local current = Notoriety.getTier(lifetime)
			local needed = pack.requiredTier or ""
			C.text({
				text = ("Verrouillé — palier %s requis (actuel : %s)."):format(
					Theme.TIER_LABEL[needed] or needed,
					Theme.TIER_LABEL[current.id] or current.displayName
				),
				font = font.body,
				size = 14,
				color = color.ember,
				order = nextOrder,
				parent = info,
			})
		end

		if pack.robuxPrice and robuxAvailable(pack) then
			C.text({
				text = ("Aussi en Robux : %d R$ (×1) · %d R$ (×%d)"):format(
					pack.robuxPrice.single,
					pack.robuxPrice.multi,
					RecruitPacks.MULTI_COUNT
				),
				font = font.body,
				size = 13,
				color = color.muted,
				order = nextOrder + 1,
				parent = info,
			})
		end

		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		wallet.set(("★ %s"):format(thousands(balance)))
		updateButtons(pack)

		-- Achat Robux (si les produits existent sur le Creator Hub).
		local canRobux = pack.robuxPrice ~= nil
			and robuxAvailable(pack)
			and not pack.soon
			and packUnlocked(profile, pack)
		robuxHolder.Visible = canRobux
		robuxButton.Visible = canRobux
		robuxButton.Active = canRobux and not busy
		if canRobux and pack.robuxPrice then
			robuxButton.Text = ("Robux · %d R$"):format(pack.robuxPrice.single)
		end
	end

	-- Gestionnaires.
	for _, tab in tabWidgets do
		tab.button.Activated:Connect(function()
			if not tab.locked and not busy then
				selectedId = tab.id
				render()
			end
		end)
	end
	one.button.Activated:Connect(function()
		if busy or not one.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, 1)
		end
	end)
	five.button.Activated:Connect(function()
		if busy or not five.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, RecruitPacks.MULTI_COUNT)
		end
	end)
	details.Activated:Connect(function()
		openDetails(selectedPack())
	end)
	robuxButton.Activated:Connect(function()
		if busy or not robuxButton.Active then
			return
		end
		for _, callback in robuxCallbacks do
			callback(selectedPack().id, 1)
		end
	end)

	local screen: Screen = {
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
			render()
			gui.Enabled = true
			C.popIn(info)
			C.popIn(featured)
		end,
		close = function()
			if not gui.Enabled then
				return
			end
			gui.Enabled = false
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
		oneButton = one.button,
		fiveButton = five.button,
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

	close.Activated:Connect(function()
		screen.close()
	end)

	return screen
end

return RecruitMenu
