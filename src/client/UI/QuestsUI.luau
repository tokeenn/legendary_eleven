--!strict
-- Tableau des quêtes (spec assets/blender/PROMPT_UI_Quetes_Routes.md § 2, maquette HUD_Quetes_2_Tableau.png), ouvert
-- depuis le dialogue de la manager. Construit à l'échelle de la maquette (1920 × 1080).
-- Les données viennent du serveur (GetQuests) ; le client n'envoie que des intentions (ClaimQuest, TrackQuest).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Items = require(Config:WaitForChild("Items"))
local NpcDialogues = require(Config:WaitForChild("NpcDialogues"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))

local QuestsUI = {}

export type Deps = {
	getQuests: () -> any,
	claim: (id: string) -> any,
	track: (id: string) -> any,
}

export type Handle = {
	open: () -> (),
	close: () -> (),
	refresh: () -> (),
	isOpen: () -> boolean,
	onClosed: (callback: () -> ()) -> (),
	onClaimed: (callback: (result: any) -> ()) -> (),
	onTrackChanged: (callback: (tracked: any) -> ()) -> (),
}

local TABS = {
	{ kind = "story", label = "HISTOIRE", category = "HISTOIRE", tint = Theme.Color.orange },
	{ kind = "daily", label = "DU JOUR", category = "QUÊTE DU JOUR", tint = Theme.Color.cyan },
	{ kind = "weekly", label = "SEMAINE", category = "QUÊTE DE LA SEMAINE", tint = Theme.RarityGlow.Epic },
}
local TAB_X = { 240, 446, 652 }
local CARD_PITCH = 132

local function tintOf(kind: string): Color3
	for _, tab in TABS do
		if tab.kind == kind then
			return tab.tint
		end
	end
	return Theme.Color.orange
end

