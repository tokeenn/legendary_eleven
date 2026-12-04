--!strict
-- Surcouche du match 3D (client/Match/MatchView) : panneau du coach à la mi-temps et écran de fin v3.
-- Les décisions passent par MatchDecisionUI ; il n'y a plus de vue 2D.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local QuickMatch = require(Config:WaitForChild("QuickMatch"))
local Formations = require(Config:WaitForChild("Formations"))
local UIImages = require(Config:WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MatchEvent = Remotes:WaitForChild("MatchEvent") :: RemoteEvent
local MatchCoachDone = Remotes:WaitForChild("MatchCoachDone") :: RemoteEvent
local SetFormation = Remotes:WaitForChild("SetFormation") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font

export type Outcome = QuickMatch.Outcome

export type Screen = {
	onFinished: (callback: (outcome: Outcome) -> ()) -> (),
	isOpen: () -> boolean,
}

local MatchScreen = {}

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

function MatchScreen.mount(playerGui: PlayerGui): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "Match"
	gui.DisplayOrder = 15
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	-- ─── Fin de match ──────────────────────────────────────────────────────
	local endOverlay = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.board,
		BackgroundTransparency = 0.3,
		Visible = false,
		ZIndex = 30,
		Active = true,
	})
	-- ─── Fin de match v3 (UI-022 lot A, images Desktop, PROMPT_UI_Match_v3.md § 4) — match 3D ──────────
	-- Toile 1920 × 1080 mise à l'échelle ; le code pose les images et les textes, rien n'est dessiné.
	local endV3 = Instance.new("Frame")
	endV3.Name = "EndV3"
	endV3.BackgroundTransparency = 1
	endV3.AnchorPoint = Vector2.new(0.5, 0.5)
	endV3.Position = UDim2.fromScale(0.5, 0.5)
	endV3.Size = UDim2.fromOffset(1920, 1080)
	endV3.Visible = false
	endV3.ZIndex = 31
	endV3.Parent = endOverlay
	local endV3Scale = Instance.new("UIScale")
	endV3Scale.Parent = endV3
	local function v3Image(
		key: string,
		x: number,
		y: number,
		w: number,
		h: number,
		parent: Instance?
	): ImageLabel
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = UIImages.get(key) or ""
		img.Position = UDim2.fromOffset(x, y)
		img.Size = UDim2.fromOffset(w, h)
		img.ZIndex = 32
		img.Parent = parent or endV3
		return img
	end
	local function v3Text(
		value: string,
		x: number,
		cy: number,
		w: number,
		size: number,
		parent: Instance?
	): TextLabel
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Text = value
		t.FontFace = font.display
		t.TextSize = size
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextXAlignment = Enum.TextXAlignment.Center
		t.TextYAlignment = Enum.TextYAlignment.Center
		t.Position = UDim2.fromOffset(x - w / 2, cy - (size + 8) / 2)
		t.Size = UDim2.fromOffset(w, size + 8)
		t.ZIndex = 33
		t.Parent = parent or endV3
		return t
	end
	local endBanner = v3Image("match_end_banner_victoire", 485, 120, 962, 154)
	-- Score final : plaque du score agrandie ×1,6 (9-slice 40, 8, 40, 8), centrée à 960, 300.
	local endPlate = v3Image("match_score_plate", 960 - 306, 300 - 50, 611, 101)
	endPlate.ScaleType = Enum.ScaleType.Slice
	endPlate.SliceCenter = Rect.new(40, 8, 382 - 40, 63 - 8)
	local endV3Score = v3Text("", 960, 300, 600, 42)
	-- Première victoire contre l'équipe de l'histoire : ruban jaune « ÉQUIPE BATTUE ! ».
	local endStory = v3Image("match_result_ribbon", 960 - 193, 380, 386, 54)
	endStory.ImageColor3 = Color3.fromHex("FFD23F")
	endStory.ScaleType = Enum.ScaleType.Slice
	endStory.SliceCenter = Rect.new(20, 0, 386 - 20, 54)
	local endStoryText = v3Text("ÉQUIPE BATTUE !", 193, 27, 360, 20, endStory)
	endStoryText.TextColor3 = Color3.fromHex("0B1430")
	-- Récompenses : 3 cases centrées, tous les 216 px, y 720 (icône 96 px, montant 26 en bas).
	type RewardSlot = { amount: TextLabel }
	local rewardSlots: { RewardSlot } = {}
	local rewardIcons = { "currency_prestige", "currency_notoriety", "" }
	for index = 1, 3 do
		local x = 960 + (index - 2) * 216 - 106
		local slot = v3Image("match_reward_slot", x, 720 - 111, 212, 222)
		slot.ScaleType = Enum.ScaleType.Slice
		slot.SliceCenter = Rect.new(24, 24, 212 - 24, 222 - 24)
		if rewardIcons[index] ~= "" then
			v3Image(rewardIcons[index], 106 - 48, 40, 96, 96, slot).ZIndex = 33
		else
			v3Text("XP", 106, 88, 120, 46, slot)
		end
		table.insert(rewardSlots, { amount = v3Text("", 106, 180, 200, 26, slot) })
	end
	-- Boutons (spec : RETOUR 540, 960 · CONTINUER 990, 960). Les deux ramènent au lieu de départ.
	local function v3Button(kind: string, label: string, x: number, y: number): ImageButton
		local button = Instance.new("ImageButton")
		button.BackgroundTransparency = 1
		button.AutoButtonColor = false
		button.Image = UIImages.get(("match_btn_%s_normal"):format(kind)) or ""
		button.ScaleType = Enum.ScaleType.Slice
		button.SliceCenter = Rect.new(44, 0, 432 - 44, 108)
		button.Position = UDim2.fromOffset(x, y - 54)
		button.Size = UDim2.fromOffset(432, 108)
		button.ZIndex = 32
		button.Parent = endV3
		local text = v3Text(label, 216, 54, 400, 27, button)
		if kind == "primaire" then
			text.TextColor3 = Color3.fromHex("0B1430")
		end
		button.MouseEnter:Connect(function()
			button.Image = UIImages.get(("match_btn_%s_survol"):format(kind)) or button.Image
		end)
		button.MouseLeave:Connect(function()
			button.Image = UIImages.get(("match_btn_%s_normal"):format(kind)) or button.Image
		end)
		return button
	end
	local endV3Back = v3Button("secondaire", "RETOUR", 540, 960)
	local endV3Continue = v3Button("primaire", "CONTINUER", 990, 960)
	local function fitEndV3()
		local area = gui.AbsoluteSize
		if area.X > 0 and area.Y > 0 then
			endV3Scale.Scale = math.min(area.X / 1920, area.Y / 1080)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitEndV3)

	-- ─── Panneau du coach (mi-temps v2, MATCH-LOOP) ─────────────────────────
	-- Ces trois états sont utilisés par le panneau ; ils sont déclarés ici pour que `openCoach` les voie.
	local matchId: string? = nil
	local home: any = nil
	local away: any = nil
	local coachOverlay = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.board,
		BackgroundTransparency = 0.35,
		Visible = false,
		ZIndex = 31,
		Active = true,
	})
	local coachColumn = frame(coachOverlay, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(560, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})
	local coachScale = Instance.new("UIScale")
	coachScale.Parent = coachColumn
	local coachHolder, coachCard = C.paperCard(coachColumn)
	C.clip(coachHolder)
	C.padding(coachCard, 18, 18)
	local coachList = C.list(coachCard, 8)
	coachList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	C.text({
		text = "MI-TEMPS — PANEL DU COACH",
		font = font.display,
		size = 24,
		align = Enum.TextXAlignment.Center,
		order = 1,
		parent = coachCard,
	})
	local coachScore = C.text({
		text = "",
		font = font.ui,
		size = 18,
		align = Enum.TextXAlignment.Center,
		order = 2,
		parent = coachCard,
	})
	local coachNote = C.text({
		text = "FORMATION POUR LA 2E MI-TEMPS",
		font = font.hand,
		size = 16,
		color = color.pencil,
		align = Enum.TextXAlignment.Center,
		order = 3,
		parent = coachCard,
	})
	local formationButtons: { [string]: TextButton } = {}
	local selectedFormation: string? = nil
	local function refreshFormationButtons()
		for id, button in formationButtons do
			local selected = id == selectedFormation
			button.BackgroundColor3 = if selected then color.cyan else color.nightLight
			button.TextColor3 = if selected then color.night else color.white
		end
	end
	local formationOrder = 4
	for _, formation in Formations.LIST do
		if formation.format == "full" then
			local button = C.button(coachCard, formation.displayName, color.nightLight, formationOrder)
			formationOrder += 1
			formationButtons[formation.id] = button
			button.Activated:Connect(function()
				local ok, result = pcall(SetFormation.InvokeServer, SetFormation, "full", formation.id)
				if ok and type(result) == "table" and result.ok then
					selectedFormation = formation.id
					refreshFormationButtons()
					coachNote.Text = "Formation appliquée pour la 2e mi-temps."
				else
					coachNote.Text = "Impossible de changer de formation."
				end
			end)
		end
	end
	local coachPlay = C.button(coachCard, "REPRENDRE LE MATCH", color.cyan, formationOrder + 1)
	local function resumeMatch()
		if matchId then
			MatchCoachDone:FireServer(matchId)
		end
		coachOverlay.Visible = false
	end
	coachPlay.Activated:Connect(resumeMatch)

	-- ─── Panneau du coach v3 (UI-022 lot A, images Desktop, PROMPT_UI_Match_v3.md § 3) ───────────────────
	-- Panneau 9-slice 1200 × 760 centré : ruban « MI-TEMPS », score, mini-terrain + pions de la formation choisie,
	-- liste des formations (lignes `slot_player`), bouton REPRENDRE. Les remplacements (MATCH-002a) viendront dans
	-- cette colonne. L'ancienne carte papier reste en repli (masquée).
	coachColumn.Visible = false
	local coachV3 = Instance.new("Frame")
	coachV3.Name = "CoachV3"
	coachV3.BackgroundTransparency = 1
	coachV3.AnchorPoint = Vector2.new(0.5, 0.5)
	coachV3.Position = UDim2.fromScale(0.5, 0.5)
	coachV3.Size = UDim2.fromOffset(1200, 760)
	coachV3.ZIndex = 32
	coachV3.Parent = coachOverlay
	local coachV3Scale = Instance.new("UIScale")
	coachV3Scale.Parent = coachV3
	local function cImage(
		key: string,
		x: number,
		y: number,
		w: number,
		h: number,
		parent: Instance?
	): ImageLabel
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.Image = UIImages.get(key) or ""
		img.Position = UDim2.fromOffset(x, y)
		img.Size = UDim2.fromOffset(w, h)
		img.ZIndex = 33
		img.Parent = parent or coachV3
		return img
	end
	local function cText(
		value: string,
		x: number,
		cy: number,
		w: number,
		size: number,
		parent: Instance?
	): TextLabel
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Text = value
		t.FontFace = font.display
		t.TextSize = size
		t.TextColor3 = Color3.new(1, 1, 1)
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextYAlignment = Enum.TextYAlignment.Center
		t.Position = UDim2.fromOffset(x, cy - (size + 8) / 2)
		t.Size = UDim2.fromOffset(w, size + 8)
		t.ZIndex = 35
		t.Parent = parent or coachV3
		return t
	end
	local panelImage = cImage("match_panel", 0, 0, 1200, 760)
	panelImage.ScaleType = Enum.ScaleType.Slice
	panelImage.SliceCenter = Rect.new(60, 72, 652 - 60, 444 - 30)
	local ribbon = cImage("match_header_ribbon", -10, -27, 482, 66)
	ribbon.ImageColor3 = Color3.fromHex("2EE6FF")
	ribbon.ZIndex = 34
	local ribbonText = cText("MI-TEMPS", 40, 33, 420, 30, ribbon)
	ribbonText.TextColor3 = Color3.fromHex("0B1430")
	local coachV3Score = cText("", 520, 30, 640, 26)
	coachV3Score.TextXAlignment = Enum.TextXAlignment.Right
	-- Mini-terrain (312 × 432) à 40, 100 ; pions teintés couleur domicile, numérotés.
	local pitchImage = cImage("match_pitch_formation", 40, 100, 312, 432)
	local pawns: { ImageLabel } = {}
	local function drawFormation(formationId: string?)
		for _, p in pawns do
			p:Destroy()
		end
		table.clear(pawns)
		local formation = if formationId then Formations.BY_ID[formationId] else nil
		if not formation then
			return
		end
		for index, slot in formation.slots do
			-- Repère 0-100 : y = 0 notre but (bas du mini-terrain), y = 100 but adverse (haut).
			local px = 16 + (312 - 32) * slot.x / 100 - 21
			local py = 16 + (432 - 32) * (1 - slot.y / 100) - 21
			local pawn = cImage("match_pawn", px, py, 42, 42, pitchImage)
			pawn.ImageColor3 = Color3.fromHex("2F7BFF")
			pawn.ZIndex = 34
			local number = cText(tostring(index), 0, 21, 42, 18, pawn)
			number.TextXAlignment = Enum.TextXAlignment.Center
			table.insert(pawns, pawn)
		end
	end
	-- Colonne des formations à 380, 100 ; une ligne tous les 76 px (slot_player 296 × 78, 9-slice 70, 10, 20, 10).
	type FormationRow = { image: ImageButton, id: string }
	local formationRows: { FormationRow } = {}
	local rowIndex = 0
	cText("FORMATION POUR LA 2E MI-TEMPS", 380, 64, 700, 18).TextColor3 = Color3.fromHex("C9CFDA")
	for _, formation in Formations.LIST do
		if formation.format == "full" then
			local column = if rowIndex < 7 then 0 else 1
			local row = rowIndex % 7
			local button = Instance.new("ImageButton")
			button.BackgroundTransparency = 1
			button.AutoButtonColor = false
			button.Image = UIImages.get("match_slot_player") or ""
			button.ScaleType = Enum.ScaleType.Slice
			button.SliceCenter = Rect.new(70, 10, 296 - 20, 78 - 10)
			button.Position = UDim2.fromOffset(380 + column * 390, 100 + row * 76)
			button.Size = UDim2.fromOffset(370, 70)
			button.ZIndex = 33
			button.Parent = coachV3
			cText(formation.displayName, 80, 35, 270, 20, button)
			local id = formation.id
			table.insert(formationRows, { image = button, id = id })
			button.Activated:Connect(function()
				local ok, result = pcall(SetFormation.InvokeServer, SetFormation, "full", id)
				if ok and type(result) == "table" and result.ok then
					selectedFormation = id
					refreshFormationButtons()
				end
			end)
			rowIndex += 1
		end
	end
	local resumeV3 = Instance.new("ImageButton")
	resumeV3.Name = "Reprendre"
	resumeV3.BackgroundTransparency = 1
	resumeV3.AutoButtonColor = false
	resumeV3.Image = UIImages.get("match_btn_primaire_normal") or ""
	resumeV3.ScaleType = Enum.ScaleType.Slice
	resumeV3.SliceCenter = Rect.new(44, 0, 432 - 44, 108)
	resumeV3.Position = UDim2.fromOffset(1200 - 432 - 40, 760 - 108 - 30)
	resumeV3.Size = UDim2.fromOffset(432, 108)
	resumeV3.ZIndex = 33
	resumeV3.Parent = coachV3
	local resumeText = cText("REPRENDRE", 0, 54, 432, 27, resumeV3)
	resumeText.TextXAlignment = Enum.TextXAlignment.Center
	resumeText.TextColor3 = Color3.fromHex("0B1430")
	resumeV3.MouseEnter:Connect(function()
		resumeV3.Image = UIImages.get("match_btn_primaire_survol") or resumeV3.Image
	end)
	resumeV3.MouseLeave:Connect(function()
		resumeV3.Image = UIImages.get("match_btn_primaire_normal") or resumeV3.Image
	end)
	resumeV3.Activated:Connect(resumeMatch)
	-- Le rafraîchissement de la sélection met aussi à jour la v3 (ligne choisie + pions).
	local refreshPaper = refreshFormationButtons
	refreshFormationButtons = function()
		refreshPaper()
		for _, row in formationRows do
			row.image.Image = UIImages.get(
				if row.id == selectedFormation then "match_slot_player_sel" else "match_slot_player"
			) or ""
		end
		drawFormation(selectedFormation)
	end
	local function openCoach(event: { [string]: any })
		selectedFormation = if type(event.formationId) == "string"
			then event.formationId
			else selectedFormation
		refreshFormationButtons()
		local s = event.score or { home = 0, away = 0 }
		coachScore.Text = ("%s  %d – %d  %s"):format(
			home and home.name or "",
			tonumber(s.home) or 0,
			tonumber(s.away) or 0,
			away and away.name or ""
		)
		coachNote.Text = "FORMATION POUR LA 2E MI-TEMPS"
		coachScale.Scale = math.min(1, gui.AbsoluteSize.X * 0.9 / 560, gui.AbsoluteSize.Y * 0.9 / 560)
		coachV3Score.Text = ("%s  %d – %d  %s"):format(
			home and home.name or "",
			tonumber(s.home) or 0,
			tonumber(s.away) or 0,
			away and away.name or ""
		)
		coachV3Scale.Scale = math.min(1, gui.AbsoluteSize.X * 0.92 / 1200, gui.AbsoluteSize.Y * 0.9 / 790)
		coachOverlay.Visible = true
	end
	local function closeCoach()
		coachOverlay.Visible = false
	end

	-- ─── État ──────────────────────────────────────────────────────────────
	local score = { home = 0, away = 0 }
	local finishedCallbacks: { (Outcome) -> () } = {}
	local lastOutcome: Outcome = "loss"

	local function handle(event: { [string]: any })
		local kind = event.type
		if kind == "start" then
			matchId = event.matchId
			home = event.home
			away = event.away
			score = { home = 0, away = 0 }
			endOverlay.Visible = false
			endV3.Visible = false
			closeCoach()
			gui.Enabled = true
		elseif kind == "halftime" then
			if event.coach == true then
				openCoach(event)
			end
		elseif kind == "halftime_end" then
			closeCoach()
		elseif matchId == nil or event.matchId ~= matchId then
			return
		elseif kind == "goal" then
			if type(event.score) == "table" then
				score = event.score
			end
		elseif kind == "end" then
			score = event.score
			lastOutcome = event.outcome
			local rewards = event.rewards
			closeCoach()
			endOverlay.Visible = true
			endV3.Visible = true
			endOverlay.BackgroundTransparency = 0.15 -- assez sombre pour masquer le décor et le personnage derrière
			endBanner.Image = UIImages.get(
				if event.outcome == "win"
					then "match_end_banner_victoire"
					elseif event.outcome == "draw" then "match_end_banner_nul"
					else "match_end_banner_defaite"
			) or ""
			endV3Score.Text = ("%d - %d"):format(score.home, score.away)
			endStory.Visible = event.storyCleared == true
			rewardSlots[1].amount.Text = ("+%d"):format(rewards.prestige)
			rewardSlots[2].amount.Text = ("+%d"):format(rewards.notoriety)
			rewardSlots[3].amount.Text = ("+%d"):format(rewards.xp)
			fitEndV3()
			-- Entrée (spec § 6) : bandeau glissé de −1 000 px (360 ms, Back Out).
			endBanner.Position = UDim2.fromOffset(485 - 1000, 120)
			TweenService:Create(
				endBanner,
				TweenInfo.new(0.36, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.fromOffset(485, 120) }
			):Play()
		end
	end

	MatchEvent.OnClientEvent:Connect(function(event: unknown)
		if type(event) == "table" then
			handle(event :: { [string]: any })
		end
	end)

	local function leaveEnd()
		gui.Enabled = false
		endOverlay.Visible = false
		endV3.Visible = false
		closeCoach()
		matchId = nil
		for _, callback in finishedCallbacks do
			task.spawn(callback, lastOutcome)
		end
	end
	endV3Back.Activated:Connect(leaveEnd)
	endV3Continue.Activated:Connect(leaveEnd)

	return {
		onFinished = function(callback)
			table.insert(finishedCallbacks, callback)
		end,
		isOpen = function()
			return gui.Enabled
		end,
	}
end

return MatchScreen
