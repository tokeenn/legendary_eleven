--!strict
-- Révélation d'un tirage de recrutement — HUD v2 (assets/blender/PROMPT_UI_Gestion_v3.md § 9.2–9.3,
-- aperçus ui/renders/HUD_v2_Revelation_x1.png et HUD_v2_Recap_x5.png ; cotes en 1920 × 1080, via HudV2).
-- Renvoie true si le joueur a demandé « RECRUTER ×5 » depuis le récapitulatif (l'appelant relance le tirage).
-- ×1 : cinématique 3D (RecruitCinematic) puis bandeau de la recrue, « touche pour continuer ».
-- ×5 : défilé (RecruitParade) puis récapitulatif des 5 cartes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local UIImages = require(Config:WaitForChild("UIImages"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))

local Theme = require(script.Parent.Theme)
local HudV2 = require(script.Parent.HudV2)

local color = Theme.Color
local font = Theme.Font
local image, zone = HudV2.image, HudV2.zone
local INK, DIM, GOLD = HudV2.INK, HudV2.DIM, HudV2.GOLD

export type Result = { playerId: string, rarity: Rarities.Rarity, isNew: boolean?, level: number? }
-- packId : fond et bouton « RECRUTER ×5 » du récapitulatif ; canAgain = false le grise (solde insuffisant).
export type Options = { packId: string?, canAgain: boolean?, profile: any? }
-- Cinématique 3D facultative : renvoie (passée, terminer).
export type Cinematic = (playerGui: PlayerGui, playerId: string) -> (boolean, () -> ())
-- Défilé ×5 facultatif : joue la séquence puis renvoie terminer().
export type Parade = (playerGui: PlayerGui, results: { Result }) -> () -> ()

local PackOpening = {}

local ROLE_CODE = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }
-- Teinte des pastilles de poste (slices.json, chip_position).
local ROLE_TINT = {
	GK = Color3.fromHex("F5B82E"),
	DF = Color3.fromHex("2F7BFF"),
	MF = Color3.fromHex("3FD6A8"),
	FW = Color3.fromHex("F0453A"),
}
local HIGH_RARITY = { Legendary = true, Mythic = true, Secret = true }

local function rank(rarity: Rarities.Rarity): number
	return table.find(Rarities.ORDER, rarity) :: number
end

local function upper(text: string): string
	local mapped = text:gsub("é", "É")
		:gsub("è", "È")
		:gsub("ê", "Ê")
		:gsub("à", "À")
		:gsub("ç", "Ç")
		:gsub("ô", "Ô")
	return string.upper(mapped)
end

