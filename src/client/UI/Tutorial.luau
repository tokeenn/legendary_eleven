--!strict
-- Tutoriel guidé, une étape à la fois (progression sauvegardée par le serveur : AdvanceTutorial).
-- Guide léger qui ne bloque jamais le jeu : pas d'écran assombri, pas de HUD verrouillé,
-- pas de caméra prise de force. Le joueur fait l'action demandée quand il veut.
-- • Bouton à toucher : anneau qui pulse + flèche, bulle de Lina à côté.
-- • Station du terrain : chemin en pointillés au sol (`GuidePath`) + icône flottante (distance, flèche de bord).
-- • Étape de lecture (accueil, victoire) : bulle avec SUIVANT.
-- Charte Arène (UI-012) : bulle nuit penchée + bandeau du guide, Titillium 600 18, SUIVANT = PressButton cyan,
-- flèche = sprite chevron.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local RunService = game:GetService("RunService")

local TutorialConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)
local GuidePath = require(script.Parent.Parent:WaitForChild("GuidePath") :: ModuleScript)

local AdvanceTutorial =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AdvanceTutorial") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local CALLOUT_WIDTH = 330
local GUIDE_REFRESH = 0.4 -- secondes entre deux vérifications du guide 3D (pas à chaque image)

-- Icône affichée au-dessus de la station et dans la bulle (clés v2, repli sur les anciennes icônes).
local STATION_ICONS: { [string]: string } = {
	invocation = "station_invocation",
	match = "station_match_amical",
	training = "station_entrainement",
	tactics = "station_tactiques",
	bus = "station_bus",
}
local STATION_FALLBACK: { [string]: string } = {
	invocation = "icon_recruit",
	match = "icon_field",
	training = "icon_training",
	tactics = "icon_squad",
	bus = "icon_shop",
}

local function iconForStation(station: string?): string?
	if not station then
		return nil
	end
	local key = STATION_ICONS[station]
	if key then
		local id = UIImages.get(key)
		if id then
			return id
		end
	end
	local fallback = STATION_FALLBACK[station]
	return if fallback then UIImages.get(fallback) else nil
end

export type Options = {
	-- Renvoie l'élément à désigner pour la cible de l'étape (selon ce qui est ouvert), ou nil.
	resolveTarget: (target: TutorialConfig.Target) -> GuiObject?,
	-- Renvoie la pièce d'une station du terrain (avec son attachement « Guide »), pour le guide 3D.
	resolveStation: ((stationId: string) -> BasePart?)?,
	-- Renvoie la pièce d'ancrage d'un PNJ du terrain (cible « npc:… »), pour le repère et le chemin.
	resolveNpc: ((npcId: string) -> BasePart?)?,
	-- Verrouillage du HUD : toujours désactivé (`active` = false), le joueur garde la main.
	lockHud: (target: TutorialConfig.Target?, active: boolean) -> (),
	-- Dernière étape validée : le tutoriel est terminé (moment fort « LE CLUB EST À TOI »).
	onFinished: (() -> ())?,
}

export type Controller = {
	setProfile: (profile: any) -> (),
	notify: (event: TutorialConfig.Advance) -> (),
	setDialogHidden: (hidden: boolean) -> (), -- une fiche est ouverte : la bulle ne reste que si elle désigne
	setSuspended: (suspended: boolean) -> (), -- animation plein écran : tout est masqué
	isActive: () -> boolean,
}

local Tutorial = {}

