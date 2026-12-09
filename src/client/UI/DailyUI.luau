--!strict
-- Récompense quotidienne (LIVE-001, UI-022 lot D) : 7 jours, série, RÉCUPÉRER. Spec assets/blender/PROMPT_UI_Boutique_v3.md § 3,
-- maquette ui/renders/shop_live/Arene_Live_7_Quotidien.png. Icônes et montants lus dans Config/DailyRewards.
-- Le client n'envoie que l'intention (ClaimDaily) : le serveur recalcule la série, accorde et répond { ok, day, reward }.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local DailyRewards = require(Config:WaitForChild("DailyRewards"))
local Items = require(Config:WaitForChild("Items"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))
local K = require(script.Parent:WaitForChild("ShopKit"))

local DailyUI = {}

export type Deps = {
	claim: () -> any, -- ClaimDaily : { ok, day?, reward?, error? }
	notify: (message: string, isError: boolean?) -> (),
}

export type Handle = {
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	claimable: () -> boolean,
	setProfile: (profile: any) -> (),
	onClosed: (callback: () -> ()) -> (),
}

local color = Theme.Color
local font = Theme.Font
local WHITE = Color3.new(1, 1, 1)
local INK, DIM, GOLD = K.INK, K.DIM, K.GOLD

local function today(): number
	return os.time() // 86400
end

-- Récompense principale d'un jour (la plus grosse) : icône + libellé de montant.
local function mainReward(reward: DailyRewards.Reward): (string, string)
	if reward.prestige and reward.prestige > 0 then
		return "cur_prestige", K.thousands(reward.prestige)
	end
	if reward.notoriety and reward.notoriety > 0 then
		return "cur_notoriete", K.thousands(reward.notoriety)
	end
	if reward.items then
		for itemId, count in reward.items do
			return "item_" .. itemId, `×{count}`
		end
	end
	return "cur_prestige", "—"
end

-- Détail du gros lot : « 3 000 + 200 + BENTO DU CAPITAINE ».
local function detail(reward: DailyRewards.Reward): string
	local parts = {}
	if reward.prestige then
		table.insert(parts, K.thousands(reward.prestige))
	end
	if reward.notoriety then
		table.insert(parts, K.thousands(reward.notoriety))
	end
	if reward.items then
		for itemId, count in reward.items do
			local item = Items.get(itemId)
			local name = if item then S.upper(item.displayName) else itemId
			table.insert(parts, if count > 1 then `{count} {name}` else name)
		end
	end
	return table.concat(parts, " + ")
end

