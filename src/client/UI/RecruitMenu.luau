--!strict
-- Écran « Recrutement » — HUD v2 (assets/blender/PROMPT_UI_Gestion_v3.md § 9.1, aperçu ui/renders/HUD_v2_Recrutement.png).
-- Toutes les cotes sont dans le repère 1920 × 1080 de Desktop : un calque 1920 × 1080 est réduit à l'écran (UIScale,
-- zone sous la barre Roblox), le fond du pack couvre tout l'écran. Chaque texte occupe exactement sa zone et ne
-- déborde jamais (taille max puis réduction via C.fit, troncature).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local HudV2 = require(script.Parent.HudV2)

local color = Theme.Color
local font = Theme.Font

local INK, DIM = HudV2.INK, HudV2.DIM
local DISCOUNT = Color3.fromHex("E8333A")
local TAB_STEP, TAB_X, TAB_END = 176, 800, 1540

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

local TAB_SHORT: { [string]: string } = {
	tilleuls = "TILLEULS",
	elite = "ÉLITE",
	tournoi = "GRAND STADE",
	cible = "CIBLÉ",
}

-- Majuscules avec accents (string.upper ne traite que l'ASCII).
local function upper(text: string): string
	local mapped = text:gsub("é", "É")
		:gsub("è", "È")
		:gsub("ê", "Ê")
		:gsub("à", "À")
		:gsub("ç", "Ç")
		:gsub("ô", "Ô")
		:gsub("î", "Î")
	return string.upper(mapped)
end

local thousands = HudV2.thousands

local function rateText(rate: number): string
	local text = ("%g"):format(rate)
	return (text:gsub("%.", ",")) .. " %"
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
	return tierRank(Notoriety.getTier(lifetime).id) >= tierRank(pack.requiredTier)
end

local function durationText(pack: RecruitPacks.Pack): string
	if not pack.endsAt then
		return "TOUJOURS DISPONIBLE"
	end
	local left = math.max(0, pack.endsAt - os.time())
	local days, hours = left // 86400, (left % 86400) // 3600
	if days > 0 then
		return ("SE TERMINE DANS %d J %d H"):format(days, hours)
	end
	return ("SE TERMINE DANS %d H %d MIN"):format(hours, (left % 3600) // 60)
end

local image, zone = HudV2.image, HudV2.zone

local function clearChildren(instance: Instance)
	for _, child in instance:GetChildren() do
		child:Destroy()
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

	-- Fond plein écran : image du pack (Crop) + voile.
	local cover = Instance.new("ImageLabel")
	cover.Name = "Cover"
	cover.BackgroundColor3 = color.abyss
	cover.BorderSizePixel = 0
	cover.Size = UDim2.fromScale(1, 1)
	cover.ScaleType = Enum.ScaleType.Crop
	cover.ZIndex = 1
	cover.Parent = gui
	local veil = Instance.new("Frame")
	veil.Name = "Veil"
	veil.BackgroundColor3 = Color3.fromHex("0A1024")
	veil.BackgroundTransparency = 0.42
	veil.BorderSizePixel = 0
	veil.Size = UDim2.fromScale(1, 1)
	veil.ZIndex = 2
	veil.Parent = gui

	local canvas = HudV2.canvas(gui)

	-- ─── Fixe : voile gauche, en-tête ───────────────────────────────────────
	image(canvas, "ges_recruit_panel", 0, 124, 812, 802, 1, nil, Rect.new(40, 40, 512, 762))
	image(canvas, "ges_screen_header", 0, 0, 772, 102, 2)
	local headerAccent = image(canvas, "hub_club_accent", 0, 0, 112, 102, 3)
	zone(canvas, "RECRUTEMENT", 120, 16, 520, 40, 30, font.title, color.white)
	zone(canvas, "Choisis un pack", 122, 50, 520, 24, 16, font.body, DIM)

	-- Vignettes de pack : rangée défilante 800 → 1540.
	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "PackTabs"
	tabs.BackgroundTransparency = 1
	tabs.BorderSizePixel = 0
	tabs.Position = UDim2.fromOffset(TAB_X, 14)
	tabs.Size = UDim2.fromOffset(TAB_END - TAB_X, 78)
	tabs.ScrollingDirection = Enum.ScrollingDirection.X
	tabs.ScrollBarThickness = 0
	tabs.ZIndex = 4
	tabs.Parent = canvas

	-- Monnaies (Hub § 9.3) : plaque 196 × 63, icône 36 px centrée en (22, 25), montant (52, 12, 78, 40).
	local prestigeAmount = HudV2.currency(canvas, HudV2.CURRENCY_X[1], 21, "cur_prestige")
	local notorietyAmount = HudV2.currency(canvas, HudV2.CURRENCY_X[2], 21, "cur_notoriete")

	-- ─── Parties qui dépendent du pack (refaites à chaque rendu) ───────────
	local packLayer = Instance.new("Frame")
	packLayer.Name = "Pack"
	packLayer.BackgroundTransparency = 1
	packLayer.Size = UDim2.fromScale(1, 1)
	packLayer.ZIndex = 3
	packLayer.Parent = canvas

	local single = HudV2.bigButton(canvas, "match_btn_primaire", 1000, 940, "RECRUTER ×1")
	local multi = HudV2.bigButton(
		canvas,
		"match_btn_jaune",
		1452,
		940,
		("RECRUTER ×%d"):format(RecruitPacks.MULTI_COUNT)
	)
	single.frame.Name = "BtnOne"
	multi.frame.Name = "BtnFive"
	local discount =
		image(canvas, "ges_tag_white", 1700, 922, 202, 42, 10, DISCOUNT, Rect.new(14, 0, 188, 42))
	zone(discount, "-10%", 16, 6, 170, 30, 16, font.title, color.white, Enum.TextXAlignment.Center, 11)

	-- Note Robux (cliquable : achat Robux du pack).
	local robuxNote = zone(canvas, "", 1004, 906, 600, 26, 18, font.body, DIM, nil, 6)
	local robuxHit = Instance.new("TextButton")
	robuxHit.Text = ""
	robuxHit.AutoButtonColor = false
	robuxHit.BackgroundTransparency = 1
	robuxHit.Position = UDim2.fromOffset(1004, 900)
	robuxHit.Size = UDim2.fromOffset(600, 38)
	robuxHit.ZIndex = 7
	robuxHit.Parent = canvas

	-- RETOUR (§ 8.1) : 228 × 57 ; pastille de touche seulement à la manette.
	local back = image(canvas, "ges_btn_retour_normal", 60, 990, 228, 57, 6, nil, Rect.new(60, 0, 210, 69))
	back.Name = "Back"
	-- Pastille blanche de l'image : « B » à la manette, flèche retour sinon.
	local showChip = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled
	zone(
		back,
		if showChip then "B" else "←",
		24,
		15,
		30,
		30,
		18,
		font.title,
		INK,
		Enum.TextXAlignment.Center,
		8
	)
	zone(back, "RETOUR", 64, 10, 150, 38, 18, font.title, color.white, nil, 7)
	local backHit = Instance.new("TextButton")
	backHit.Name = "Hit"
	backHit.Text = ""
	backHit.AutoButtonColor = false
	backHit.BackgroundTransparency = 1
	backHit.Size = UDim2.fromScale(1, 1)
	backHit.ZIndex = 8
	backHit.Parent = back
	backHit.MouseEnter:Connect(function()
		back.Image = UIImages.get("ges_btn_retour_survol") or back.Image
	end)
	backHit.MouseLeave:Connect(function()
		back.Image = UIImages.get("ges_btn_retour_normal") or back.Image
	end)

	-- ─── État ──────────────────────────────────────────────────────────────
	local profile: any = nil
	local selectedId: string = RecruitPacks.LIST[1].id
	local busy = false
	local pullCallbacks: { (packId: string, count: number) -> () } = {}
	local robuxCallbacks: { (packId: string, count: number) -> () } = {}
	local closedCallbacks: { () -> () } = {}

	local function selectedPack(): RecruitPacks.Pack
		return RecruitPacks.BY_ID[selectedId] or RecruitPacks.LIST[1]
	end

	local render: () -> ()

	local function renderTabs(pack: RecruitPacks.Pack)
		clearChildren(tabs)
		for i, entry in RecruitPacks.LIST do
			local active = entry.id == pack.id
			local locked = entry.soon == true
			local holder = Instance.new("Frame")
			holder.Name = "Tab_" .. entry.id
			holder.BackgroundTransparency = 1
			holder.Position = UDim2.fromOffset((i - 1) * TAB_STEP, 0)
			holder.Size = UDim2.fromOffset(184, 78)
			holder.ZIndex = 4
			holder.Parent = tabs
			-- Image du pack sous le cadre.
			local art = image(holder, entry.image, 14, 6, 150, 52, 4)
			art.ScaleType = Enum.ScaleType.Crop
			art.ImageTransparency = if locked then 0.6 else 0
			local frame = image(
				holder,
				if active then "ges_pack_tab_actif" else "ges_pack_tab_normal",
				0,
				0,
				184,
				78,
				5
			)
			zone(
				holder,
				upper(if locked then "Bientôt" else TAB_SHORT[entry.id] or entry.tab),
				16,
				44,
				152,
				26,
				13,
				font.title,
				if active then color.white else DIM,
				Enum.TextXAlignment.Center,
				6
			)
			local hit = Instance.new("TextButton")
			hit.Name = "Hit"
			hit.Text = ""
			hit.AutoButtonColor = false
			hit.BackgroundTransparency = 1
			hit.Size = UDim2.fromScale(1, 1)
			hit.ZIndex = 7
			hit.Parent = holder
			hit.MouseEnter:Connect(function()
				if not active then
					frame.Image = UIImages.get("ges_pack_tab_survol") or frame.Image
				end
			end)
			hit.MouseLeave:Connect(function()
				if not active then
					frame.Image = UIImages.get("ges_pack_tab_normal") or frame.Image
				end
			end)
			hit.Activated:Connect(function()
				if locked or busy or active then
					return
				end
				selectedId = entry.id
				render()
			end)
		end
		tabs.CanvasSize = UDim2.fromOffset(#RecruitPacks.LIST * TAB_STEP + 8, 0)
	end

	local function renderPack(pack: RecruitPacks.Pack)
		clearChildren(packLayer)
		local accent = Theme.Accent[pack.accent] or color.cyan
		cover.Image = UIImages.get(pack.banner) or UIImages.get("pack_bg_" .. pack.id) or ""
		headerAccent.ImageColor3 = accent

		-- Étiquette, titre, ruban.
		local tag = image(packLayer, "ges_tag_white", 60, 170, 202, 42, 4, accent, Rect.new(14, 0, 188, 42))
		zone(tag, upper(pack.tag), 16, 6, 170, 30, 14, font.title, color.white, Enum.TextXAlignment.Center, 5)
		zone(packLayer, upper(pack.title), 60, 226, 700, 70, 60, font.title, color.white, nil, 4)
		local ribbon =
			image(packLayer, "ges_ribbon_title", 54, 304, 482, 66, 4, accent, Rect.new(30, 0, 452, 66))
		zone(ribbon, pack.subtitle, 34, 10, 410, 44, 27, font.title, color.white, nil, 5)

		-- Taux ×6 (toujours affichés avant achat).
		for i, rarity in Rarities.ORDER do
			local row = image(
				packLayer,
				"ges_rate_row",
				60,
				400 + (i - 1) * 58,
				412,
				54,
				4,
				Theme.rarityInk(rarity),
				Rect.new(30, 0, 382, 54)
			)
			row.Name = "Rate_" .. rarity
			for k = 0, (Theme.RARITY_STARS[rarity] or 1) - 1 do
				image(row, "ges_star_on", 24 + k * 22, 12, 32, 32, 5)
			end
			zone(row, upper(Theme.RARITY_NAME[rarity]), 176, 12, 120, 32, 18, font.title, color.white, nil, 6)
			zone(
				row,
				rateText(pack.rates[rarity] or 0),
				296,
				10,
				96,
				36,
				24,
				font.title,
				color.white,
				Enum.TextXAlignment.Right,
				6
			)
		end

		-- Durée.
		local timer = image(packLayer, "ges_timer_chip", 60, 772, 240, 45, 4, nil, Rect.new(36, 0, 220, 45))
		zone(timer, durationText(pack), 36, 8, 196, 30, 15, font.title, color.white, nil, 5)

		-- Garantie : compteur du pack (profil.packPity, tenu par le serveur).
		local counter = if profile and type(profile.packPity) == "table"
			then tonumber(profile.packPity[pack.id]) or 0
			else 0
		local threshold = math.max(1, pack.pity.threshold)
		local remaining = math.max(1, threshold - counter)
		zone(
			packLayer,
			("%s+ GARANTI DANS %d RECRUTEMENT%s"):format(
				upper(Theme.RARITY_NAME[pack.pity.minRarity]),
				remaining,
				if remaining > 1 then "S" else ""
			),
			60,
			846,
			700,
			28,
			18,
			font.body,
			color.white,
			nil,
			4
		)
		local filled = math.clamp(math.floor(counter / threshold * 20), 0, 20)
		for i = 0, 19 do
			image(
				packLayer,
				if i < filled then "ges_pity_segment_on" else "ges_pity_segment_off",
				60 + i * 30,
				884,
				38,
				24,
				4
			)
		end

		-- Recrue vedette.
		local featured = image(packLayer, "featured_recruit", 1080, 150, 560, 720, 4)
		featured.ScaleType = Enum.ScaleType.Fit
		local plate =
			image(packLayer, "ges_featured_ribbon", 1220, 820, 272, 64, 5, nil, Rect.new(24, 0, 248, 64))
		zone(plate, "RECRUE VEDETTE", 24, 10, 224, 38, 20, font.title, INK, Enum.TextXAlignment.Center, 6)

		-- Monnaies.
		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		local prestige = if profile and type(profile.prestige) == "number" then profile.prestige else 0
		notorietyAmount.Text = thousands(balance)
		prestigeAmount.Text = thousands(prestige)
	end

	local function updateButtons(pack: RecruitPacks.Pack)
		local unlocked = packUnlocked(profile, pack)
		local open = not pack.soon and unlocked and not busy
		local balance = if profile and type(profile.notoriety) == "number" then profile.notoriety else 0
		local blocked = if pack.soon then "Bientôt" elseif not unlocked then "Verrouillé" else nil
		single.setAction(upper(blocked or "Recruter ×1"))
		single.setCost(if blocked then nil else thousands(pack.cost.single))
		single.setEnabled(open and balance >= pack.cost.single)
		multi.setAction(upper(blocked or ("Recruter ×%d"):format(RecruitPacks.MULTI_COUNT)))
		multi.setCost(if blocked then nil else thousands(pack.cost.multi))
		multi.setEnabled(open and balance >= pack.cost.multi)
		discount.Visible = blocked == nil
		robuxNote.Text = if pack.robuxPrice
			then ("AUSSI EN ROBUX  ×1 %d R$ · ×5 %d R$"):format(
				pack.robuxPrice.single,
				pack.robuxPrice.multi
			)
			else ""
	end

	render = function()
		local pack = selectedPack()
		renderPack(pack)
		renderTabs(pack)
		updateButtons(pack)
	end

	local screen: Screen

	backHit.Activated:Connect(function()
		screen.close()
	end)
	robuxHit.Activated:Connect(function()
		if busy or robuxNote.Text == "" then
			return
		end
		for _, callback in robuxCallbacks do
			callback(selectedPack().id, 1)
		end
	end)
	single.button.Activated:Connect(function()
		if busy or not single.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, 1)
		end
	end)
	multi.button.Activated:Connect(function()
		if busy or not multi.button.Active then
			return
		end
		for _, callback in pullCallbacks do
			callback(selectedPack().id, RecruitPacks.MULTI_COUNT)
		end
	end)

	screen = {
		open = function(newProfile)
			profile = newProfile
			busy = false
			if not packUnlocked(profile, selectedPack()) or selectedPack().soon then
				for _, pack in RecruitPacks.LIST do
					if not pack.soon and packUnlocked(profile, pack) then
						selectedId = pack.id
						break
					end
				end
			end
			gui.Enabled = true
			render()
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
		oneButton = single.button,
		fiveButton = multi.button,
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

	return screen
end

return RecruitMenu