local function tween(instance: Instance, seconds: number, goals: { [string]: any }, style: Enum.EasingStyle?)
	if Theme.reducedMotion then
		for key, value in goals do
			(instance :: any)[key] = value
		end
		return
	end
	TweenService
		:Create(
			instance,
			TweenInfo.new(seconds, style or Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			goals
		)
		:Play()
end

local function newBadge(parent: Instance, x: number, y: number, z: number): ImageLabel
	local badge = image(parent, "ges_new_badge", x, y, 142, 45, z)
	zone(badge, "NOUVEAU", 10, 6, 122, 32, 14, font.title, color.white, Enum.TextXAlignment.Center, z + 1)
	local scale = Instance.new("UIScale")
	scale.Parent = badge
	task.delay(0.35, function()
		tween(scale, 0.12, { Scale = 1.3 }, Enum.EasingStyle.Quad)
		task.wait(0.12)
		tween(scale, 0.25, { Scale = 1 })
	end)
	return badge
end

function PackOpening.play(
	playerGui: PlayerGui,
	results: { Result },
	cinematic: Cinematic?,
	parade: Parade?,
	opts: Options?
): boolean
	local options: Options = opts or {}
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return rank(a.rarity) < rank(b.rarity)
	end)
	local pack = if options.packId then RecruitPacks.BY_ID[options.packId] else nil

	local gui = Instance.new("ScreenGui")
	gui.Name = "PackOpening"
	-- Au-dessus de la cinématique (45) et du défilé (44) : le bandeau ne passe plus sous les bandes cinéma.
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.BorderSizePixel = 0
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = color.abyss
	backdrop.BackgroundTransparency = 0.08
	backdrop.Active = true
	backdrop.ZIndex = 1
	backdrop.Parent = gui
	local canvas = HudV2.canvas(gui, 3)

	-- ─── § 9.2 Bandeau de la recrue (×1) ────────────────────────────────────
	local function announce(result: Result)
		local def = PlayerCatalog.get(result.playerId)
		if not def then
			return
		end
		local ink = Theme.rarityInk(def.rarity)
		local holder = Instance.new("Frame")
		holder.Name = "Announce"
		holder.BackgroundTransparency = 1
		holder.AnchorPoint = Vector2.new(0.5, 1)
		holder.Position = UDim2.new(0.5, 120, 1, -45)
		holder.Size = UDim2.fromOffset(1140, 285)
		holder.ZIndex = 10
		holder.Parent = canvas
		local fade = Instance.new("CanvasGroup")
		fade.Name = "Fade"
		fade.BackgroundTransparency = 1
		fade.Size = UDim2.fromScale(1, 1)
		fade.GroupTransparency = 1
		fade.ZIndex = 10
		fade.Parent = holder

		image(fade, "ges_reveal_banner", 0, 0, 1140, 285, 11, nil, Rect.new(240, 40, 1020, 245))
		local accent = image(fade, "ges_reveal_accent", 0, 0, 198, 285, 12, ink)
		local level = image(fade, "ges_reveal_level", 54, 60, 102, 102, 13)
		zone(
			level,
			tostring(result.level or 1),
			6,
			20,
			90,
			44,
			36,
			font.title,
			color.white,
			Enum.TextXAlignment.Center,
			14
		)
		zone(level, "NIV.", 6, 64, 90, 20, 15, font.title, DIM, Enum.TextXAlignment.Center, 14)
		zone(fade, upper(def.displayName), 216, 30, 820, 66, 54, font.title, color.white, nil, 13)
		zone(
			fade,
			("%s · %s · %s"):format(
				Recruitment.ROLE_NAME[def.role] or def.role,
				upper(def.origin),
				upper(Theme.STYLE_LABEL[def.style] or "")
			),
			218,
			102,
			640,
			34,
			27,
			font.body,
			DIM,
			nil,
			13
		)
		zone(
			fade,
			upper(Theme.RARITY_NAME[def.rarity]),
			216,
			206,
			400,
			36,
			22,
			font.title,
			Theme.rarityGlow(def.rarity),
			nil,
			13
		)
		local filled = Theme.RARITY_STARS[def.rarity] or 1
		local stars: { ImageLabel } = {}
		for k = 0, 5 do
			local star = image(
				fade,
				if k < filled then "ges_star_on" else "ges_star_off",
				850 + k * 34,
				206,
				42,
				42,
				13,
				if k < filled then GOLD else nil
			)
			star.ImageTransparency = 1
			table.insert(stars, star)
		end
		if result.isNew then
			newBadge(holder, 920, -18, 20)
		end
		zone(
			canvas,
			"Touche pour continuer",
			660,
			1040,
			600,
			28,
			18,
			font.body,
			DIM,
			Enum.TextXAlignment.Center,
			10
		).Name =
			"Hint"

		-- Sensation : glisse +120 → 0 et fondu (220 ms, Back Out) ; éclat sur Légendaire+ ; étoiles une à une.
		tween(holder, 0.22, { Position = UDim2.new(0.5, 0, 1, -45) })
		tween(fade, 0.22, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
		if HIGH_RARITY[def.rarity] then
			local flash = image(accent, "hub_fx_click_flash", -60, -40, 318, 365, 13, ink)
			flash.ImageTransparency = 0.1
			tween(flash, 0.6, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
		end
		task.spawn(function()
			task.wait(0.22)
			for _, star in stars do
				local scale = Instance.new("UIScale")
				scale.Scale = 1.4
				scale.Parent = star
				star.ImageTransparency = 0
				tween(scale, 0.18, { Scale = 1 })
				task.wait(if Theme.reducedMotion then 0 else 0.06)
			end
		end)

		-- « Touche pour continuer » : tout l'écran est cliquable (après un court délai anti double-clic).
		local tap = HudV2.hit(canvas, 30)
		tap.Name = "Continue"
		tap.Size = UDim2.fromOffset(HudV2.REF_W, HudV2.REF_H)
		local done = false
		task.delay(0.4, function()
			tap.Activated:Connect(function()
				done = true
			end)
		end)
		while not done do
			task.wait()
		end
		tap:Destroy()
		holder:Destroy()
		local hint = canvas:FindFirstChild("Hint")
		if hint then
			hint:Destroy()
		end
	end

	local again = false
	-- ×5 : le défilé au stade, puis le récapitulatif.
	local paraded = false
	if parade and #sorted > 1 then
		gui.Enabled = false
		local ok, finishParade = pcall(parade, playerGui, sorted)
		gui.Enabled = true
		if ok and finishParade then
			paraded = true
			finishParade()
		elseif not ok then
			warn("[PackOpening] défilé :", finishParade)
		end
	end

	-- Sinon : cinématique 3D pour la meilleure recrue, puis bandeau (repli si la 3D échoue).
	if not paraded then
		for index, result in sorted do
			if PlayerCatalog.get(result.playerId) then
				local finishCinematic: (() -> ())? = nil
				if cinematic and index == #sorted then
					gui.Enabled = false
					local ok, _, finish = pcall(cinematic, playerGui, result.playerId)
					gui.Enabled = true
					if ok and finish then
						finishCinematic = finish
						backdrop.BackgroundTransparency = 1
					end
				end
				announce(result)
				if finishCinematic then
					finishCinematic()
					backdrop.BackgroundTransparency = 0.08
				end
			end
		end
	end

	-- ─── § 9.3 Récapitulatif ×5 ─────────────────────────────────────────────
	if #sorted > 1 then
		local accentColor = if pack then Theme.Accent[pack.accent] or color.cyan else color.cyan
		backdrop.BackgroundTransparency = 1
		local cover = Instance.new("ImageLabel")
		cover.Name = "Cover"
		cover.BackgroundColor3 = color.abyss
		cover.BorderSizePixel = 0
		cover.Size = UDim2.fromScale(1, 1)
		cover.ScaleType = Enum.ScaleType.Crop
		cover.Image = if pack then UIImages.get(pack.banner) or UIImages.get(pack.image) or "" else ""
		cover.ZIndex = 1
		cover.Parent = gui
		local veil = Instance.new("Frame")
		veil.Name = "Veil"
		veil.BorderSizePixel = 0
		veil.Size = UDim2.fromScale(1, 1)
		veil.BackgroundColor3 = Color3.fromHex("0A1024")
		veil.BackgroundTransparency = 0.45
		veil.ZIndex = 2
		veil.Parent = gui

		-- En-tête et monnaies (comme § 9.1).
		image(canvas, "ges_screen_header", 0, 0, 772, 102, 2)
		image(canvas, "hub_club_accent", 0, 0, 112, 102, 3, accentColor)
		zone(canvas, "RÉCAPITULATIF", 120, 16, 520, 40, 30, font.title, color.white)
		zone(
			canvas,
			("%d recrues · %s"):format(#sorted, if pack then pack.title else "Recrutement"),
			122,
			50,
			520,
			24,
			16,
			font.body,
			DIM
		)
		local profile = options.profile
		local prestige = if type(profile) == "table" and type(profile.prestige) == "number"
			then profile.prestige
			else 0
		local notoriety = if type(profile) == "table" and type(profile.notoriety) == "number"
			then profile.notoriety
			else 0
		HudV2.currency(canvas, HudV2.CURRENCY_X[1], 21, "cur_prestige").Text = HudV2.thousands(prestige)
		HudV2.currency(canvas, HudV2.CURRENCY_X[2], 21, "cur_notoriete").Text = HudV2.thousands(notoriety)

		-- Cartes ×5 : 342 × 474 à (153 + i × 318, 250), triées par rareté croissante.
		local featuredId = UIImages.get("featured_recruit")
		for i, result in sorted do
			local def = PlayerCatalog.get(result.playerId)
			if not def then
				continue
			end
			local slot = Instance.new("Frame")
			slot.Name = "Card" .. i
			slot.BackgroundTransparency = 1
			slot.Position = UDim2.fromOffset(153 + (i - 1) * 318, 250)
			slot.Size = UDim2.fromOffset(342, 474)
			slot.ZIndex = 4
			slot.Parent = canvas
			local card = Instance.new("CanvasGroup")
			card.Name = "Content"
			card.BackgroundTransparency = 1
			card.Size = UDim2.fromScale(1, 1)
			card.GroupTransparency = 1
			card.Position = UDim2.fromOffset(0, -200)
			card.ZIndex = 4
			card.Parent = slot

			image(card, "ges_recruit_card", 0, 0, 342, 474, 4, Theme.rarityInk(def.rarity))
			if featuredId then
				local view = image(card, "featured_recruit", 50, 26, 220, 290, 5)
				view.ScaleType = Enum.ScaleType.Fit
			end
			local gem = image(card, "rarity_" .. string.lower(def.rarity), 22, 22, 48, 48, 6)
			gem.ScaleType = Enum.ScaleType.Fit
			local levelChip = image(card, "ges_chip_level", 250, 22, 60, 42, 6, color.orange)
			zone(
				levelChip,
				tostring(result.level or 1),
				6,
				6,
				48,
				30,
				18,
				font.title,
				INK,
				Enum.TextXAlignment.Center,
				7
			)
			local roleChip = image(card, "ges_chip_position", 36, 290, 66, 39, 6, ROLE_TINT[def.role])
			zone(
				roleChip,
				ROLE_CODE[def.role] or def.role,
				6,
				6,
				54,
				27,
				15,
				font.title,
				INK,
				Enum.TextXAlignment.Center,
				7
			)
			zone(card, upper(def.displayName), 40, 350, 250, 40, 27, font.title, color.white, nil, 6)
			for k = 0, (Theme.RARITY_STARS[def.rarity] or 1) - 1 do
				image(card, "ges_star_on", 38 + k * 30, 400, 38, 38, 6, GOLD)
			end
			if result.isNew then
				newBadge(slot, 180, -14, 12)
			end

			-- Sensation : chute une à une (−200 → 0, 220 ms Back Out, 120 ms d'écart) ; étincelle sur Légendaire+.
			task.delay((i - 1) * 0.12, function()
				tween(card, 0.22, { Position = UDim2.fromOffset(0, 0) })
				tween(card, 0.18, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
				if HIGH_RARITY[def.rarity] then
					task.wait(0.22)
					local spark = image(
						slot,
						"hub_fx_select_spark",
						200,
						-60,
						160,
						160,
						13,
						Theme.rarityGlow(def.rarity)
					)
					spark.ImageTransparency = 0
					tween(spark, 0.8, { ImageTransparency = 1 }, Enum.EasingStyle.Quad)
				end
			end)
		end

		local continueButton =
			HudV2.bigButton(canvas, "match_btn_secondaire", 1000, 940, "CONTINUER", color.white)
		local againButton = HudV2.bigButton(
			canvas,
			"match_btn_jaune",
			1452,
			940,
			("RECRUTER ×%d"):format(RecruitPacks.MULTI_COUNT)
		)
		continueButton.frame.Name = "BtnContinue"
		againButton.frame.Name = "BtnAgain"
		if pack then
			againButton.setCost(HudV2.thousands(pack.cost.multi))
		end
		againButton.setEnabled(options.packId ~= nil and options.canAgain ~= false)

		local closed = false
		continueButton.button.Activated:Connect(function()
			closed = true
		end)
		againButton.button.Activated:Connect(function()
			if againButton.button.Active then
				again = true
				closed = true
			end
		end)
		while not closed do
			task.wait()
		end
	end

	gui:Destroy()
	return again
end

return PackOpening