function Tutorial.mount(playerGui: PlayerGui, options: Options): Controller
	local gui = Instance.new("ScreenGui")
	gui.Name = "Tutorial"
	gui.DisplayOrder = 25
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Chemin au sol : purement local, libéré avec l'interface.
	local guide = GuidePath.new({ color = color.orange })
	gui.Destroying:Connect(function()
		guide:destroy()
	end)

	-- ─── Bulle de Lina ─────────────────────────────────────────────────────
	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.Size = UDim2.fromOffset(CALLOUT_WIDTH, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Visible = false
	column.ZIndex = 4
	column.Parent = gui

	-- Échelle § 10 (hauteur / 720, bornée) : la bulle garde la même taille relative sur tous les écrans.
	local bubbleScale = Instance.new("UIScale")
	bubbleScale.Parent = column
	local function fitBubble()
		local size = gui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			return
		end
		-- Hauteur de référence 720, largeur 400 : la bulle tient aussi sur un téléphone étroit.
		bubbleScale.Scale = math.clamp(math.min(size.Y / 720, size.X / 400), 0.55, 1.5)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBubble)
	fitBubble()

	-- Bulle Arène : panneau `night` penché (embouts redimensionnés à la hauteur du texte) + bandeau du guide.
	local holder = Instance.new("Frame")
	holder.Name = "Bubble"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.new(1, 0, 0, 0)
	holder.AutomaticSize = Enum.AutomaticSize.Y
	holder.Parent = column
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.BorderSizePixel = 0
	card.BackgroundColor3 = color.night
	card.BackgroundTransparency = 0.05
	card.Position = UDim2.fromOffset(0, 14)
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.ZIndex = 2
	card.Parent = holder
	local capIds = { UIImages.get("sprite_slant_left"), UIImages.get("sprite_slant_right") }
	local caps: { ImageLabel } = {}
	for side, id in capIds do
		if id then
			local cap = Instance.new("ImageLabel")
			cap.BackgroundTransparency = 1
			cap.ScaleType = Enum.ScaleType.Stretch
			cap.Image = id
			cap.ImageColor3 = color.night
			cap.ImageTransparency = 0.05
			cap.ZIndex = 2
			cap:SetAttribute("Side", side)
			cap.Parent = holder
			table.insert(caps, cap)
		end
	end
	local function fitCaps()
		local h = card.AbsoluteSize.Y / math.max(bubbleScale.Scale, 0.01)
		local skew = math.floor(h * Theme.SKEW * 0.35) -- pente adoucie : la bulle est haute
		for _, cap in caps do
			local left = cap:GetAttribute("Side") == 1
			cap.Size = UDim2.fromOffset(skew, h)
			cap.Position = if left then UDim2.fromOffset(-skew, 14) else UDim2.new(1, 0, 0, 14)
		end
	end
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitCaps)
	C.padding(card, 18, 14)
	C.list(card, 10)
	local accentLine = Instance.new("Frame")
	accentLine.BorderSizePixel = 0
	accentLine.BackgroundColor3 = color.cyan
	accentLine.AnchorPoint = Vector2.new(0, 1)
	accentLine.Position = UDim2.new(0, 0, 1, 14)
	accentLine.Size = UDim2.new(1, 0, 0, 3)
	accentLine.ZIndex = 3
	accentLine.Parent = holder

	local nameTag = C.slant(holder, Vector2.new(230, 28), color.orange, 0)
	nameTag.frame.Position = UDim2.fromOffset(10, 0)
	nameTag.frame.ZIndex = 4
	local nameLabel = C.text({
		text = ClubName.upper(("%s · %s"):format(TutorialConfig.SPEAKER, TutorialConfig.SPEAKER_ROLE)),
		font = font.title,
		size = 13,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = nameTag.frame,
	})
	nameLabel.AutomaticSize = Enum.AutomaticSize.None
	nameLabel.Size = UDim2.fromScale(1, 1)
	nameLabel.TextYAlignment = Enum.TextYAlignment.Center
	nameLabel.ZIndex = 5

	local spacer = Instance.new("Frame")
	spacer.BackgroundTransparency = 1
	spacer.Size = UDim2.fromOffset(1, 8)
	spacer.LayoutOrder = 0
	spacer.Parent = card
	-- Icône de l'étape (même langage que le marqueur 3D) : 28 px, jamais teintée par le code.
	local stepIconRow = Instance.new("Frame")
	stepIconRow.BackgroundTransparency = 1
	stepIconRow.Size = UDim2.new(1, 0, 0, 32)
	stepIconRow.LayoutOrder = 1
	stepIconRow.Parent = card
	local stepIcon = Instance.new("ImageLabel")
	stepIcon.BackgroundTransparency = 1
	stepIcon.Position = UDim2.fromOffset(0, 0)
	stepIcon.Size = UDim2.fromOffset(32, 32)
	stepIcon.Image = UIImages.get("sprite_star") or ""
	stepIcon.Parent = stepIconRow
	local message =
		C.text({ text = "", font = font.body, size = 18, color = color.white, order = 2, parent = card })
	local nextSlot = Instance.new("Frame")
	nextSlot.BackgroundTransparency = 1
	nextSlot.Size = UDim2.fromOffset(180, 54)
	nextSlot.LayoutOrder = 3
	nextSlot.Parent = card
	local nextPress = C.pressButton(nextSlot, Vector2.new(160, 46), color.cyan, color.cyanDeep, "SUIVANT")
	local nextButton = nextPress.button

	-- ─── Anneau et flèche (purement visuels : ne captent aucun clic) ───────
	local ring = Instance.new("Frame")
	ring.BackgroundTransparency = 1
	ring.Active = false
	ring.Visible = false
	ring.ZIndex = 5
	ring.Parent = gui
	C.corner(ring, Theme.CORNER)
	local ringStroke = C.stroke(ring, color.cyan, 4)

	-- Flèche de pointage = sprite `chevron` (pointe vers la droite) tourné vers la cible, animé par le rebond.
	local arrow = Instance.new("ImageLabel")
	arrow.BackgroundTransparency = 1
	arrow.Active = false
	arrow.Size = UDim2.fromOffset(52, 52)
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Image = UIImages.get("sprite_chevron") or ""
	arrow.ImageColor3 = color.cyan
	arrow.Visible = false
	arrow.ZIndex = 6
	arrow.Parent = gui

	-- Flèche de bord : visible seulement quand la cible 3D sort du champ.
	local edgeArrow = Instance.new("ImageLabel")
	edgeArrow.BackgroundTransparency = 1
	edgeArrow.Active = false
	edgeArrow.Size = UDim2.fromOffset(56, 56)
	edgeArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	-- Flèche de bord TUTO-001 v2 : pointe à droite, tournée vers la cible (remplace sprite_chevron).
	edgeArrow.Image = UIImages.get("guide_fleche_bord") or UIImages.get("sprite_chevron") or ""
	edgeArrow.Visible = false
	edgeArrow.ZIndex = 6
	edgeArrow.Parent = gui

	-- ─── État ──────────────────────────────────────────────────────────────
	local profile: any = nil
	local done = 0 -- étapes terminées (optimiste, réaligné sur le profil)
	local dialogHidden = false
	local suspended = false
	local sending = false
	local shownStepId: string? = nil

	local function currentStep(): TutorialConfig.Step?
		if profile == nil or type(profile.firstName) ~= "string" then
			return nil
		end
		return TutorialConfig.get(done + 1)
	end

	-- Cible réellement désignée : celle de l'étape, sauf si le joueur n'est pas au lieu prévu (`place`).
	-- • Étape du lobby (« Field ») depuis le Collège : bouton TERRAIN ; depuis ailleurs : bouton CARTE.
	-- • Étape à PNJ du Collège depuis le lobby : le bus du lobby (la carte reste utilisable).
	local function targetOf(step: TutorialConfig.Step?): TutorialConfig.Target?
		if step == nil then
			return nil
		end
		local location = player:GetAttribute("Location")
		if step.place == "Field" and location ~= "Field" then
			return if location == "College" then "field" else "map"
		elseif step.place == "College" and location == "Field" and TutorialConfig.npcOf(step.target) then
			return "station:bus"
		end
		return step.target
	end

	-- Icône de l'étape : cible du HUD, station du terrain, ou étoile par défaut.
	-- Icône 3D de chaque étape (Design, CR-DESIGN-TUTO-QUETES-V2) ; repli sur l'icône de la cible.
	local STEP_ICONS: { [string]: string } = {
		welcome = "ico_tuto_sifflet",
		coach = "menu_coach",
		field = "ico_tuto_lieu",
		gift = "ico_tuto_cadeau",
		go_lobby = "menu_carte",
		invocation = "menu_recrutement",
		squad = "menu_effectif",
		formation4 = "ico_tuto_formation",
		match = "npc_logo_4v4",
		quests = "menu_quetes",
		["end"] = "ico_tuto_chapitre",
	}
	local function iconForTarget(target: TutorialConfig.Target?): string
		if target == nil then
			return UIImages.get("sprite_star") or ""
		end
		if target == "coach" then
			return UIImages.get("menu_coach")
				or UIImages.get("icon_coach")
				or UIImages.get("sprite_star")
				or ""
		elseif target == "squad" then
			return UIImages.get("menu_effectif")
				or UIImages.get("icon_squad")
				or UIImages.get("sprite_star")
				or ""
		elseif target == "field" then
			return UIImages.get("menu_terrain")
				or UIImages.get("icon_field")
				or UIImages.get("sprite_star")
				or ""
		end
		return iconForStation(TutorialConfig.stationOf(target)) or UIImages.get("sprite_star") or ""
	end

	local function refresh()
		local step = currentStep()
		options.lockHud(targetOf(step), false)
		if step == nil then
			column.Visible = false
			return
		end
		local text = step.text
		if string.find(text, "%%s") then
			text = string.format(text, profile.firstName)
		end
		message.Text = text
		stepIcon.Image = (STEP_ICONS[step.id] and UIImages.get(STEP_ICONS[step.id]))
			or iconForTarget(targetOf(step))
		nextSlot.Visible = step.advance == "next"
		nextPress.setAction(if done + 1 == #TutorialConfig.STEPS then "TERMINER" else "SUIVANT")
		if shownStepId ~= step.id then
			shownStepId = step.id
			C.popIn(holder)
		end
	end

	local function advance()
		local step = currentStep()
		if step == nil or sending then
			return
		end
		sending = true
		local completed = done
		done += 1
		if done >= #TutorialConfig.STEPS and options.onFinished then
			task.defer(options.onFinished)
		end
		refresh()
		task.spawn(function()
			local ok, result = pcall(AdvanceTutorial.InvokeServer, AdvanceTutorial, completed)
			sending = false
			if not ok or type(result) ~= "table" or not result.ok then
				-- Le serveur fait foi : on se réaligne au prochain profil reçu.
				if profile and type(profile.tutorialStep) == "number" then
					done = profile.tutorialStep
					refresh()
				end
			end
		end)
	end

	nextButton.Activated:Connect(function()
		local step = currentStep()
		if step and step.advance == "next" then
			advance()
		end
	end)

	-- ─── Guide 3D : repère flottant au-dessus de la station ────────────────
	-- Flèche + nom + distance, toujours visible ; disparaît une fois le joueur arrivé (le bouton E prend le relais).
	local marker = Instance.new("BillboardGui")
	marker.Name = "TutorialMarker"
	marker.Size = UDim2.fromOffset(160, 150)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	marker.AlwaysOnTop = false -- « toujours devant » masque le repère en Play (testé 2026-12-08) : désactivé
	marker.LightInfluence = 0
	marker.ResetOnSpawn = false
	marker.Enabled = false
	-- Halo derrière le repère : onde orange (1 → 1,6 en 1,2 s, opacité 0,8 → 0).
	local markerHalo = Instance.new("ImageLabel")
	markerHalo.BackgroundTransparency = 1
	markerHalo.AnchorPoint = Vector2.new(0.5, 0.5)
	markerHalo.Position = UDim2.new(0.5, 0, 0, 33)
	markerHalo.Size = UDim2.fromOffset(80, 80)
	markerHalo.Image = UIImages.get("guide_cible_halo") or ""
	markerHalo.ImageColor3 = color.orange
	markerHalo.ZIndex = 1
	markerHalo.Parent = marker
	local markerPin = Instance.new("ImageLabel")
	markerPin.BackgroundTransparency = 1
	markerPin.AnchorPoint = Vector2.new(0.5, 0)
	markerPin.Position = UDim2.new(0.5, 0, 0, 0)
	markerPin.Size = UDim2.fromOffset(64, 80)
	markerPin.Image = UIImages.get("guide_cible") or ""
	markerPin.ZIndex = 2
	markerPin.Parent = marker
	-- Icône de la station dans le disque bleu nuit (Ø 30 px), jamais teintée.
	local markerIcon = Instance.new("ImageLabel")
	markerIcon.BackgroundTransparency = 1
	markerIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	markerIcon.Position = UDim2.fromOffset(32, 33)
	markerIcon.Size = UDim2.fromOffset(30, 30)
	markerIcon.Image = UIImages.get("sprite_star") or ""
	markerIcon.ZIndex = 3
	markerIcon.Parent = markerPin
	-- Plaque de distance sous le repère : « 24 m » en 900i blanc (9-slice [24, 8, 156, 48]).
	local markerPlate = Instance.new("ImageLabel")
	markerPlate.BackgroundTransparency = 1
	markerPlate.AnchorPoint = Vector2.new(0.5, 0)
	markerPlate.Position = UDim2.fromOffset(80, 86)
	markerPlate.Size = UDim2.fromOffset(90, 28)
	markerPlate.Image = UIImages.get("guide_distance") or ""
	markerPlate.ScaleType = Enum.ScaleType.Slice
	markerPlate.SliceCenter = Rect.new(24, 8, 156, 48)
	markerPlate.SliceScale = 0.5
	markerPlate.ZIndex = 2
	markerPlate.Parent = marker
	local markerDistance = Instance.new("TextLabel")
	markerDistance.BackgroundTransparency = 1
	markerDistance.Size = UDim2.fromScale(1, 1)
	markerDistance.FontFace = font.title
	markerDistance.TextSize = 16
	markerDistance.TextColor3 = color.white
	markerDistance.ZIndex = 3
	markerDistance.Parent = markerPlate
	local markerTitle = Instance.new("TextLabel")
	markerTitle.BackgroundTransparency = 1
	markerTitle.Position = UDim2.fromOffset(0, 118)
	markerTitle.Size = UDim2.new(1, 0, 0, 18)
	markerTitle.FontFace = font.label
	markerTitle.TextSize = 15
	markerTitle.TextColor3 = color.white
	markerTitle.TextStrokeColor3 = color.ink
	markerTitle.TextStrokeTransparency = 0
	markerTitle.ZIndex = 2
	markerTitle.Parent = marker

	local ARRIVED = 10 -- studs : le joueur est dans la zone de la station
	local currentStation: BasePart? = nil

	local function setWorldGuide(station: BasePart?, label: string?)
		currentStation = station
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if not station or not root then
			marker.Enabled = false
			return
		end
		local guideAttachment = station:FindFirstChild("Guide")
		local targetPosition = if guideAttachment and guideAttachment:IsA("Attachment")
			then guideAttachment.WorldPosition
			else station.Position
		local distance = (root.Position - targetPosition).Magnitude
		-- Copie locale (seul ce joueur voit son repère), portée par l'interface : elle survit à la destruction d'un PNJ.
		marker.Adornee = station
		if marker.Parent ~= gui then
			marker.Parent = gui
		end
		local stationId = station:GetAttribute("StationId")
		local iconId = if type(stationId) == "string" then iconForStation(stationId) else nil
		markerIcon.Image = iconId or UIImages.get("sprite_star") or ""
		markerTitle.Text = label or ""
		markerDistance.Text = ("%d m"):format(math.floor(distance / 3.571 + 0.5))
		marker.Enabled = distance > ARRIVED
	end

	-- Vérification espacée (changement d'étape, déplacement, réapparition), pas à chaque image.
	task.spawn(function()
		while gui.Parent do
			local step = currentStep()
			if
				step
				and step.advance == "lobbyReached"
				and player:GetAttribute("Location") == "Field"
				and not sending
			then
				advance() -- déjà au lobby quand l'étape commence (profil recalé, retour au lobby)
				step = currentStep()
			end
			local guideTarget = targetOf(step)
			local stationId = if step and not suspended then TutorialConfig.stationOf(guideTarget) else nil
			local npcId = if step and not suspended then TutorialConfig.npcOf(guideTarget) else nil
			local station = if stationId and options.resolveStation
				then options.resolveStation(stationId)
				elseif npcId and options.resolveNpc then options.resolveNpc(npcId)
				else nil
			local label = if station then station:GetAttribute("StationLabel") else nil
			if station and npcId and label == nil then
				label = if npcId == "manager" then "Lina" else "Capitaine"
			end
			setWorldGuide(station, if type(label) == "string" then label else nil)
			if station and not suspended then
				guide:setTarget(station)
			else
				guide:clear()
			end
			task.wait(GUIDE_REFRESH)
		end
	end)

	-- ─── Placement de la bulle, de l'anneau et de la flèche ────────────────
	RunService.RenderStepped:Connect(function()
		local step = currentStep()
		local active = step ~= nil and not suspended
		local stepTarget = if active then targetOf(step) else nil
		local target = if stepTarget then options.resolveTarget(stepTarget) else nil
		local hasTarget = target ~= nil and target.Visible and target.AbsoluteSize.X > 0

		ring.Visible = hasTarget
		arrow.Visible = hasTarget
		column.Visible = active and (hasTarget or not dialogHidden)
		local pulse = math.sin(os.clock() * 5)
		if marker.Enabled then
			if not Theme.reducedMotion then
				-- Flottement ±6 px (1,6 s) et onde du halo (1,2 s) : discrets, le repère revient souvent.
				local clock = os.clock()
				markerPin.Position = UDim2.new(0.5, 0, 0, -6 * math.sin(clock * (2 * math.pi / 1.6)))
				local wave = (clock % 1.2) / 1.2
				local haloSize = 80 * (1 + 0.6 * wave)
				markerHalo.Size = UDim2.fromOffset(haloSize, haloSize)
				markerHalo.ImageTransparency = 0.2 + 0.8 * wave
			end
		end
		-- Flèche de bord quand la cible 3D sort du champ.
		local station = if active then currentStation else nil
		local camera = workspace.CurrentCamera
		if station and camera and marker.Enabled then
			local world = station.Position + Vector3.new(0, 6, 0)
			local guideAttachment = station:FindFirstChild("Guide")
			if guideAttachment and guideAttachment:IsA("Attachment") then
				world = guideAttachment.WorldPosition + Vector3.new(0, 6, 0)
			end
			local point, onScreen = camera:WorldToViewportPoint(world)
			local viewport = gui.AbsoluteSize
			local center = Vector2.new(viewport.X * 0.5, viewport.Y * 0.5)
			local direction = Vector2.new(point.X - center.X, point.Y - center.Y)
			if point.Z <= 0 then
				direction = -direction
			end
			local offScreen = (not onScreen) or point.Z <= 0
			if offScreen and direction.Magnitude > 0.001 then
				direction = direction.Unit
				local margin = 68 -- 40 px du bord + demi-flèche
				local maxX = math.max(center.X - margin, 1)
				local maxY = math.max(center.Y - margin, 1)
				local distanceToEdge = math.min(
					maxX / math.max(math.abs(direction.X), 0.001),
					maxY / math.max(math.abs(direction.Y), 0.001)
				)
				-- Rebond de 12 px vers la cible (période 0,7 s), coupé avec « Réduire les animations ».
				local nudge = if Theme.reducedMotion
					then 0
					else (math.sin(os.clock() * (2 * math.pi / 0.7)) + 1) * 6
				edgeArrow.Position = UDim2.fromOffset(
					center.X + direction.X * (distanceToEdge - 12 + nudge),
					center.Y + direction.Y * (distanceToEdge - 12 + nudge)
				)
				edgeArrow.Rotation = math.deg(math.atan2(direction.Y, direction.X))
				edgeArrow.Visible = true
			else
				edgeArrow.Visible = false
			end
		else
			edgeArrow.Visible = false
		end
		if not column.Visible then
			return
		end

		local screen = gui.AbsoluteSize
		local bubble = column.AbsoluteSize
		if hasTarget and target then
			local pos, size = target.AbsolutePosition, target.AbsoluteSize
			ring.Position = UDim2.fromOffset(pos.X - 6, pos.Y - 6)
			ring.Size = UDim2.fromOffset(size.X + 12, size.Y + 12)
			ringStroke.Transparency = 0.15 + 0.25 * (pulse + 1) / 2
			ringStroke.Thickness = 3 + 2 * (pulse + 1) / 2
			local bounce = pulse * 6
			if pos.X + size.X / 2 < screen.X * 0.35 then
				-- Bouton à gauche (menu) : flèche puis bulle à sa droite.
				arrow.Rotation = 180 -- vers la gauche (cible à gauche de la flèche)
				arrow.Position = UDim2.fromOffset(pos.X + size.X + 30 + bounce, pos.Y + size.Y / 2)
				local y =
					math.clamp(pos.Y + size.Y / 2 - bubble.Y / 2, 12, math.max(12, screen.Y - bubble.Y - 12))
				column.Position = UDim2.fromOffset(pos.X + size.X + 64, y)
			else
				-- Bouton dans une fiche : flèche au-dessus, bulle au-dessus de la flèche.
				arrow.Rotation = 90 -- vers le bas
				arrow.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y - 28 + bounce)
				local x =
					math.clamp(pos.X + size.X / 2 - bubble.X / 2, 12, math.max(12, screen.X - bubble.X - 12))
				local y = pos.Y - 64 - bubble.Y
				if y < 12 then
					y = pos.Y + size.Y + 24 -- pas la place au-dessus : en dessous
				end
				column.Position = UDim2.fromOffset(x, y)
			end
		else
			-- Sans bouton à désigner : bulle discrète en bas à droite, au-dessus du bouton contextuel du HUD (laisse le centre de l'écran libre).
			column.Position =
				UDim2.fromOffset(screen.X - bubble.X - 18, screen.Y - bubble.Y - 140 * bubbleScale.Scale)
		end
	end)

	return {
		setProfile = function(newProfile: any)
			profile = newProfile
			-- Le serveur fait foi (hors envoi en cours, où l'avancée locale est en avance d'un pas).
			if type(newProfile.tutorialStep) == "number" and not sending then
				done = newProfile.tutorialStep
			end
			refresh()
		end,
		notify = function(event: TutorialConfig.Advance)
			local step = currentStep()
			if step and step.advance == event then
				advance()
			end
		end,
		setDialogHidden = function(hidden: boolean)
			dialogHidden = hidden
			refresh()
		end,
		setSuspended = function(value: boolean)
			suspended = value
			refresh()
		end,
		isActive = function()
			return currentStep() ~= nil
		end,
	}
end

return Tutorial
