--!strict
-- Codes de récompense et bonus de groupe (LIVE-001, UI-022 lot D). Spec assets/blender/PROMPT_UI_Boutique_v3.md § 4,
-- maquette ui/renders/shop_live/Arene_Live_8_Quetes_Codes.png (les quêtes sont dans UI/QuestsUI).
-- Le client n'envoie que des intentions (RedeemCode, ClaimGroupBonus) : le serveur valide et accorde.
-- La carte du groupe est masquée tant que Config/Live.GROUP_ID vaut 0.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Items = require(Config:WaitForChild("Items"))
local Live = require(Config:WaitForChild("Live"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))
local K = require(script.Parent:WaitForChild("ShopKit"))

local CodesUI = {}

export type Deps = {
	redeem: (code: string) -> any, -- RedeemCode : { ok, reward?, error? }
	claimGroup: () -> any, -- ClaimGroupBonus : { ok, error? }
	notify: (message: string, isError: boolean?) -> (),
}

export type Handle = {
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	onClosed: (callback: () -> ()) -> (),
}

local color = Theme.Color
local font = Theme.Font
local WHITE = Color3.new(1, 1, 1)
local INK, DIM, GOLD = K.INK, K.DIM, K.GOLD
local MAX_CODE = 24

local ERRORS: { [string]: string } = {
	invalid = "CODE INVALIDE",
	used = "DÉJÀ UTILISÉ",
	expired = "CODE EXPIRÉ",
	cooldown = "PATIENTE UN INSTANT",
	not_loaded = "RÉESSAIE DANS UN INSTANT",
}

local GROUP_ERRORS: { [string]: string } = {
	not_in_group = "Rejoins le groupe puis reviens.",
	claimed = "Bonus déjà récupéré.",
	unavailable = "Bonus indisponible.",
	cooldown = "Patiente un instant.",
}

-- « +100 PRESTIGE », « +100 NOTORIÉTÉ + 2 × BOISSON ISOTONIQUE »…
local function rewardText(reward: any): string
	local parts = {}
	if type(reward) == "table" then
		if reward.prestige and reward.prestige > 0 then
			table.insert(parts, `+{K.thousands(reward.prestige)} PRESTIGE`)
		end
		if reward.notoriety and reward.notoriety > 0 then
			table.insert(parts, `+{K.thousands(reward.notoriety)} NOTORIÉTÉ`)
		end
		if reward.spins and reward.spins > 0 then
			table.insert(parts, `+{reward.spins} TIRAGES`)
		end
		if reward.items then
			for itemId, count in reward.items do
				local item = Items.get(itemId)
				table.insert(parts, `{count} × {S.upper(if item then item.displayName else itemId)}`)
			end
		end
	end
	return if #parts > 0 then table.concat(parts, " + ") else "RÉCOMPENSE REÇUE"
end