function QuestsUI.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "QuestsUI"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local veil = Instance.new("TextButton")
	veil.Text = ""
	veil.AutoButtonColor = false
	veil.BackgroundColor3 = Theme.Color.abyss
	veil.BackgroundTransparency = 0.45
	veil.Size = UDim2.fromScale(1, 1)
	veil.Parent = gui

	local design = S.canvas(gui)

	-- Cadre fixe.
	S.panel(design, "qb_panel", Vector2.new(180, 110), Vector2.new(1560, 860), 1)
	S.text(
		design,
		"TABLEAU DES QUÊTES",
		Vector2.new(250, 128),
		Vector2.new(900, 76),
		Theme.Font.title,
		52,
		Theme.Color.white
	)
	local manager = NpcDialogues.DIALOGUES.manager
	local npcName = if manager then `{manager.name} · {manager.role}` else "La Manager"
	S.text(
		design,
		npcName,
		Vector2.new(1100, 140),
		Vector2.new(560, 50),
		Theme.Font.ui,
		24,
		Theme.Color.dim,
		Enum.TextXAlignment.Right
	)
	local closeButton = S.button(
		design,
		"btn_navy",
		"FERMER",
		Vector2.new(238, 875),
		Vector2.new(234, 60),
		Theme.Color.white,
		28
	)
	closeButton.Name = "CloseButton"

	local tabsLayer = Instance.new("Frame")
	tabsLayer.BackgroundTransparency = 1
	tabsLayer.Size = UDim2.fromScale(1, 1)
	tabsLayer.Parent = design

	local list = Instance.new("ScrollingFrame")
	list.Name = "List"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(240, 322)
	list.Size = UDim2.fromOffset(620, 536)
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.ScrollBarThickness = 6
	list.ScrollBarImageColor3 = Theme.Color.yellow
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ZIndex = 3
	list.Parent = design

	local detailLayer = Instance.new("Frame")
	detailLayer.Name = "Detail"
	detailLayer.BackgroundTransparency = 1
	detailLayer.Size = UDim2.fromScale(1, 1)
	detailLayer.Parent = design

	local data: any = nil
	local tab = 1
	local selectedId: string? = nil
	local busy = false
	local claimedCallback: ((any) -> ())? = nil
	local trackCallback: ((any) -> ())? = nil
	local closedCallback: (() -> ())? = nil

	local render: () -> ()

	local function questsOfTab(): { any }
		local out = {}
		if not data then
			return out
		end
		for _, quest in data.quests do
			if quest.kind == TABS[tab].kind and quest.state ~= "claimed" then
				table.insert(out, quest)
			end
		end
		return out
	end

	local function find(id: string?): any
		if not id or not data then
			return nil
		end
		for _, quest in data.quests do
			if quest.id == id then
				return quest
			end
		end
		return nil
	end

	local function defaultSelection(quests: { any }): string?
		if data and data.tracked then
			for _, quest in quests do
				if quest.id == data.tracked.id then
					return quest.id
				end
			end
		end
		for _, quest in quests do
			if quest.state == "active" or quest.state == "done" then
				return quest.id
			end
		end
		return if quests[1] then quests[1].id else nil
	end

	local function claim(id: string)
		if busy then
			return
		end
		busy = true
		local ok, result = pcall(deps.claim, id)
		busy = false
		if ok and type(result) == "table" and result.ok then
			if claimedCallback then
				claimedCallback(result)
			end
			local card = list:FindFirstChild("Card_" .. id)
			if card and card:IsA("ImageButton") then
				Theme.tween(card, Theme.Tween.fade, { ImageTransparency = 1 })
				task.wait(0.2)
			end
		end
		local fresh = pcall(function()
			data = deps.getQuests()
		end)
		if fresh then
			render()
		end
	end

	local function renderTabs()
		tabsLayer:ClearAllChildren()
		for index, def in TABS do
			local selected = index == tab
			local count = if data and data.claimable then (data.claimable[def.kind] or 0) else 0
			local button = Instance.new("ImageButton")
			button.Name = "Tab_" .. def.kind
			button.BackgroundTransparency = 1
			S.apply(button, if selected then "qb_tab_sel" else "qb_tab")
			button.Position = UDim2.fromOffset(TAB_X[index], 238)
			button.Size = UDim2.fromOffset(210, 58)
			button.ZIndex = 4
			button.AutoButtonColor = false
			button.Parent = tabsLayer
			S.text(
				button,
				if count > 0 then `{def.label} {count}` else def.label,
				Vector2.zero,
				Vector2.new(210, 54),
				Theme.Font.title,
				26,
				if selected then Theme.Color.night else Theme.Color.white,
				Enum.TextXAlignment.Center,
				5
			)
			button.Activated:Connect(function()
				if tab ~= index then
					tab = index
					selectedId = nil
					list.CanvasPosition = Vector2.zero
					render()
				end
			end)
		end
	end

	local function renderList(quests: { any })
		list:ClearAllChildren()
		for index, quest in quests do
			local locked = quest.state == "locked"
			local done = quest.state == "done"
			local chosen = quest.id == selectedId
			local card = Instance.new("ImageButton")
			card.Name = "Card_" .. quest.id
			card.BackgroundTransparency = 1
			S.apply(card, if done then "qb_card_done" elseif chosen then "qb_card_sel" else "qb_card")
			card.Position = UDim2.fromOffset(0, (index - 1) * CARD_PITCH)
			card.Size = UDim2.fromOffset(600, 118)
			card.AutoButtonColor = false
			card.ZIndex = 4
			card.Parent = list
			local fade = if locked then 0.45 else 0
			if locked then
				card.ImageTransparency = fade
			end
			if not done then
				-- Liseré teinté par type (orange histoire, cyan jour, violet semaine) posé sur celui de la découpe.
				local strip = Instance.new("Frame")
				strip.Name = "Tint"
				strip.BorderSizePixel = 0
				strip.BackgroundColor3 = tintOf(quest.kind)
				strip.BackgroundTransparency = fade
				strip.Position = UDim2.fromOffset(6, 7)
				strip.Size = UDim2.fromOffset(14, 104)
				strip.ZIndex = 5
				strip.Parent = card
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 7)
				corner.Parent = strip
			end
			local title = S.text(
				card,
				quest.title or "",
				Vector2.new(40, 12),
				Vector2.new(if done then 350 else 340, 44),
				Theme.Font.title,
				28,
				if chosen then Theme.Color.yellow else Theme.Color.white
			)
			title.TextTruncate = Enum.TextTruncate.AtEnd
			title.TextTransparency = fade
			local summary = S.text(
				card,
				quest.summary or "",
				Vector2.new(40, 58),
				Vector2.new(if locked then 310 else 340, 44),
				Theme.Font.body,
				22,
				Theme.Color.dim
			)
			summary.TextTruncate = Enum.TextTruncate.AtEnd
			summary.TextYAlignment = Enum.TextYAlignment.Top
			summary.TextTransparency = fade
			if locked then
				S.image(card, "ui_cadenas", Vector2.new(528, 40), Vector2.new(44, 50), 6).ImageTransparency =
					fade
				local lockText = S.text(
					card,
					quest.lock or "",
					Vector2.new(350, 76),
					Vector2.new(210, 30),
					Theme.Font.body,
					20,
					Theme.Color.dim,
					Enum.TextXAlignment.Right
				)
				lockText.TextTransparency = fade
				lockText.TextTruncate = Enum.TextTruncate.AtEnd
			elseif done then
				local claimButton = S.button(
					card,
					"btn_yellow",
					"RÉCLAMER",
					Vector2.new(400, 28),
					Vector2.new(166, 52),
					Theme.Color.night,
					22
				)
				claimButton.Name = "ClaimButton"
				claimButton.ZIndex = 8
				claimButton.Activated:Connect(function()
					task.spawn(claim, quest.id)
				end)
			else
				local objective = quest.objectives
					and quest.objectives[math.min(quest.current or 1, #quest.objectives)]
				local progress = if objective then (objective.progress or 0) else 0
				local target = if objective then math.max(1, objective.count or objective.target or 1) else 1
				local trackBar = S.panel(card, "bar_track", Vector2.new(398, 44), Vector2.new(160, 14), 5)
				trackBar.Name = "BarTrack"
				local ratio = math.clamp(progress / target, 0, 1)
				if ratio > 0 then
					local fill = S.panel(trackBar, "bar_fill", Vector2.zero, Vector2.new(160 * ratio, 14), 6)
					fill.Size = UDim2.new(ratio, 0, 1, 0)
					fill.Position = UDim2.fromOffset(0, 0)
					fill.ImageColor3 = Theme.Color.yellow
				end
				S.text(
					card,
					`{progress} / {target}`,
					Vector2.new(398, 64),
					Vector2.new(160, 30),
					Theme.Font.ui,
					22,
					Theme.Color.dim,
					Enum.TextXAlignment.Right
				)
			end
			card.Activated:Connect(function()
				selectedId = quest.id
				render()
			end)
		end
		list.CanvasSize = UDim2.fromOffset(0, math.max(0, #quests * CARD_PITCH - 14))
	end

	local function rewardSlot(pos: Vector2, icon: string?, amount: number, label: string?)
		S.panel(detailLayer, "reward_slot", pos, Vector2.new(96, 96), 4)
		if icon then
			S.image(detailLayer, icon, pos + Vector2.new(48, 42), Vector2.new(64, 64), 5)
		elseif label then
			local name = S.text(
				detailLayer,
				label,
				pos + Vector2.new(6, 6),
				Vector2.new(84, 56),
				Theme.Font.ui,
				14,
				Theme.Color.white,
				Enum.TextXAlignment.Center,
				5
			)
			name.TextTruncate = Enum.TextTruncate.AtEnd
		end
		S.text(
			detailLayer,
			`×{amount}`,
			pos + Vector2.new(4, 66),
			Vector2.new(88, 28),
			Theme.Font.title,
			20,
			Theme.Color.white,
			Enum.TextXAlignment.Right,
			6
		)
	end

	local function renderDetail()
		detailLayer:ClearAllChildren()
		S.panel(detailLayer, "qb_detail", Vector2.new(878, 234), Vector2.new(824, 704), 2)
		local quest = find(selectedId)
		if not quest then
			S.text(
				detailLayer,
				"Aucune quête pour le moment.",
				Vector2.new(920, 300),
				Vector2.new(740, 50),
				Theme.Font.body,
				26,
				Theme.Color.dim
			)
			return
		end
		local def = TABS[tab]
		local category = def.category
		if quest.kind == "story" and quest.chapter and quest.chapter > 0 then
			category = `{category} · CHAPITRE {quest.chapter}`
		end
		S.text(
			detailLayer,
			category,
			Vector2.new(920, 284),
			Vector2.new(740, 34),
			Theme.Font.ui,
			22,
			def.tint
		)
		S.text(
			detailLayer,
			quest.title or "",
			Vector2.new(920, 318),
			Vector2.new(740, 68),
			Theme.Font.title,
			46,
			Theme.Color.white
		)
		local locked = quest.state == "locked"
		local body = S.text(
			detailLayer,
			if locked or not quest.text or quest.text == "" then (quest.summary or "") else quest.text,
			Vector2.new(920, 396),
			Vector2.new(640, 90),
			Theme.Font.body,
			24,
			Theme.Color.white
		)
		body.TextYAlignment = Enum.TextYAlignment.Top
		if locked then
			S.image(detailLayer, "ui_cadenas", Vector2.new(950, 560), Vector2.new(70, 80), 5)
			S.text(
				detailLayer,
				quest.lock or "Verrouillée",
				Vector2.new(1000, 530),
				Vector2.new(640, 60),
				Theme.Font.ui,
				28,
				Theme.Color.yellow
			)
		else
			S.text(
				detailLayer,
				"OBJECTIFS",
				Vector2.new(920, 490),
				Vector2.new(400, 34),
				Theme.Font.ui,
				22,
				Theme.Color.dim
			)
			for index, objective in quest.objectives or {} do
				local y = 530 + (index - 1) * 46
				local complete = objective.done == true
				S.image(
					detailLayer,
					if complete then "obj_check" else "obj_box",
					Vector2.new(937, y + 16),
					Vector2.new(30, 30),
					5
				)
				local count = math.max(1, objective.count or 1)
				local suffix = if count > 1 and not complete
					then `  {objective.progress or 0} / {count}`
					else ""
				S.text(
					detailLayer,
					(
						if objective.hint and objective.hint ~= ""
							then objective.hint
							else (quest.summary or "")
					) .. suffix,
					Vector2.new(966, y),
					Vector2.new(640, 34),
					Theme.Font.body,
					26,
					if complete then Theme.Color.dim else Theme.Color.white
				)
			end
			local rewards = quest.rewards
			if rewards then
				S.text(
					detailLayer,
					"RÉCOMPENSES",
					Vector2.new(920, 688),
					Vector2.new(400, 34),
					Theme.Font.ui,
					22,
					Theme.Color.dim
				)
				local slot = 0
				local function nextPos(): Vector2
					local pos = Vector2.new(922 + slot * 112, 726)
					slot += 1
					return pos
				end
				if (rewards.prestige or 0) > 0 then
					rewardSlot(nextPos(), "cur_prestige", rewards.prestige)
				end
				if (rewards.notoriety or 0) > 0 then
					rewardSlot(nextPos(), "cur_notoriete", rewards.notoriety)
				end
				if (rewards.xp or 0) > 0 then
					rewardSlot(nextPos(), "xp_star", rewards.xp)
				end
				if type(rewards.unlocks) == "table" and #rewards.unlocks > 0 then
					S.text(
						detailLayer,
						if #rewards.unlocks > 1
							then "Débloque de nouvelles fonctions"
							else "Débloque une nouvelle fonction",
						Vector2.new(922 + slot * 112, 746),
						Vector2.new(560, 40),
						Theme.Font.body,
						24,
						Theme.Color.yellow
					)
				end
				if type(rewards.items) == "table" then
					for itemId, amount in rewards.items do
						local item = Items.get(itemId)
						rewardSlot(nextPos(), nil, amount, if item then item.displayName else itemId)
					end
				end
			end
		end
		-- Bouton principal : RÉCLAMER (terminée), SUIVRE / NE PLUS SUIVRE (en cours), grisé sinon.
		local pos, size = Vector2.new(1354, 842), Vector2.new(302, 76)
		if quest.state == "done" then
			local button = S.button(detailLayer, "btn_yellow", "RÉCLAMER", pos, size, Theme.Color.night)
			button.Name = "DetailButton"
			button.Activated:Connect(function()
				task.spawn(claim, quest.id)
			end)
		elseif quest.state == "active" then
			local tracked = quest.tracked == true
			local button = S.button(
				detailLayer,
				if tracked then "btn_navy" else "btn_yellow",
				if tracked then "NE PLUS SUIVRE" else "SUIVRE",
				pos,
				size,
				if tracked then Theme.Color.white else Theme.Color.night,
				if tracked then 28 else 34
			)
			button.Name = "DetailButton"
			button.Activated:Connect(function()
				if busy then
					return
				end
				busy = true
				local ok, result = pcall(deps.track, if tracked then "" else quest.id)
				busy = false
				if ok and type(result) == "table" and result.ok then
					if trackCallback then
						trackCallback(result.tracked)
					end
					local fresh = pcall(function()
						data = deps.getQuests()
					end)
					if fresh then
						render()
					end
				end
			end)
		else
			local button = S.button(detailLayer, "btn_grey", "VERROUILLÉE", pos, size, Theme.Color.dim)
			button.Active = false
			button.AutoButtonColor = false
		end
	end

	render = function()
		renderTabs()
		local quests = questsOfTab()
		local listed = false
		for _, quest in quests do
			if quest.id == selectedId then
				listed = true
			end
		end
		if not listed then
			selectedId = defaultSelection(quests)
		end
		renderList(quests)
		renderDetail()
	end

	local function load(): boolean
		local ok, result = pcall(deps.getQuests)
		if not ok or type(result) ~= "table" or not result.ok then
			return false
		end
		data = result
		return true
	end

	local function close()
		local wasOpen = gui.Enabled
		gui.Enabled = false
		if wasOpen and closedCallback then
			closedCallback()
		end
	end

	local handle: Handle = {
		open = function()
			if not load() then
				return
			end
			tab = 1
			selectedId = nil
			gui.Enabled = true
			render()
		end,
		close = close,
		refresh = function()
			if gui.Enabled and load() then
				render()
			end
		end,
		isOpen = function()
			return gui.Enabled
		end,
		onClosed = function(callback)
			closedCallback = callback
		end,
		onClaimed = function(callback)
			claimedCallback = callback
		end,
		onTrackChanged = function(callback)
			trackCallback = callback
		end,
	}
	closeButton.Activated:Connect(close)
	UserInputService.InputBegan:Connect(function(input, processed)
		if
			gui.Enabled
			and not processed
			and (input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB)
		then
			close()
		end
	end)
	return handle
end

return QuestsUI
