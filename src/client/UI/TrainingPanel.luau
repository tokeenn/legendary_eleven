--!strict
-- TRAIN-001 : panneau d'atelier des Tilleuls (maquette Arene_Atelier.png).
-- • 7 onglets (une stat), joueur choisi parmi l'effectif (PlayerTile), séance de Config/Training, gain estimé,
--   plafond d'entraînement, séances en cours et créneaux, bouton cyan « LANCER L'ATELIER » et bouton jaune
--   « ×2 VITESSE » (gamepass Entraînement Express).
-- • Le panneau ne décide de rien : le serveur (TrainingService) revalide lieu, proximité, appartenance et créneaux.
-- • La partie stats (`trained[stat]`) n'est pas encore branchée : le gain affiché est l'XP.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ClubName = require(Shared:WaitForChild("ClubName"))
local Config = Shared:WaitForChild("Config")
local Monetization = require(Config:WaitForChild("Monetization"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local PlayerStats = require(Config:WaitForChild("PlayerStats"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Training = require(Config:WaitForChild("Training"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))
local Coach = require(Shared:WaitForChild("Coach"))
local Progression = require(Shared:WaitForChild("Progression"))
local Squad = require(Shared:WaitForChild("Squad"))

local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local StartTraining = Remotes:WaitForChild("StartTraining") :: RemoteFunction
local PromptPurchase = Remotes:WaitForChild("PromptPurchase") :: RemoteFunction

local UI = script.Parent
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))
local Layout = require(UI:WaitForChild("Layout"))
local PlayerTile = require(UI:WaitForChild("PlayerTile"))
local MatchAnims = require(Config:WaitForChild("MatchAnims"))
local MatchRig = require(script.Parent.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))
local MatchAnimator = require(script.Parent.Parent:WaitForChild("Match"):WaitForChild("MatchAnimator"))

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local PANEL_W, PANEL_H = 1120, 560
local TAB_W, TAB_H, TAB_GAP = 148, 74, 8
local SESSION_IDS = { "short", "standard", "camp" }
local SESSION_LABEL = { short = "5 MIN", standard = "30 MIN", camp = "2 H" }

local ERRORS: { [string]: string } = {
	cooldown = "Doucement, coach !",
	invalid = "Requête invalide.",
	not_at_drill = "Approche-toi de l'atelier pour lancer la séance.",
	locked = "L'entraînement automatique s'ouvre avec la quête des ateliers.",
	no_slot = "Tous les créneaux d'entraînement sont occupés.",
	player_busy = "Ce joueur est déjà en séance.",
	max_level = "Ce joueur est au niveau maximum de sa rareté.",
	not_loaded = "Chargement du dossier…",
	no_prestige = "Pas assez de Prestige pour cette séance.",
	product_unavailable = "Ce gamepass n'est pas encore disponible.",
}

export type Options = {
	getRoster: () -> { any },
	notify: ((message: string, isError: boolean?) -> ())?,
	onClosed: (() -> ())?,
	onRoster: ((list: { any }) -> ())?, -- effectif récupéré (noms au-dessus des ateliers)
}

export type Controller = {
	open: (drillId: string) -> (),
	close: () -> (),
	isOpen: () -> boolean,
	setProfile: (profile: any) -> (),
	onClosed: (fn: () -> ()) -> (),
}

local TrainingPanel = {}

local function frame(parent: Instance, props: { [string]: any }): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	for key, value in props do
		(f :: any)[key] = value
	end
	f.Parent = parent
	return f
end

local function staticText(
	parent: Instance,
	value: string,
	fontFace: Font,
	size: number,
	tint: Color3,
	position: UDim2,
	box: UDim2,
	align: Enum.TextXAlignment?
): TextLabel
	local label = C.text({
		text = value,
		font = fontFace,
		size = size,
		color = tint,
		parent = parent,
		align = align,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Position = position
	label.Size = box
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextWrapped = false
	return label
end

local function formatTime(seconds: number): string
	local total = math.max(0, math.floor(seconds + 0.5))
	return ("%02d:%02d"):format(total // 60, total % 60)
end

function TrainingPanel.mount(playerGui: PlayerGui, opts: Options): Controller
	local gui = Instance.new("ScreenGui")
	gui.Name = "TrainingPanel"
	gui.DisplayOrder = 46
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = playerGui
	local L = Layout.attach(gui, { compactBelow = 1180 })
	L.background.BackgroundColor3 = color.abyss
	L.background.BackgroundTransparency = 1

	-- Fonctions utilisées par les boutons construits plus bas (déclarées avant pour que les fermetures les voient).
	local refreshAll: () -> ()
	local refreshSelected: () -> ()
	local refreshLaunch: () -> ()
	local openRoster: () -> ()
	local launchSession: () -> ()
	local promptSpeed: () -> ()
	local controller: Controller
	controller = {} :: Controller

	-- État (déclaré avant l'interface : les boutons construits plus bas capturent ces variables).
	local profile: any = nil
	local roster: { any } = {}
	local rosterById: { [string]: any } = {}
	local selectedDrill: TrainingDrills.Drill? = nil
	local selectedUid: string? = nil
	local selectedSessionId = "standard"
	local opened = false
	local tiles: { any } = {}
	local previewKey = ""
	local previewAnim: MatchAnimator.MatchAnimator? = nil

	local panel = frame(L.groups.TopCenter, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 54),
		Size = UDim2.fromOffset(PANEL_W, PANEL_H),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.04,
	})
	C.corner(panel, 14)
	C.stroke(panel, color.nightLight, 2)

	-- ─── En-tête ────────────────────────────────────────────────────────────
	local header = C.ribbon(panel, Vector2.new(410, 52), color.orange, 24)
	header.frame.Position = UDim2.fromOffset(18, 10)
	header.set("ENTRAÎNEMENT")
	staticText(
		panel,
		"COLLÈGE DES TILLEULS · 7 ATELIERS",
		font.uiBold,
		13,
		color.dim,
		UDim2.fromOffset(444, 12),
		UDim2.fromOffset(420, 20)
	)
	local close = C.closeButton(panel)
	close.Position = UDim2.fromOffset(PANEL_W - 58, 12)
	close.Activated:Connect(function()
		controller.close()
	end)

	-- ─── Onglets des 7 stats ────────────────────────────────────────────────
	local tabs: { [string]: { button: TextButton, label: TextLabel, stroke: UIStroke } } = {}
	local tabY = 76
	for index, stat in PlayerStats.ORDER do
		local drill = TrainingDrills.BY_STAT[stat]
		if drill then
			local button = Instance.new("TextButton")
			button.Name = "Tab_" .. stat
			button.Text = ""
			button.AutoButtonColor = false
			button.BorderSizePixel = 0
			button.BackgroundColor3 = color.night
			button.BackgroundTransparency = 0.25
			button.Position = UDim2.fromOffset(18 + (index - 1) * (TAB_W + TAB_GAP), tabY)
			button.Size = UDim2.fromOffset(TAB_W, TAB_H)
			button.Parent = panel
			C.corner(button, 6)
			local stroke = C.stroke(button, drill.color, 1.5)
			stroke.Transparency = 0.55
			local icon = C.icon(button, drill.icon, 30, {
				position = UDim2.fromOffset((TAB_W - 30) / 2, 8),
			})
			icon.ZIndex = 2
			local label = staticText(
				button,
				ClubName.upper(PlayerStats.DISPLAY_NAME[stat]),
				font.uiBold,
				11,
				color.white,
				UDim2.fromOffset(4, 44),
				UDim2.fromOffset(TAB_W - 8, 22),
				Enum.TextXAlignment.Center
			)
			label.ZIndex = 2
			tabs[stat] = { button = button, label = label, stroke = stroke }
			button.Activated:Connect(function()
				if selectedDrill and selectedDrill.stat == stat then
					return
				end
				selectedDrill = drill
				refreshAll()
			end)
		end
	end

	-- ─── Carte du joueur (gauche) ───────────────────────────────────────────
	local leftCard = frame(panel, {
		Position = UDim2.fromOffset(18, 164),
		Size = UDim2.fromOffset(300, 314),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.2,
	})
	C.corner(leftCard, 10)
	C.stroke(leftCard, color.nightLight, 1.5)

	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.BackgroundColor3 = color.nightLight
	viewport.BackgroundTransparency = 0.15
	viewport.Position = UDim2.fromOffset(10, 10)
	viewport.Size = UDim2.fromOffset(280, 182)
	viewport.Ambient = Color3.fromRGB(180, 190, 210)
	viewport.LightColor = Color3.fromRGB(255, 245, 230)
	viewport.LightDirection = Vector3.new(-0.4, -1, -0.6)
	viewport.Parent = leftCard
	C.corner(viewport, 8)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local previewCamera = Instance.new("Camera")
	previewCamera.FieldOfView = 35
	previewCamera.Parent = viewport
	previewCamera.CFrame = CFrame.lookAt(Vector3.new(0, 0.3, 11), Vector3.new(0, -0.2, 0))
	viewport.CurrentCamera = previewCamera

	local playerName = staticText(
		leftCard,
		"—",
		font.title,
		20,
		color.white,
		UDim2.fromOffset(12, 200),
		UDim2.fromOffset(276, 26),
		Enum.TextXAlignment.Center
	)
	local playerMeta = staticText(
		leftCard,
		"",
		font.uiBold,
		12,
		color.dim,
		UDim2.fromOffset(12, 226),
		UDim2.fromOffset(276, 20),
		Enum.TextXAlignment.Center
	)
	local changeButton = C.button(leftCard, "CHANGER DE JOUEUR", color.nightLight, 1)
	local changeHolder = changeButton.Parent :: Frame
	changeHolder.Position = UDim2.fromOffset(10, 262)
	changeHolder.Size = UDim2.fromOffset(280, 44)
	changeButton.Activated:Connect(function()
		openRoster()
	end)

	-- ─── Carte de l'atelier (centre) ────────────────────────────────────────
	local centerCard = frame(panel, {
		Position = UDim2.fromOffset(330, 164),
		Size = UDim2.fromOffset(520, 314),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.2,
	})
	C.corner(centerCard, 10)
	C.stroke(centerCard, color.nightLight, 1.5)

	local drillRibbon = C.ribbon(centerCard, Vector2.new(500, 44), color.orange, 20)
	drillRibbon.frame.Position = UDim2.fromOffset(10, 10)
	drillRibbon.set("ATELIER")

	local description = staticText(
		centerCard,
		"",
		font.body,
		14,
		color.dim,
		UDim2.fromOffset(20, 62),
		UDim2.fromOffset(480, 36)
	)
	description.TextWrapped = true
	description.TextYAlignment = Enum.TextYAlignment.Top

	local rows = frame(centerCard, {
		Position = UDim2.fromOffset(20, 102),
		Size = UDim2.fromOffset(480, 200),
		BackgroundTransparency = 1,
	})

	local function row(y: number, title: string): (Frame, TextLabel)
		local rowFrame = frame(rows, {
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.fromOffset(480, 36),
			BackgroundColor3 = color.nightLight,
			BackgroundTransparency = 0.35,
		})
		C.corner(rowFrame, 4)
		staticText(
			rowFrame,
			ClubName.upper(title),
			font.uiBold,
			12,
			color.dim,
			UDim2.fromOffset(12, 0),
			UDim2.fromOffset(250, 36)
		)
		local value = staticText(
			rowFrame,
			"",
			font.uiBold,
			13,
			color.white,
			UDim2.fromOffset(250, 0),
			UDim2.fromOffset(218, 36),
			Enum.TextXAlignment.Right
		)
		return rowFrame, value
	end

	local _, statValue = row(0, "Stat travaillée")
	local durationRow = row(38, "Durée")
	local _, gainValue = row(76, "Gain")
	local _, offlineValue = row(114, "Continue hors ligne")
	local capRow, capValue = row(152, "Plafond d'entraînement")
	offlineValue.Text = "OUI"
	offlineValue.TextColor3 = color.cyan

	local sessionButtons: { [string]: TextButton } = {}
	for index, sessionId in SESSION_IDS do
		local session = Training.BY_ID[sessionId]
		if session then
			local button = Instance.new("TextButton")
			button.Name = "Session_" .. sessionId
			button.Text = SESSION_LABEL[sessionId] or ClubName.upper(session.displayName)
			button.FontFace = font.uiBold
			button.TextSize = 11
			button.TextColor3 = color.white
			button.AutoButtonColor = false
			button.BorderSizePixel = 0
			button.BackgroundColor3 = color.nightLight
			button.Size = UDim2.fromOffset(70, 26)
			button.Position = UDim2.fromOffset(250 + (index - 1) * 74, 5)
			button.Parent = durationRow
			C.corner(button, 4)
			sessionButtons[sessionId] = button
			button.Activated:Connect(function()
				selectedSessionId = sessionId
				refreshSelected()
			end)
		end
	end

	local capBack = frame(capRow, {
		Position = UDim2.fromOffset(12, 27),
		Size = UDim2.fromOffset(456, 5),
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = 0.15,
	})
	C.corner(capBack, 2)
	local capFill = frame(capBack, {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = color.orange,
	})
	C.corner(capFill, 2)

	-- ─── Séances en cours (droite) ──────────────────────────────────────────
	local rightCard = frame(panel, {
		Position = UDim2.fromOffset(862, 164),
		Size = UDim2.fromOffset(240, 314),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.2,
	})
	C.corner(rightCard, 10)
	C.stroke(rightCard, color.nightLight, 1.5)
	staticText(
		rightCard,
		"EN COURS",
		font.uiBold,
		16,
		color.white,
		UDim2.fromOffset(14, 10),
		UDim2.fromOffset(212, 24)
	)
	local headerRule = frame(rightCard, {
		Position = UDim2.fromOffset(14, 36),
		Size = UDim2.fromOffset(212, 2),
		BackgroundColor3 = color.orange,
	})
	C.corner(headerRule, 1)

	local sessionScroll = Instance.new("ScrollingFrame")
	sessionScroll.BackgroundTransparency = 1
	sessionScroll.BorderSizePixel = 0
	sessionScroll.Position = UDim2.fromOffset(10, 44)
	sessionScroll.Size = UDim2.fromOffset(220, 218)
	sessionScroll.ScrollBarThickness = 3
	sessionScroll.ScrollBarImageColor3 = color.cyan
	sessionScroll.CanvasSize = UDim2.new()
	sessionScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	sessionScroll.Parent = rightCard
	local sessionLayout = Instance.new("UIListLayout")
	sessionLayout.Padding = UDim.new(0, 6)
	sessionLayout.Parent = sessionScroll

	local slotsLabel = staticText(
		rightCard,
		"0 / " .. Training.BASE_SLOTS .. " CRÉNEAUX",
		font.uiBold,
		13,
		color.cyan,
		UDim2.fromOffset(14, 274),
		UDim2.fromOffset(212, 24),
		Enum.TextXAlignment.Center
	)

	-- ─── Boutons d'action ───────────────────────────────────────────────────
	local launch = C.button(panel, "LANCER L'ATELIER", color.cyan, 40)
	local launchHolder = launch.Parent :: Frame
	launchHolder.Position = UDim2.fromOffset(330, 490)
	launchHolder.Size = UDim2.fromOffset(520, 50)
	launch.Activated:Connect(function()
		launchSession()
	end)

	local speed = C.button(panel, "×2 VITESSE", color.yellow, 41)
	local speedHolder = speed.Parent :: Frame
	speedHolder.Position = UDim2.fromOffset(862, 490)
	speedHolder.Size = UDim2.fromOffset(240, 50)
	speed.TextSize = 18
	staticText(
		panel,
		"GAMEPASS",
		font.uiBold,
		10,
		color.night,
		UDim2.fromOffset(862, 526),
		UDim2.fromOffset(240, 12),
		Enum.TextXAlignment.Center
	)
	speed.Activated:Connect(function()
		promptSpeed()
	end)

	-- Message d'erreur / confirmation visible par-dessus le voile (le toast du HUD est derrière le panneau).
	local statusLabel = staticText(
		panel,
		"",
		font.uiBold,
		12,
		color.yellow,
		UDim2.fromOffset(330, 544),
		UDim2.fromOffset(772, 14),
		Enum.TextXAlignment.Center
	)
	local statusToken = 0

	-- ─── Choix du joueur (sur-couche) ───────────────────────────────────────
	local rosterOverlay = frame(panel, {
		Position = UDim2.fromOffset(0, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color.abyss,
		BackgroundTransparency = 0.25,
		Visible = false,
		ZIndex = 20,
	})
	local rosterCard = frame(rosterOverlay, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(780, 440),
		BackgroundColor3 = color.night,
		BackgroundTransparency = 0.02,
		ZIndex = 21,
	})
	C.corner(rosterCard, 12)
	C.stroke(rosterCard, color.cyan, 2)
	local rosterTitle = C.ribbon(rosterCard, Vector2.new(420, 46), color.cyan, 20)
	rosterTitle.frame.Position = UDim2.fromOffset(18, 12)
	rosterTitle.set("CHOISIR UN JOUEUR")
	local rosterClose = C.closeButton(rosterCard)
	rosterClose.Position = UDim2.fromOffset(720, 12)
	rosterClose.ZIndex = 22
	rosterClose.Activated:Connect(function()
		rosterOverlay.Visible = false
	end)
	local rosterScroll = Instance.new("ScrollingFrame")
	rosterScroll.BackgroundTransparency = 1
	rosterScroll.BorderSizePixel = 0
	rosterScroll.Position = UDim2.fromOffset(18, 72)
	rosterScroll.Size = UDim2.fromOffset(744, 348)
	rosterScroll.ScrollBarThickness = 4
	rosterScroll.ScrollBarImageColor3 = color.cyan
	rosterScroll.CanvasSize = UDim2.new()
	rosterScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	rosterScroll.ZIndex = 21
	rosterScroll.Parent = rosterCard
	local rosterGrid = Instance.new("UIGridLayout")
	rosterGrid.CellSize = UDim2.fromOffset(PlayerTile.WIDTH, PlayerTile.HEIGHT)
	rosterGrid.CellPadding = UDim2.fromOffset(10, 10)
	rosterGrid.SortOrder = Enum.SortOrder.LayoutOrder
	rosterGrid.Parent = rosterScroll
	local rosterEmpty = staticText(
		rosterCard,
		"Chargement de l'effectif…",
		font.body,
		15,
		color.dim,
		UDim2.fromOffset(18, 200),
		UDim2.fromOffset(744, 30),
		Enum.TextXAlignment.Center
	)
	rosterEmpty.ZIndex = 21

	local function notify(message: string, isError: boolean?)
		statusLabel.Text = message
		statusLabel.TextColor3 = if isError then color.orange else color.cyan
		statusToken += 1
		local token = statusToken
		task.delay(4, function()
			if statusToken == token then
				statusLabel.Text = ""
			end
		end)
		if opts.notify then
			opts.notify(message, isError)
		end
	end

	local function busyUids(): { [string]: boolean }
		local set: { [string]: boolean } = {}
		if type(profile) == "table" and type(profile.training) == "table" then
			for _, session in profile.training do
				if type(session) == "table" and type(session.uid) == "string" then
					set[session.uid] = true
				end
			end
		end
		return set
	end

	local function selectedRaw(): any?
		if selectedUid == nil then
			return nil
		end
		return rosterById[selectedUid]
	end

	local function selectedDefinition(): any?
		local raw = selectedRaw()
		return if raw then PlayerCatalog.get(raw.playerId) else nil
	end

	local function trainingSummary(): (number, number)
		local raw = selectedRaw()
		local def = selectedDefinition()
		if not raw or not def then
			return 0, 0
		end
		local used = 0
		if type(raw.trained) == "table" then
			for _, value in raw.trained do
				if type(value) == "number" then
					used += value
				end
			end
		end
		return used, Rarities.INFO[def.rarity].trainingCap
	end

	local function gainOf(): (number, number)
		local session = Training.BY_ID[selectedSessionId]
		if not session then
			return 0, 0
		end
		local coach = if type(profile) == "table"
			then Coach.compute(profile.schoolId, profile.surnameId)
			else Coach.compute(nil, nil)
		local duration, xp = Progression.trainingResult(session, {
			facilityLevel = coach.facilityLevel,
			coachTraining = coach.stats.training,
			coachTimeMultiplier = coach.trainingTimeMultiplier,
			passTimeMultiplier = 1, -- Entraînement Express : inconnu côté client (le serveur applique le vrai)
			xpMultiplier = 1,
		})
		return duration, xp
	end

	local function renderPreview()
		local def = selectedDefinition()
		if not def then
			previewKey = ""
			if previewAnim then
				previewAnim.destroy()
				previewAnim = nil
			end
			for _, child in world:GetChildren() do
				child:Destroy()
			end
			return
		end
		local key = (selectedDrill and selectedDrill.id or "") .. ":" .. def.id
		if key == previewKey then
			return
		end
		previewKey = key
		if previewAnim then
			previewAnim.destroy()
			previewAnim = nil
		end
		for _, child in world:GetChildren() do
			child:Destroy()
		end
		local shirt = if selectedDrill then selectedDrill.color else color.cyan
		local model = MatchRig.build(
			{ shirt = shirt, shorts = Color3.fromHex("101A33") },
			"TrainingPreview",
			MatchAnims.RIG
		)
		model.Parent = world
		if model.PrimaryPart then
			model:PivotTo(CFrame.new(0, 0, 0))
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
			previewAnim = MatchAnimator.new(model)
			previewAnim.play("Idle")
		end
	end

	local function refreshTabs()
		for stat, entry in tabs do
			local drill = TrainingDrills.BY_STAT[stat]
			local selected = selectedDrill ~= nil and selectedDrill.stat == stat
			entry.button.BackgroundColor3 = if selected and drill then drill.color else color.night
			entry.button.BackgroundTransparency = if selected then 0 else 0.25
			entry.label.TextColor3 = if selected then color.night else color.white
			entry.stroke.Transparency = if selected then 0 else 0.55
		end
	end

	refreshSelected = function()
		local drill = selectedDrill
		if not drill then
			return
		end
		drillRibbon.set("ATELIER " .. PlayerStats.DISPLAY_NAME[drill.stat], drill.color)
		description.Text = drill.description
		statValue.Text = ClubName.upper(PlayerStats.DISPLAY_NAME[drill.stat])
		statValue.TextColor3 = drill.color

		for sessionId, button in sessionButtons do
			local selected = sessionId == selectedSessionId
			button.BackgroundColor3 = if selected then drill.color else color.nightLight
			button.TextColor3 = if selected then color.night else color.white
		end

		local duration, xp = gainOf()
		local minutes = math.max(1, math.floor(duration / 60 + 0.5))
		local durationText = if minutes >= 120
			then ("%d H"):format(minutes // 60)
			else ("%d MIN"):format(minutes)
		-- DATA-002 : la séance crédite la stat de l'atelier (plafonnée par CharacterStats / Rarities.trainingCap).
		-- « ≈ » : l'Entraînement Express (gamepass) raccourcit la séance côté serveur.
		local session = Training.BY_ID[selectedSessionId]
		local statText = if session and session.statPoints > 0
			then (" · +%d %s"):format(
				session.statPoints,
				ClubName.upper(PlayerStats.DISPLAY_NAME[drill.stat])
			)
			else ""
		gainValue.Text = ("+%d XP%s · ≈ %s"):format(xp, statText, durationText)
		gainValue.TextColor3 = color.orange
		local chosen = Training.BY_ID[selectedSessionId]
		launch.Text = if chosen
			then ("LANCER L'ATELIER · %s ◆"):format(C.thousands(chosen.pricePrestige))
			else "LANCER L'ATELIER"

		local used, cap = trainingSummary()
		capValue.Text = if cap > 0 then ("%d / %d"):format(used, cap) else "—"
		capFill.Size = UDim2.fromScale(if cap > 0 then math.clamp(used / cap, 0, 1) else 0, 1)

		local def = selectedDefinition()
		local raw = selectedRaw()
		if def and raw then
			playerName.Text = ClubName.upper(def.displayName)
			playerMeta.Text = ("%s · NIV. %d · %s"):format(
				def.role,
				math.floor(tonumber(raw.level) or 1),
				ClubName.upper(Theme.RARITY_NAME[def.rarity])
			)
			playerMeta.TextColor3 = Theme.rarityInk(def.rarity)
		else
			playerName.Text = "AUCUN JOUEUR"
			playerMeta.Text = "Choisis un joueur de ton effectif."
			playerMeta.TextColor3 = color.dim
		end
		renderPreview()
		refreshTabs()
		refreshLaunch()
	end

	local function refreshSessions()
		for _, child in sessionScroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local training = if type(profile) == "table" and type(profile.training) == "table"
			then profile.training
			else {}
		local now = workspace:GetServerTimeNow()
		local busy = busyUids()
		if #training == 0 then
			staticText(
				sessionScroll,
				"Aucune séance en cours.",
				font.body,
				13,
				color.dim,
				UDim2.fromOffset(0, 8),
				UDim2.fromOffset(212, 24),
				Enum.TextXAlignment.Center
			)
		else
			for index, session in training do
				if type(session) == "table" then
					local drill = TrainingDrills.get(session.drillId)
					local rowFrame = frame(sessionScroll, {
						Size = UDim2.fromOffset(212, 48),
						BackgroundColor3 = color.nightLight,
						BackgroundTransparency = 0.35,
						LayoutOrder = index,
					})
					C.corner(rowFrame, 4)
					local raw = if type(session.uid) == "string" then rosterById[session.uid] else nil
					local def = if raw then PlayerCatalog.get(raw.playerId) else nil
					staticText(
						rowFrame,
						ClubName.upper(if def then def.displayName else "Joueur"),
						font.uiBold,
						12,
						color.white,
						UDim2.fromOffset(8, 4),
						UDim2.fromOffset(140, 18)
					)
					staticText(
						rowFrame,
						ClubName.upper(if drill then PlayerStats.DISPLAY_NAME[drill.stat] else "—"),
						font.uiBold,
						10,
						if drill then drill.color else color.dim,
						UDim2.fromOffset(8, 22),
						UDim2.fromOffset(140, 16)
					)
					staticText(
						rowFrame,
						formatTime((tonumber(session.endsAt) or now) - now),
						font.title,
						15,
						if drill then drill.color else color.cyan,
						UDim2.fromOffset(146, 4),
						UDim2.fromOffset(58, 40),
						Enum.TextXAlignment.Right
					)
				end
			end
		end
		local slots = if type(profile) == "table" and type(profile.trainingSlots) == "number"
			then profile.trainingSlots
			else Training.BASE_SLOTS
		slotsLabel.Text = ("%d / %d CRÉNEAUX"):format(#training, slots)
		slotsLabel.TextColor3 = if #training >= slots then color.orange else color.cyan
		refreshLaunch()
		-- Les joueurs déjà en séance ne peuvent pas être choisis.
		for _, tile in tiles do
			local content = tile.button:GetAttribute("Uid")
			if type(content) == "string" then
				tile.setTag(if busy[content] then "EN SÉANCE" else nil)
			end
		end
	end

	local function canLaunch(): boolean
		local uid = selectedUid
		if uid == nil or selectedDrill == nil then
			return false
		end
		local training = if type(profile) == "table" and type(profile.training) == "table"
			then profile.training
			else {}
		local slots = if type(profile) == "table" and type(profile.trainingSlots) == "number"
			then profile.trainingSlots
			else Training.BASE_SLOTS
		if #training >= slots then
			return false
		end
		local raw = selectedRaw()
		local def = selectedDefinition()
		local session = Training.BY_ID[selectedSessionId]
		if not raw or not def or not session then
			return false
		end
		local prestige = if type(profile) == "table" and type(profile.prestige) == "number"
			then profile.prestige
			else 0
		return (tonumber(raw.level) or 1) < Progression.maxLevel(def.rarity)
			and prestige >= session.pricePrestige
			and not busyUids()[uid]
	end

	refreshLaunch = function()
		C.setEnabled(launch, canLaunch())
	end

	refreshAll = function()
		refreshSelected()
		refreshSessions()
		refreshLaunch()
	end

	openRoster = function()
		rosterOverlay.Visible = true
		rosterEmpty.Visible = #roster == 0
		for _, tile in tiles do
			tile.button:Destroy()
		end
		table.clear(tiles)
		local busy = busyUids()
		for index, raw in roster do
			if type(raw) == "table" and type(raw.playerId) == "string" then
				local def = PlayerCatalog.get(raw.playerId)
				if def then
					local tile = PlayerTile.new(rosterScroll, index)
					tile.button:SetAttribute("Uid", raw.uid)
					tile.set({
						playerId = raw.playerId,
						level = math.floor(tonumber(raw.level) or 1),
						overall = Squad.overallOf({
							uid = tostring(raw.uid),
							playerId = raw.playerId,
							level = math.floor(tonumber(raw.level) or 1),
							trained = raw.trained,
							title = raw.title,
							titleLevel = raw.titleLevel,
						}),
					}, def.role)
					tile.setSelected(raw.uid == selectedUid)
					tile.setTag(if type(raw.uid) == "string" and busy[raw.uid] then "EN SÉANCE" else nil)
					tile.button.Activated:Connect(function()
						if type(raw.uid) == "string" and busy[raw.uid] then
							notify("Ce joueur est déjà en séance.", true)
							return
						end
						selectedUid = raw.uid
						rosterOverlay.Visible = false
						refreshAll()
					end)
					table.insert(tiles, tile)
				end
			end
		end
	end

	local function loadRoster()
		task.spawn(function()
			local ok, list = pcall(opts.getRoster)
			if not ok or type(list) ~= "table" then
				notify("Effectif indisponible, réessaie.", true)
				return
			end
			roster = list
			if opts.onRoster then
				opts.onRoster(list)
			end
			table.clear(rosterById)
			for _, raw in roster do
				if type(raw) == "table" and type(raw.uid) == "string" then
					rosterById[raw.uid] = raw
				end
			end
			if selectedUid == nil or rosterById[selectedUid] == nil then
				selectedUid = nil
				for _, raw in roster do
					if type(raw) == "table" and type(raw.uid) == "string" and not busyUids()[raw.uid] then
						selectedUid = raw.uid
						break
					end
				end
			end
			rosterEmpty.Visible = #roster == 0
			if rosterOverlay.Visible then
				openRoster()
			end
			refreshAll()
		end)
	end

	launchSession = function()
		if not opened or selectedDrill == nil or selectedUid == nil or not canLaunch() then
			return
		end
		local drill = selectedDrill :: TrainingDrills.Drill
		local uid = selectedUid :: string
		local ok, result = pcall(StartTraining.InvokeServer, StartTraining, drill.id, selectedSessionId, uid)
		if not ok then
			notify("Erreur réseau, réessaie.", true)
			return
		end
		if type(result) ~= "table" or not result.ok then
			local code = if type(result) == "table" then tostring(result.error) else "invalid"
			notify(ERRORS[code] or "Impossible de lancer la séance.", true)
			return
		end
		notify("Séance lancée : elle continue même hors ligne.")
		refreshAll()
	end

	promptSpeed = function()
		local pass = Monetization.PASS_BY_KEY.express_training
		if not pass or pass.id == 0 then
			notify(ERRORS.product_unavailable, true)
			return
		end
		local ok, result = pcall(PromptPurchase.InvokeServer, PromptPurchase, "pass", "express_training")
		if not ok or type(result) ~= "table" or not result.ok then
			notify("Achat indisponible pour l'instant.", true)
		end
	end

	function controller.open(drillId: string)
		local drill = TrainingDrills.get(drillId)
		if not drill then
			return
		end
		selectedDrill = drill
		opened = true
		gui.Enabled = true
		L.background.BackgroundTransparency = 0.35
		rosterOverlay.Visible = false
		refreshAll()
		loadRoster()
	end

	function controller.close()
		if not opened then
			return
		end
		opened = false
		gui.Enabled = false
		L.background.BackgroundTransparency = 1
		rosterOverlay.Visible = false
		if opts.onClosed then
			opts.onClosed()
		end
	end

	function controller.isOpen(): boolean
		return opened
	end

	function controller.setProfile(value: any)
		profile = value
		if opened then
			refreshAll()
		end
	end

	function controller.onClosed(fn: () -> ())
		local previous = opts.onClosed
		opts.onClosed = function()
			if previous then
				previous()
			end
			fn()
		end
	end

	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if not gui.Enabled and opened then
			controller.close()
		end
	end)

	-- Compte à rebours des séances (mise à jour locale, sans remote).
	task.spawn(function()
		while gui.Parent do
			task.wait(1)
			if opened then
				refreshSessions()
			end
		end
	end)

	-- Le panneau se referme proprement si le joueur respawn (il n'a plus le personnage près de l'atelier).
	player.CharacterAdded:Connect(function()
		if opened then
			controller.close()
		end
	end)

	return controller
end

return TrainingPanel