function DailyUI.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui, canvas = K.screen(playerGui, "DailyUI", 41, 0.3)
	local profile: any = nil
	local opened = false
	local busy = false
	local closedCallback: (() -> ())? = nil

	local prestigeLabel, notorietyLabel = K.header(
		canvas,
		"RÉCOMPENSE DU JOUR",
		"REVIENS CHAQUE JOUR · 7 JOURS PAR CYCLE",
		GOLD,
		"daily_chest_closed"
	)
	local closeButton = K.closeButton(canvas, 1833, 114)
	local layer = Instance.new("Frame")
	layer.Name = "Layer"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = 3
	layer.Parent = canvas
	local fly = Instance.new("Frame")
	fly.Name = "Fly"
	fly.BackgroundTransparency = 1
	fly.Size = UDim2.fromScale(1, 1)
	fly.ZIndex = 20
	fly.Parent = canvas

	-- État du calendrier : jour proposé, déjà récupéré aujourd'hui ?, série affichée.
	local function calendar(): (boolean, number, number)
		if type(profile) ~= "table" then
			return false, 1, 0
		end
		local day = today()
		local last = profile.lastDailyDay or 0
		local streak = profile.loginStreak or 0
		local claimed = last == day
		local nextDay = if claimed
			then math.max(1, streak)
			elseif last == day - 1 then (streak % DailyRewards.CYCLE) + 1
			else 1
		local shown = if last >= day - 1 then streak else 0
		return claimed, nextDay, shown
	end

	local nextText: TextLabel? = nil
	local flame: ImageLabel? = nil
	local build: () -> ()

	local function flyIcon(iconKey: string, from: Vector2)
		local icon = K.img(fly, iconKey, from.X - 60, from.Y - 60, 120, 120, 21)
		local target = UDim2.fromOffset(1600, 40)
		Theme.tween(
			icon,
			TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Position = UDim2.fromOffset(from.X - 60, from.Y - 200) }
		)
		task.delay(0.6, function()
			Theme.tween(
				icon,
				TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Position = target, Size = UDim2.fromOffset(40, 40), ImageTransparency = 0.3 }
			)
			task.delay(0.6, function()
				icon:Destroy()
			end)
		end)
	end

	local function claim()
		if busy or not opened then
			return
		end
		local claimed = calendar()
		if claimed then
			return
		end
		busy = true
		local ok, result = pcall(deps.claim)
		busy = false
		if not ok then
			deps.notify("Erreur réseau, réessaie.", true)
			return
		end
		if type(result) ~= "table" then
			return
		end
		if result.ok then
			-- Le serveur a accordé : état local mis à jour tout de suite (le profil poussé confirmera).
			if type(profile) == "table" then
				profile.lastDailyDay = today()
				profile.loginStreak = result.day
			end
			local reward = DailyRewards.DAYS[result.day]
			local card = layer:FindFirstChild("Day_" .. tostring(result.day))
			local from = Vector2.new(960, 540)
			if card and card:IsA("GuiObject") then
				from = Vector2.new(
					card.Position.X.Offset + card.Size.X.Offset / 2,
					card.Position.Y.Offset + card.Size.Y.Offset / 2
				)
			end
			if reward then
				local iconKey, amount = mainReward(reward)
				flyIcon(iconKey, from)
				deps.notify(`RÉCOMPENSE DU JOUR : {amount}`)
			end
			build()
			local plate = flame
			if plate then
				plate.Size = UDim2.fromOffset(84, 84)
				Theme.tween(
					plate,
					TweenInfo.new(0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true),
					{ Size = UDim2.fromOffset(118, 118), Position = UDim2.fromOffset(5, -8) }
				)
			end
		else
			local messages: { [string]: string } = {
				already = "Récompense du jour déjà récupérée.",
				cooldown = "Patiente un instant.",
			}
			deps.notify(messages[result.error] or "Récompense indisponible.", true)
			if result.error == "already" and type(profile) == "table" then
				profile.lastDailyDay = today()
				build()
			end
		end
	end

	build = function()
		for _, child in layer:GetChildren() do
			child:Destroy()
		end
		local claimed, nextDay, shown = calendar()

		-- Série.
		K.sliced(layer, "bou_streak_plate", 90, 165, 482, 102, 2)
		local flameImage = K.img(layer, "streak_flame", 112, 174, 84, 84, 4)
		flameImage.Name = "Flame"
		flame = flameImage
		K.text(
			layer,
			`SÉRIE : {shown} {if shown > 1 then "JOURS" else "JOUR"}`,
			206,
			186,
			360,
			40,
			30,
			font.title,
			color.orange,
			nil,
			6
		)
		K.text(layer, "Un jour manqué = retour au jour 1", 208, 228, 360, 28, 16, font.uiBold, DIM, nil, 6)
		K.text(
			layer,
			"TON CADEAU DU JOUR",
			360,
			290,
			1200,
			80,
			54,
			font.title,
			WHITE,
			Enum.TextXAlignment.Center,
			6
		)

		-- Sept cartes.
		for day = 1, DailyRewards.CYCLE do
			local reward = DailyRewards.DAYS[day]
			if not reward then
				continue
			end
			local last = day == DailyRewards.CYCLE
			local isPast = day < nextDay or (claimed and day == nextDay)
			local isToday = day == nextDay and not claimed
			local suffix = if isPast then "passe" elseif isToday then "aujourdhui" else "avenir"
			local key = (if last then "bou_daily_day7_" else "bou_daily_day_") .. suffix
			local w, h = if last then 312 else 237, if last then 402 else 342
			local x = if last then 1464 else 96 + (day - 1) * 228
			local y = if last then 375 else 405
			local card = K.img(layer, key, x, y, w, h, 4)
			card.Name = "Day_" .. day
			K.text(
				card,
				`JOUR {day}`,
				0,
				if last then 10 else 6,
				w,
				44,
				if last then 26 else 22,
				font.title,
				if isToday then INK else WHITE,
				Enum.TextXAlignment.Center,
				6
			)
			local iconKey, amount = mainReward(reward)
			if last then
				K.img(card, if isPast then "daily_chest_open" else "daily_chest_closed", 66, 100, 180, 180, 5)
				K.text(
					card,
					"GROS LOT",
					0,
					296,
					w,
					44,
					30,
					font.title,
					if isPast then DIM else GOLD,
					Enum.TextXAlignment.Center,
					6
				)
				K.text(
					card,
					detail(reward),
					10,
					344,
					w - 20,
					30,
					15,
					font.uiBold,
					WHITE,
					Enum.TextXAlignment.Center,
					6
				)
			else
				K.img(card, iconKey, 55, 72, 126, 126, 5)
				K.text(
					card,
					amount,
					0,
					236,
					w,
					50,
					33,
					font.title,
					if isPast then DIM else GOLD,
					Enum.TextXAlignment.Center,
					6
				)
			end
			if isPast and not last then
				K.img(card, "daily_day_claimed", 160, 60, 60, 60, 7)
			end
			if isToday then
				local scale = Instance.new("UIScale")
				scale.Parent = card
				Theme.tween(
					scale,
					TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
					{ Scale = 1.04 }
				)
			end
		end

		-- RÉCUPÉRER + prochain cadeau.
		local button = K.bigButton(
			layer,
			"jaune",
			if claimed then "DÉJÀ RÉCUPÉRÉ" else "RÉCUPÉRER",
			744,
			880,
			432,
			108,
			INK,
			6
		)
		button.label.TextSize = if claimed then 26 else 33
		button.setEnabled(not claimed)
		button.hit.Activated:Connect(claim)
		local note = K.text(
			layer,
			`Prochain cadeau dans {K.untilMidnight()}`,
			660,
			1000,
			600,
			34,
			18,
			font.uiBold,
			DIM,
			Enum.TextXAlignment.Center,
			6
		)
		note.Visible = claimed -- le compte à rebours n'a de sens qu'une fois le cadeau du jour récupéré
		nextText = note
	end

	local function close()
		if not opened then
			return
		end
		opened = false
		gui.Enabled = false
		if closedCallback then
			closedCallback()
		end
	end

	closeButton.hit.Activated:Connect(close)
	UserInputService.InputBegan:Connect(function(input, processed)
		if opened and not processed and input.KeyCode == Enum.KeyCode.Escape then
			close()
		end
	end)

	-- Compte à rebours du prochain cadeau.
	task.spawn(function()
		while true do
			task.wait(20)
			local note = nextText
			if opened and note and note.Parent then
				note.Text = `Prochain cadeau dans {K.untilMidnight()}`
			end
		end
	end)

	return {
		open = function()
			opened = true
			gui.Enabled = true
			K.setWallet(prestigeLabel, notorietyLabel, profile)
			build()
		end,
		close = close,
		isOpen = function()
			return opened
		end,
		claimable = function()
			return type(profile) == "table" and (profile.lastDailyDay or 0) ~= today()
		end,
		setProfile = function(newProfile)
			profile = newProfile
			K.setWallet(prestigeLabel, notorietyLabel, profile)
			if opened and not busy then
				build()
			end
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
	}
end

return DailyUI
