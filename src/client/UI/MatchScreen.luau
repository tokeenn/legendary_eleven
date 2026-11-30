--!strict
-- Écran du match rapide (tableau tactique). Affiche les événements envoyés par le serveur
-- et envoie seulement la commande choisie à chaque duel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local QuickMatch = require(Config:WaitForChild("QuickMatch"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local TechniqueCinematic = require(script.Parent.TechniqueCinematic)

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local MatchEvent = Remotes:WaitForChild("MatchEvent") :: RemoteEvent
local MatchChoice = Remotes:WaitForChild("MatchChoice") :: RemoteEvent

local color = Theme.Color
local font = Theme.Font

local DESIGN_W, DESIGN_H = 940, 560
local PITCH_Y, PITCH_H = 74, 280
local TOKEN = 38

-- Positions des 4 joueurs (gardien, puis 3 joueurs de champ) en coordonnées du terrain, équipe à gauche.
local HOME_SPOTS =
	{ Vector2.new(0.06, 0.5), Vector2.new(0.28, 0.25), Vector2.new(0.36, 0.5), Vector2.new(0.28, 0.75) }

local ROLE_SHORT = { GK = "GB", DF = "DÉF", MF = "MIL", FW = "ATT" }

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

local function round(target: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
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

	frame(gui, { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color.board, Active = true })

	local stage = frame(gui, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(DESIGN_W, DESIGN_H),
		BackgroundTransparency = 1,
	})
	local stageScale = Instance.new("UIScale")
	stageScale.Parent = stage
	local function fit()
		local area = gui.AbsoluteSize
		if area.X > 0 then
			stageScale.Scale = math.min(1, area.X * 0.97 / DESIGN_W, area.Y * 0.95 / DESIGN_H)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	-- ─── Tableau de score ──────────────────────────────────────────────────
	local scoreHolder, scoreCard = C.paperCard(stage)
	scoreHolder.AnchorPoint = Vector2.new(0.5, 0)
	scoreHolder.Position = UDim2.new(0.5, 0, 0, 4)
	scoreHolder.Size = UDim2.fromOffset(620, 0)
	C.padding(scoreCard, 14, 6)
	local scoreLine = C.text({
		text = "",
		font = font.display,
		size = 28,
		align = Enum.TextXAlignment.Center,
		parent = scoreCard,
	})
	scoreLine.TextTruncate = Enum.TextTruncate.AtEnd
	scoreLine.TextWrapped = false
	local actionLine = C.text({
		text = "",
		font = font.typewriter,
		size = 12,
		color = color.pencil,
		align = Enum.TextXAlignment.Center,
		parent = scoreCard,
	})
	actionLine.Position = UDim2.fromOffset(0, 34)
	local scoreSpacer = frame(scoreCard, { BackgroundTransparency = 1, Size = UDim2.fromOffset(1, 50) })
	scoreSpacer.Name = "Spacer"

	-- ─── Terrain ───────────────────────────────────────────────────────────
	local pitch = frame(stage, {
		BackgroundColor3 = color.pitch,
		Position = UDim2.fromOffset(20, PITCH_Y),
		Size = UDim2.fromOffset(DESIGN_W - 40, PITCH_H),
	})
	C.stroke(pitch)
	local function chalk(props: { [string]: any })
		local f = frame(pitch, props)
		f.BackgroundColor3 = color.paper
		f.BackgroundTransparency = 0.35
		return f
	end
	chalk({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.new(0, 3, 1, 0),
	})
	for _, side in { 0, 1 } do
		local box = frame(pitch, {
			AnchorPoint = Vector2.new(side, 0.5),
			Position = UDim2.fromScale(side, 0.5),
			Size = UDim2.fromScale(0.13, 0.5),
			BackgroundTransparency = 1,
		})
		C.stroke(box, color.paper, 3).Transparency = 0.35
		chalk({
			AnchorPoint = Vector2.new(side, 0.5),
			Position = UDim2.fromScale(side, 0.5),
			Size = UDim2.new(0, 6, 0.24, 0),
		})
	end
	local centerCircle = frame(pitch, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(90, 90),
		BackgroundTransparency = 1,
	})
	round(centerCircle)
	C.stroke(centerCircle, color.paper, 3).Transparency = 0.35

	type Token = { frame: Frame, label: TextLabel, stroke: UIStroke }
	local function makeToken(home: boolean): Token
		local f = frame(pitch, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(TOKEN, TOKEN),
			BackgroundColor3 = if home then Theme.School.primary else color.ink,
			ZIndex = 3,
		})
		round(f)
		local stroke = C.stroke(f, color.paper, 3)
		local label = C.text({
			text = "",
			font = font.display,
			size = 13,
			color = if home then Theme.School.secondary else color.paper,
			align = Enum.TextXAlignment.Center,
			parent = f,
		})
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromScale(1, 1)
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.ZIndex = 4
		return { frame = f, label = label, stroke = stroke }
	end
	local homeTokens: { Token } = {}
	local awayTokens: { Token } = {}
	for i = 1, 4 do
		homeTokens[i] = makeToken(true)
		awayTokens[i] = makeToken(false)
	end
	local ball = frame(pitch, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = color.white,
		ZIndex = 5,
	})
	round(ball)
	C.stroke(ball, color.ink, 2)

	local function spot(home: boolean, index: number): UDim2
		local p = HOME_SPOTS[index]
		local x = if home then p.X else 1 - p.X
		return UDim2.fromScale(x, p.Y)
	end
	local function moveTo(target: GuiObject, position: UDim2, time: number?)
		TweenService:Create(
			target,
			TweenInfo.new(time or 0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Position = position }
		):Play()
	end
	local function resetFormation()
		for i = 1, 4 do
			moveTo(homeTokens[i].frame, spot(true, i))
			moveTo(awayTokens[i].frame, spot(false, i))
			homeTokens[i].stroke.Color = color.paper
			awayTokens[i].stroke.Color = color.paper
		end
		moveTo(ball, UDim2.fromScale(0.5, 0.5))
	end

	-- Commentaire sous le terrain
	local commentary = C.text({
		text = "",
		font = font.hand,
		size = 22,
		color = color.paper,
		align = Enum.TextXAlignment.Center,
		parent = stage,
	})
	commentary.Position = UDim2.fromOffset(20, PITCH_Y + PITCH_H + 6)
	commentary.Size = UDim2.new(1, -40, 0, 0)

	-- Grand texte (super-technique, BUT !) au-dessus du terrain
	local bigText = C.text({
		text = "",
		font = font.impact,
		size = 64,
		color = color.lightning,
		align = Enum.TextXAlignment.Center,
		parent = stage,
	})
	bigText.AnchorPoint = Vector2.new(0.5, 0.5)
	bigText.Position = UDim2.fromOffset(DESIGN_W / 2, PITCH_Y + PITCH_H / 2)
	bigText.Size = UDim2.fromOffset(DESIGN_W - 80, 0)
	bigText.TextStrokeColor3 = color.ink
	bigText.TextStrokeTransparency = 0
	bigText.Rotation = -4
	bigText.ZIndex = 20
	bigText.Visible = false
	local bigScale = Instance.new("UIScale")
	bigScale.Parent = bigText
	local bigToken = 0
	local function shout(text: string, textColor: Color3?, duration: number?)
		bigToken += 1
		local token = bigToken
		bigText.Text = text
		bigText.TextColor3 = textColor or color.lightning
		bigText.Visible = true
		bigScale.Scale = 2
		TweenService:Create(bigScale, Theme.Tween.slam, { Scale = 1 }):Play()
		task.delay(duration or 1.2, function()
			if token == bigToken then
				bigText.Visible = false
			end
		end)
	end

	-- ─── Panneau de duel ───────────────────────────────────────────────────
	local panelHolder, panel = C.paperCard(stage)
	panelHolder.Position = UDim2.fromOffset(20, PITCH_Y + PITCH_H + 40)
	panelHolder.Size = UDim2.fromOffset(DESIGN_W - 40, 0)
	panel.AutomaticSize = Enum.AutomaticSize.None
	panel.Size = UDim2.fromOffset(DESIGN_W - 40, 160)

	local timer = frame(panel, { BackgroundColor3 = color.lightning, Size = UDim2.new(1, 0, 0, 6) })

	type SideInfo = { name: TextLabel, detail: TextLabel, fp: (number) -> (), mp: (number) -> () }
	local function sideInfo(anchorRight: boolean): SideInfo
		local box = frame(panel, {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(if anchorRight then 1 else 0, 0),
			Position = UDim2.new(if anchorRight then 1 else 0, if anchorRight then -14 else 14, 0, 16),
			Size = UDim2.fromOffset(210, 130),
		})
		C.list(box, 4)
		local name = C.text({ text = "", font = font.display, size = 20, order = 1, parent = box })
		name.TextTruncate = Enum.TextTruncate.AtEnd
		name.TextWrapped = false
		local detail = C.text({
			text = "",
			font = font.typewriter,
			size = 12,
			color = color.pencil,
			order = 2,
			parent = box,
		})
		C.text({ text = "FORME", font = font.label, size = 12, color = color.pencil, order = 3, parent = box })
		local fp = C.meter(box, 4, color.pitch)
		C.text({ text = "MP", font = font.label, size = 12, color = color.pencil, order = 5, parent = box })
		local mp = C.meter(box, 6, Theme.School.primary)
		return { name = name, detail = detail, fp = fp, mp = mp }
	end
	local homeInfo = sideInfo(false)
	local awayInfo = sideInfo(true)

	local commands = frame(panel, {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(420, 136),
	})
	C.list(commands, 6)
	local promptTitle = C.text({
		text = "",
		font = font.label,
		size = 15,
		align = Enum.TextXAlignment.Center,
		order = 1,
		parent = commands,
	})
	local commandRow = frame(
		commands,
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH), LayoutOrder = 2 }
	)
	C.list(commandRow, 8, true)
	local function commandButton(fill: Color3, index: number): TextButton
		local slot = frame(
			commandRow,
			{ BackgroundTransparency = 1, Size = UDim2.new(1 / 3, -6, 1, 0), LayoutOrder = index }
		)
		local face = C.button(slot, "", fill, 1)
		face.TextSize = 15
		face.TextWrapped = true
		C.setEnabled(face, false)
		return face
	end
	local safeButton = commandButton(color.pitch, 1)
	local riskyButton = commandButton(color.signal, 2)
	local techniqueButton = commandButton(color.ink, 3)
	local hint = C.text({
		text = "",
		font = font.hand,
		size = 17,
		color = color.pencil,
		align = Enum.TextXAlignment.Center,
		order = 3,
		parent = commands,
	})

	-- ─── Fin de match ──────────────────────────────────────────────────────
	local endOverlay = frame(gui, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.board,
		BackgroundTransparency = 0.3,
		Visible = false,
		ZIndex = 30,
		Active = true,
	})
	local endColumn = frame(endOverlay, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(400, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	})
	local endScale = Instance.new("UIScale")
	endScale.Parent = endColumn
	local endHolder, endCard = C.paperCard(endColumn)
	C.clip(endHolder)
	C.padding(endCard, 22, 22)
	local endList = C.list(endCard, 10)
	endList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local stampSlot =
		frame(endCard, { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 56), LayoutOrder = 1 })
	local endStamp = C.stamp(stampSlot, 230)
	endStamp.frame.AnchorPoint = Vector2.new(0.5, 0.5)
	endStamp.frame.Position = UDim2.fromScale(0.5, 0.5)
	local endScore = C.text({
		text = "",
		font = font.display,
		size = 26,
		align = Enum.TextXAlignment.Center,
		order = 2,
		parent = endCard,
	})
	local endRewards = C.text({
		text = "",
		font = font.hand,
		size = 22,
		align = Enum.TextXAlignment.Center,
		order = 3,
		parent = endCard,
	})
	local backSlot = frame(
		endCard,
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50 + Theme.BUTTON_DEPTH), LayoutOrder = 4 }
	)
	local backButton = C.button(backSlot, "RETOUR AU BUREAU", color.signal, 1)

	-- ─── État ──────────────────────────────────────────────────────────────
	type PublicPlayer = {
		name: string,
		role: string,
		level: number,
		fp: number,
		maxFp: number,
		mp: number,
		maxMp: number,
	}
	local matchId: string? = nil
	local home: { name: string, players: { PublicPlayer } }? = nil
	local away: { name: string, players: { PublicPlayer } }? = nil
	local score = { home = 0, away = 0 }
	local totalActions = QuickMatch.ACTIONS
	local tutorial = false
	local promptId: number? = nil
	local promptDeadline = 0
	local promptTimeout = QuickMatch.CHOICE_TIMEOUT
	local tipsShown: { [string]: boolean } = {}
	local finishedCallbacks: { (Outcome) -> () } = {}
	local lastOutcome: Outcome = "loss"

	local function refreshScore()
		if home and away then
			scoreLine.Text = ("%s   %d  –  %d   %s"):format(home.name, score.home, score.away, away.name)
		end
	end

	local function showPlayer(info: SideInfo, p: PublicPlayer?)
		if not p then
			info.name.Text = ""
			info.detail.Text = ""
			info.fp(0)
			info.mp(0)
			return
		end
		info.name.Text = p.name
		info.detail.Text = ("%s · NIV. %d"):format(ROLE_SHORT[p.role] or p.role, p.level)
		info.fp(if p.maxFp > 0 then p.fp / p.maxFp else 0)
		info.mp(if p.maxMp > 0 then p.mp / p.maxMp else 0)
	end

	local function setCommandsEnabled(enabled: boolean, techniqueAvailable: boolean?)
		C.setEnabled(safeButton, enabled)
		C.setEnabled(riskyButton, enabled)
		C.setEnabled(techniqueButton, enabled and techniqueAvailable == true)
	end

	local function choose(command: QuickMatch.Command)
		if matchId == nil or promptId == nil then
			return
		end
		MatchChoice:FireServer(matchId, promptId, command)
		promptId = nil
		setCommandsEnabled(false)
		hint.Text = "Ordre donné !"
	end
	safeButton.Activated:Connect(function()
		if safeButton.Active then
			choose("safe")
		end
	end)
	riskyButton.Activated:Connect(function()
		if riskyButton.Active then
			choose("risky")
		end
	end)
	techniqueButton.Activated:Connect(function()
		if techniqueButton.Active then
			choose("technique")
		end
	end)

	RunService.RenderStepped:Connect(function()
		if promptId ~= nil then
			local left = math.max(0, promptDeadline - os.clock())
			timer.Size = UDim2.new(left / promptTimeout, 0, 0, 6)
		end
	end)

	local KIND_TEXT = {
		Dribble = "DRIBBLE",
		Shot = "TIR",
		Block = "DÉFENSE",
		Catch = "ARRÊT",
	}

	local function handle(event: { [string]: any })
		local kind = event.type
		if kind == "start" then
			matchId = event.matchId
			home = event.home
			away = event.away
			score = { home = 0, away = 0 }
			totalActions = event.actions
			tutorial = event.tutorial == true
			for i = 1, 4 do
				local hp = home and home.players[i]
				local ap = away and away.players[i]
				homeTokens[i].label.Text = if hp then ROLE_SHORT[hp.role] or "" else ""
				awayTokens[i].label.Text = if ap then ROLE_SHORT[ap.role] or "" else ""
				homeTokens[i].frame.BackgroundColor3 = Theme.School.primary
				homeTokens[i].label.TextColor3 = Theme.School.secondary
			end
			refreshScore()
			actionLine.Text = "COUP D'ENVOI"
			commentary.Text = "Coup d'envoi ! Tes joueurs attendent tes ordres, coach."
			promptTitle.Text = ""
			hint.Text = ""
			setCommandsEnabled(false)
			showPlayer(homeInfo, nil)
			showPlayer(awayInfo, nil)
			endOverlay.Visible = false
			resetFormation()
			gui.Enabled = true
			fit()
			shout("COUP D'ENVOI !", color.paper, 1.4)
		elseif matchId == nil or event.matchId ~= matchId then
			return
		elseif kind == "phase" then
			local attacking = event.attackingSide == "home"
			actionLine.Text = if event.action > totalActions
				then "TEMPS ADDITIONNEL"
				else ("ACTION %d / %d"):format(event.action, totalActions)
			if not event.shot then
				resetFormation()
			end
			local homeP = home and home.players[event.home]
			local awayP = away and away.players[event.away]
			showPlayer(homeInfo, homeP)
			showPlayer(awayInfo, awayP)
			local carrierToken = if attacking then homeTokens[event.home] else awayTokens[event.away]
			local markerToken = if attacking then awayTokens[event.away] else homeTokens[event.home]
			carrierToken.stroke.Color = color.lightning
			markerToken.stroke.Color = color.lightning
			if event.shot then
				local goalX = if attacking then 0.84 else 0.16
				moveTo(carrierToken.frame, UDim2.fromScale(goalX, 0.5))
				moveTo(ball, UDim2.fromScale(goalX + (if attacking then 0.03 else -0.03), 0.5))
				commentary.Text = ("%s arrive face au gardien !"):format(
					if attacking then (homeP and homeP.name or "") else (awayP and awayP.name or "")
				)
			else
				local duelX = if attacking then 0.6 else 0.4
				moveTo(carrierToken.frame, UDim2.fromScale(duelX - (if attacking then 0.04 else -0.04), 0.5))
				moveTo(markerToken.frame, UDim2.fromScale(duelX + (if attacking then 0.04 else -0.04), 0.5))
				moveTo(ball, UDim2.fromScale(duelX - (if attacking then 0.015 else -0.015), 0.55))
				commentary.Text = if attacking
					then "Ton équipe attaque !"
					else "L'adversaire attaque, défends !"
			end
		elseif kind == "prompt" then
			promptId = event.promptId
			promptTimeout = event.timeout
			promptDeadline = os.clock() + event.timeout
			promptTitle.Text = ("%s — CHOISIS L'ACTION"):format(KIND_TEXT[event.kind] or "")
			safeButton.Text = event.labels.safe
			riskyButton.Text = event.labels.risky
			local technique = event.technique
			techniqueButton.Text = if technique
				then ("%s\n%d MP"):format(string.upper(technique.name), technique.mpCost)
				else "AUCUNE SUPER-TECHNIQUE"
			setCommandsEnabled(true, technique ~= nil and technique.available)
			-- Tutoriel : la manager explique les trois choix au premier duel.
			if tutorial and not tipsShown.commands then
				tipsShown.commands = true
				hint.Text = "Lina : vert = sûr · orange = risqué · noir = super-technique (MP) !"
			else
				hint.Text = QuickMatch.HINTS.safe
			end
		elseif kind == "duel" then
			promptId = nil
			setCommandsEnabled(false)
			timer.Size = UDim2.new(0, 0, 0, 6)
			if home and away then
				local hp = home.players[event.home]
				local ap = away.players[event.away]
				hp.fp, hp.mp = event.homeState.fp, event.homeState.mp
				ap.fp, ap.mp = event.awayState.fp, event.awayState.mp
				showPlayer(homeInfo, hp)
				showPlayer(awayInfo, ap)
			end
			local homeStrike, awayStrike = event.homeStrike, event.awayStrike
			-- Super-technique : cinématique cut-in (Config/TechniqueFX), côté de l'équipe qui la lance.
			local usedBy = if homeStrike.technique then "home" elseif awayStrike.technique then "away" else nil
			if usedBy then
				local s = if usedBy == "home" then homeStrike else awayStrike
				local team = if usedBy == "home" then home else away
				local player = if team
					then team.players[if usedBy == "home" then event.home else event.away]
					else nil
				task.spawn(TechniqueCinematic.play, gui, {
					techniqueId = s.techniqueId,
					techniqueName = s.technique,
					playerName = if player then player.name else nil,
					side = usedBy,
				})
			end
			local won = event.winner == "home"
			local detail = ("%d contre %d"):format(homeStrike.value, awayStrike.value)
			if homeStrike.failed then
				detail ..= " · action ratée !"
			end
			commentary.Text = (if won then "Duel gagné ! " else "Duel perdu… ") .. detail
			hint.Text = ""
		elseif kind == "goal" then
			score = event.score
			refreshScore()
			local homeGoal = event.side == "home"
			moveTo(ball, UDim2.fromScale(if homeGoal then 0.995 else 0.005, 0.5), 0.3)
			shout(
				if homeGoal then "BUUUT !" else "BUT ADVERSE…",
				if homeGoal then color.lightning else color.paper,
				2
			)
			commentary.Text = if homeGoal
				then "Quel but ! Le public se lève !"
				else "L'adversaire marque. On ne lâche rien !"
		elseif kind == "end" then
			score = event.score
			refreshScore()
			lastOutcome = event.outcome
			local labels = {
				win = { "VICTOIRE", color.pitch },
				draw = { "MATCH NUL", color.pencil },
				loss = { "DÉFAITE", color.stampRed },
			}
			local entry = labels[event.outcome] or labels.loss
			endStamp.set(entry[1], entry[2])
			endScore.Text = ("%s %d – %d %s"):format(
				home and home.name or "",
				score.home,
				score.away,
				away and away.name or ""
			)
			local rewards = event.rewards
			endRewards.Text = ("+%d Prestige · +%d Notoriété\n+%d XP pour tes titulaires%s"):format(
				rewards.prestige,
				rewards.notoriety,
				rewards.xp,
				if rewards.levelUps > 0 then ("\n%d niveau(x) gagné(s) !"):format(rewards.levelUps) else ""
			)
			endOverlay.Visible = true
			C.popIn(endHolder)
			task.delay(0.3, function()
				endStamp.slam()
			end)
			local area = gui.AbsoluteSize
			endScale.Scale = math.min(1, area.Y * 0.9 / 420)
		end
	end

	MatchEvent.OnClientEvent:Connect(function(event: unknown)
		if type(event) == "table" then
			handle(event :: { [string]: any })
		end
	end)

	backButton.Activated:Connect(function()
		gui.Enabled = false
		endOverlay.Visible = false
		matchId = nil
		for _, callback in finishedCallbacks do
			task.spawn(callback, lastOutcome)
		end
	end)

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