function CodesUI.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui, canvas = K.screen(playerGui, "CodesUI", 41, 0.3)
	local profile: any = nil
	local opened = false
	local busy = false
	local closedCallback: (() -> ())? = nil

	local prestigeLabel, notorietyLabel =
		K.header(canvas, "CODES", "ENTRE UN CODE · REJOINS LE GROUPE", color.cyan, "code_redeem")
	local closeButton = K.closeButton(canvas, 1833, 114)
	local layer = Instance.new("Frame")
	layer.Name = "Layer"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = 3
	layer.Parent = canvas

	local groupEnabled = Live.GROUP_ID > 0
	local build: () -> ()

	local function buildCodes(x: number, y: number)
		local card = K.card(layer, x, y, 630, 400, color.cyan, 120, 1)
		card.Name = "CodesCard"
		K.text(card, "CODES", 36, 26, 400, 54, 33, font.title, WHITE, nil, 8)
		K.img(card, "code_redeem", 504, 14, 96, 96, 6)
		K.text(card, "Entre un code reçu sur nos réseaux.", 36, 84, 460, 30, 18, font.body, DIM, nil, 8)

		local field = K.sliced(card, "bou_code_field_normal", 15, 135, 597, 96, 4)
		field.Name = "Field"
		local box = Instance.new("TextBox")
		box.Name = "CodeBox"
		box.BackgroundTransparency = 1
		box.Position = UDim2.fromOffset(40, 6)
		box.Size = UDim2.new(1, -80, 1, -12)
		box.FontFace = font.title
		box.TextSize = 33
		box.TextColor3 = WHITE
		box.PlaceholderText = "CODE"
		box.PlaceholderColor3 = DIM
		box.Text = ""
		box.ClearTextOnFocus = false
		box.TextXAlignment = Enum.TextXAlignment.Center
		box.ZIndex = 8
		box.Parent = field

		local chip = K.sliced(card, "bou_result_chip", 165, 246, 300, 48, 6)
		chip.Name = "ResultChip"
		chip.Visible = false
		local chipText = K.text(chip, "", 12, 0, 276, 48, 20, font.title, INK, Enum.TextXAlignment.Center, 8)

		local function setField(state: string)
			field.Image = S.img("bou_code_field_" .. state)
		end

		local function showResult(text: string, tint: Color3)
			chip.ImageColor3 = tint
			chipText.Text = text
			chip.Visible = true
			chip.Position = UDim2.fromOffset(165, 206)
			Theme.tween(
				chip,
				TweenInfo.new(0.45, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
				{ Position = UDim2.fromOffset(165, 246) }
			)
		end

		local function shake()
			task.spawn(function()
				for _ = 1, 3 do
					for _, dx in { -8, 8 } do
						field.Position = UDim2.fromOffset(15 + dx, 135)
						task.wait(0.04)
					end
				end
				field.Position = UDim2.fromOffset(15, 135)
			end)
		end

		box:GetPropertyChangedSignal("Text"):Connect(function()
			local upperText = ClubName.upper(box.Text)
			if #upperText > MAX_CODE then
				upperText = string.sub(upperText, 1, MAX_CODE)
			end
			if upperText ~= box.Text then
				box.Text = upperText
			end
		end)
		box.Focused:Connect(function()
			setField("actif")
			chip.Visible = false
		end)
		box.FocusLost:Connect(function()
			setField("normal")
		end)

		local submit = K.bigButton(card, "primaire", "VALIDER", 150, 308, 330, 80, INK, 6)
		local function validate()
			if busy then
				return
			end
			local code = string.gsub(box.Text, "%s", "")
			if code == "" then
				showResult("ENTRE UN CODE", color.red)
				shake()
				setField("erreur")
				return
			end
			busy = true
			local ok, result = pcall(deps.redeem, code)
			busy = false
			if not ok or type(result) ~= "table" then
				deps.notify("Erreur réseau, réessaie.", true)
				return
			end
			if result.ok then
				showResult(rewardText(result.reward), K.GREEN)
				field.ImageColor3 = K.GREEN
				Theme.tween(field, TweenInfo.new(0.5), { ImageColor3 = WHITE })
				box.Text = ""
				deps.notify(rewardText(result.reward))
			else
				showResult(ERRORS[result.error] or "CODE INVALIDE", color.red)
				setField("erreur")
				shake()
				task.delay(1.4, function()
					if field.Parent then
						setField("normal")
					end
				end)
			end
		end
		submit.hit.Activated:Connect(validate)
		box.FocusLost:Connect(function(enterPressed)
			if enterPressed then
				validate()
			end
		end)
	end

	local function buildGroup(x: number, y: number)
		local claimed = type(profile) == "table" and profile.groupRewardClaimed == true
		local card = K.card(layer, x, y, 630, 360, GOLD, 120, 1)
		card.Name = "GroupCard"
		K.text(card, "REJOINS LE GROUPE", 36, 26, 450, 54, 30, font.title, WHITE, nil, 8)
		K.img(card, "group_bonus", 484, 8, 120, 120, 6)
		K.text(card, rewardText(Live.GROUP_REWARD), 36, 110, 560, 40, 22, font.title, GOLD, nil, 8)
		K.text(
			card,
			"Rejoins le groupe du jeu, puis reviens récupérer ton bonus.",
			36,
			156,
			560,
			30,
			17,
			font.body,
			DIM,
			nil,
			8
		)
		local status = K.text(card, "", 36, 196, 560, 30, 18, font.uiBold, DIM, nil, 8)
		local button = K.bigButton(
			card,
			"jaune",
			if claimed then "DÉJÀ RÉCUPÉRÉ" else "RÉCUPÉRER",
			150,
			250,
			330,
			88,
			INK,
			6
		)
		button.label.TextSize = if claimed then 24 else 30
		button.setEnabled(not claimed)
		button.hit.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local ok, result = pcall(deps.claimGroup)
			busy = false
			if not ok or type(result) ~= "table" then
				deps.notify("Erreur réseau, réessaie.", true)
			elseif result.ok then
				deps.notify(rewardText(Live.GROUP_REWARD))
				if type(profile) == "table" then
					profile.groupRewardClaimed = true
				end
				build()
			else
				status.Text = GROUP_ERRORS[result.error] or "Bonus indisponible."
				status.TextColor3 = color.red
			end
		end)
	end

	build = function()
		for _, child in layer:GetChildren() do
			child:Destroy()
		end
		if groupEnabled then
			buildCodes(270, 300)
			buildGroup(1020, 300)
		else
			buildCodes(645, 300)
		end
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
		setProfile = function(newProfile)
			profile = newProfile
			K.setWallet(prestigeLabel, notorietyLabel, profile)
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
	}
end

return CodesUI
