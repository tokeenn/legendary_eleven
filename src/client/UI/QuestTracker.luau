--!strict
-- Suivi de quête en jeu (spec assets/blender/PROMPT_UI_Quetes_Routes.md § 3, maquette HUD_Quetes_3_Suivi.png) :
--  • carte `qt_card` à droite sous les monnaies (intitulé, consigne, objectif courant) ;
--  • bandeau `qt_hint` « Dirige-toi vers … » avec la distance en mètres (1 m = 1 stud × 0,28), rafraîchi 4 fois par seconde ;
--  • flèche `world_arrow` en BillboardGui au-dessus de la cible (rebond), copie de 48 px au bord de l'écran hors champ ;
--  • chemin en pointillés au sol (GuidePath) ;
--  • animations `QuestFX` (prise de quête, objectif, compteur, quête / chapitre terminés, grand moment, récompense).
-- Tout est masqué pendant les dialogues, les menus et les matchs (setHidden, attribut Match3DActive).
-- La quête suivie vient du serveur (GetQuests().tracked) ; rien n'est décidé ici.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Npcs = require(Config:WaitForChild("Npcs"))
local NpcDialogues = require(Config:WaitForChild("NpcDialogues"))
local FieldOpponents = require(Config:WaitForChild("FieldOpponents"))

local Theme = require(script.Parent:WaitForChild("Theme"))
local S = require(script.Parent:WaitForChild("Slice9"))
local QuestFX = require(script.Parent:WaitForChild("QuestFX"))
local Quests = require(Config:WaitForChild("Quests"))
local GuidePath = require(script.Parent.Parent:WaitForChild("GuidePath") :: ModuleScript)

local QuestTracker = {}

export type Deps = {
	getQuests: () -> any,
	-- Pièce d'une station du terrain (repère existant), pour les cibles « station ».
	resolveStation: ((stationId: string) -> BasePart?)?,
	-- Le tutoriel guide déjà le joueur (flèche, chemin) : le suivi n'ajoute pas les siens.
	tutorialActive: (() -> boolean)?,
}

export type Handle = {
	refresh: () -> (),
	setHidden: (hidden: boolean) -> (),
	onUpdate: (payload: any) -> (),
	fx: QuestFX.Handle,
}

local METERS_PER_STUD = 0.28
local ARRIVED_STUDS = 12
local EDGE_MARGIN = 48
local ARROW_HEIGHT = { npc = 14, other = 4 } -- au-dessus de la tête et du logo flottant d'un PNJ

local player = Players.LocalPlayer

-- Moments forts liés à l'histoire (liste de Data d'après le créateur) : quête terminée → variante de `grand_moment`.
local GRAND_MOMENTS: { [string]: { variant: string, name: string? } } = {
	p1_c0_onze = { variant = "equipe_complete" },
	p1_c1_inscription = { variant = "football_frontier" },
	p1_c6_revanche = { variant = "boss", name = "ACADÉMIE D'ÉLITE" },
	p1_c7_inauguration = { variant = "nouveau_lieu" },
	p1_c7_branche1 = { variant = "branche_terminee" },
	p1_c8_olympe = { variant = "boss", name = "INSTITUT OLYMPE" },
}

-- Dernière quête d'histoire d'un chapitre (ordre de Config/Quests) : sa fin = « CHAPITRE TERMINÉ ».
local function lastOfChapter(id: string): boolean
	local chapter: number? = nil
	local last: string? = nil
	for _, q in Quests.LIST do
		if q.id == id then
			chapter = q.chapter
		end
	end
	for _, q in Quests.LIST do
		if q.kind == "story" and q.chapter == chapter then
			last = q.id
		end
	end
	return last == id
end

local function capitalize(value: string): string
	local stop = (utf8.offset(value, 2) or #value + 1) - 1
	local first = string.sub(value, 1, stop)
	return ClubName.upper(first) .. string.lower(string.sub(value, stop + 1))
end

function QuestTracker.mount(playerGui: PlayerGui, deps: Deps): Handle
	local gui = Instance.new("ScreenGui")
	gui.Name = "QuestTracker"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 8
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	-- Deux groupes ancrés aux bords (droite : carte et bandeau ; gauche : bannière), mis à l'échelle de la hauteur
	-- (maquette 1080p) : ils restent collés aux bords quel que soit le rapport de l'écran.
	local function group(name: string, anchorX: number, size: Vector2, y: number): Frame
		local frame = Instance.new("Frame")
		frame.Name = name
		frame.BackgroundTransparency = 1
		frame.AnchorPoint = Vector2.new(anchorX, 0)
		frame.Size = UDim2.fromOffset(size.X, size.Y)
		frame.Parent = gui
		local scale = Instance.new("UIScale")
		scale.Parent = frame
		local function refit()
			local v = gui.AbsoluteSize
			if v.Y <= 0 then
				return
			end
			local s = math.clamp(v.Y / S.REF.Y, 0.55, 1.5)
			scale.Scale = s
			frame.Position = UDim2.new(anchorX, if anchorX == 1 then -30 * s else 0, 0, y * s)
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(refit)
		refit()
		return frame
	end
	local rightGroup = group("Right", 1, Vector2.new(460, 230), 300)

	-- Bords de l'écran (flèche hors champ) : en pixels réels, hors canevas.
	local edge = S.image(gui, "world_arrow", Vector2.zero, Vector2.new(48, 56), 6)
	edge.Name = "EdgeArrow"
	edge.Visible = false

	-- ─── Carte et bandeau ────────────────────────────────────────────────
	local card = S.panel(rightGroup, "qt_card", Vector2.zero, Vector2.new(460, 170), 2)
	card.Name = "Card"
	local cardTitle = S.text(
		card,
		"",
		Vector2.new(22, 8),
		Vector2.new(376, 42),
		Theme.Font.title,
		22,
		Theme.Color.white,
		Enum.TextXAlignment.Left,
		4
	)
	cardTitle.TextTruncate = Enum.TextTruncate.AtEnd
	S.image(card, "mm_objectif", Vector2.new(428, 29), Vector2.new(34, 40), 4)
	local cardSummary = S.text(
		card,
		"",
		Vector2.new(22, 60),
		Vector2.new(418, 36),
		Theme.Font.ui,
		22,
		Theme.Color.yellow,
		Enum.TextXAlignment.Left,
		4
	)
	cardSummary.TextTruncate = Enum.TextTruncate.AtEnd
	local rowHolder = Instance.new("Frame")
	rowHolder.Name = "Row"
	rowHolder.BackgroundTransparency = 1
	rowHolder.Position = UDim2.fromOffset(22, 108)
	rowHolder.Size = UDim2.fromOffset(418, 34)
	rowHolder.ZIndex = 4
	rowHolder.Parent = card
	local rowBox = S.image(rowHolder, "obj_box", Vector2.new(15, 17), Vector2.new(30, 30), 5)
	local rowText = S.text(
		rowHolder,
		"",
		Vector2.new(40, 0),
		Vector2.new(378, 34),
		Theme.Font.body,
		22,
		Theme.Color.white,
		Enum.TextXAlignment.Left,
		5
	)
	rowText.RichText = true
	rowText.TextTruncate = Enum.TextTruncate.AtEnd

	local hint = S.panel(rightGroup, "qt_hint", Vector2.new(0, 176), Vector2.new(460, 50), 2)
	hint.Name = "Hint"
	S.image(hint, "minimap_logo", Vector2.new(38, 25), Vector2.new(34, 34), 4)
	local hintText = S.text(
		hint,
		"",
		Vector2.new(66, 0),
		Vector2.new(300, 48),
		Theme.Font.body,
		20,
		Theme.Color.white,
		Enum.TextXAlignment.Left,
		4
	)
	hintText.TextTruncate = Enum.TextTruncate.AtEnd
	local hintDistance = S.text(
		hint,
		"",
		Vector2.new(360, 0),
		Vector2.new(80, 48),
		Theme.Font.ui,
		20,
		Theme.Color.yellow,
		Enum.TextXAlignment.Right,
		4
	)

	-- ─── Flèche dans le monde ────────────────────────────────────────────
	local markerFolder = Instance.new("Folder")
	markerFolder.Name = "QuestMarker_Client"
	markerFolder.Parent = workspace
	local anchor = Instance.new("Part")
	anchor.Name = "QuestAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one
	anchor.Parent = markerFolder
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "QuestArrow"
	billboard.Size = UDim2.fromOffset(170, 130)
	billboard.AlwaysOnTop = false -- « toujours devant » ne s'affiche pas de façon fiable (voir UI/Tutorial)
	billboard.LightInfluence = 0
	billboard.ResetOnSpawn = false
	billboard.Enabled = false
	billboard.Adornee = anchor
	billboard.Parent = anchor
	local worldArrow = Instance.new("ImageLabel")
	worldArrow.BackgroundTransparency = 1
	worldArrow.Image = S.img("world_arrow")
	worldArrow.AnchorPoint = Vector2.new(0.5, 0)
	worldArrow.Position = UDim2.new(0.5, 0, 0, 4)
	worldArrow.Size = UDim2.fromOffset(62, 72)
	worldArrow.ScaleType = Enum.ScaleType.Fit
	worldArrow.Rotation = 180 -- la découpe de Design pointe vers le haut ; dans le monde, elle pointe vers le bas
	worldArrow.Parent = billboard
	local worldLabel = Instance.new("TextLabel")
	worldLabel.BackgroundTransparency = 1
	worldLabel.Position = UDim2.fromOffset(0, 92)
	worldLabel.Size = UDim2.new(1, 0, 0, 30)
	worldLabel.FontFace = Theme.Font.ui
	worldLabel.TextSize = 22
	worldLabel.TextColor3 = Theme.Color.white
	worldLabel.TextStrokeColor3 = Theme.Color.night
	worldLabel.TextStrokeTransparency = 0.2
	worldLabel.Text = ""
	worldLabel.Parent = billboard
	local bounce: Tween? = nil
	local function startBounce()
		if bounce or Theme.reducedMotion then
			return
		end
		worldArrow.Position = UDim2.new(0.5, 0, 0, 4)
		bounce = Theme.tween(worldArrow, Theme.Tween.arrowBounce, { Position = UDim2.new(0.5, 0, 0, 18) })
	end
	startBounce()

	local guide = GuidePath.new({ color = Theme.Color.orange })
	gui.Destroying:Connect(function()
		guide:destroy()
		markerFolder:Destroy()
	end)

	-- ─── État ────────────────────────────────────────────────────────────
	local tracked: any = nil
	local hidden = false
	local shownObjective: string? = nil
	local shownQuest: string? = nil

	local function targetOf(): (Vector3?, string, boolean, string)
		local target = if tracked then tracked.target else nil
		if type(target) ~= "table" then
			return nil, "", false, "other"
		end
		local position: Vector3? = target.position
		local location: string? = target.location
		local label = ""
		local kind = "other"
		if target.kind == "npc" then
			kind = "npc"
			local npc = Npcs.get(target.id)
			if npc then
				position = position or npc.position
				location = location or npc.location
				local dialogue = NpcDialogues.DIALOGUES[npc.dialogue]
				label = if dialogue then capitalize(dialogue.name) else ""
			end
		elseif target.kind == "field" then
			-- Capitaine 4v4 du lieu : le plus proche du joueur.
			kind = "npc"
			label = "Capitaine"
			local here = location or player:GetAttribute("Location")
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			local best = math.huge
			for _, o in FieldOpponents.LIST do
				if o.location == here then
					local d = if root then (root.Position - o.position).Magnitude else 0
					if d < best then
						best = d
						position = o.position
						location = o.location
					end
				end
			end
		elseif target.kind == "station" and deps.resolveStation then
			local part = deps.resolveStation(target.id)
			if part then
				position = part.Position
				local text = part:GetAttribute("StationLabel")
				label = if type(text) == "string" then text else ""
			end
		end
		local here = player:GetAttribute("Location")
		local sameLocation = position ~= nil and (location == nil or location == here)
		return position, label, sameLocation, kind
	end

	local function setObjectiveRow(quest: any, animate: boolean)
		local objective = quest.objective
		local textValue = ""
		local complete = false
		if objective then
			local count = math.max(1, objective.count or 1)
			local label = if objective.hint and objective.hint ~= ""
				then objective.hint
				else (quest.summary or "")
			textValue = `{label}  {objective.progress or 0} / {count}`
			complete = objective.done == true
		elseif quest.state == "done" then
			textValue = "Récompense à réclamer"
			complete = true
		end
		rowBox.Image = S.img(if complete then "obj_check" else "obj_box")
		if animate and rowText.Text ~= "" and not Theme.reducedMotion then
			-- L'objectif change : l'ancienne ligne est rayée, puis la suivante glisse (0,25 s).
			rowText.Text = `<s>{rowText.Text}</s>`
			task.delay(0.35, function()
				rowText.Text = textValue
				rowHolder.Position = UDim2.fromOffset(62, 108)
				Theme.tween(rowHolder, Theme.Tween.slide, { Position = UDim2.fromOffset(22, 108) })
			end)
		else
			rowText.Text = textValue
		end
	end

	local function renderCard()
		if not tracked then
			card.Visible = false
			hint.Visible = false
			billboard.Enabled = false
			edge.Visible = false
			guide:clear()
			shownQuest, shownObjective = nil, nil
			return
		end
		card.Visible = not hidden
		cardTitle.Text = S.upper(tracked.title or "")
		cardSummary.Text = tracked.summary or ""
		local key = `{tracked.current}`
		local changed = shownQuest == tracked.id and shownObjective ~= nil and shownObjective ~= key
		setObjectiveRow(tracked, changed)
		shownQuest, shownObjective = tracked.id, key
	end

	-- Distance, bandeau, flèche : 4 fois par seconde.
	local lastPosition: Vector3? = nil
	local function updateWorld()
		local position, label, sameLocation, kind = targetOf()
		lastPosition = if sameLocation then position else nil
		local tutorial = deps.tutorialActive ~= nil and deps.tutorialActive()
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local phrase = ""
		if tracked and type(tracked.hint) == "string" and tracked.hint ~= "" then
			phrase = if string.sub(tracked.hint, 1, 6) == "Dirige"
				then tracked.hint
				else `Dirige-toi vers {tracked.hint}`
		end
		local distanceStuds = if position
				and root
				and sameLocation
			then (root.Position - position).Magnitude
			else nil
		local near = distanceStuds ~= nil and distanceStuds <= ARRIVED_STUDS
		hint.Visible = tracked ~= nil and not hidden and phrase ~= "" and not near
		hintText.Text = phrase
		hintDistance.Text = if distanceStuds
			then `{math.floor(distanceStuds * METERS_PER_STUD + 0.5)} m`
			else ""
		local showWorld = tracked ~= nil and not hidden and not tutorial and sameLocation and not near
		if showWorld and position then
			anchor.CFrame = CFrame.new(position + Vector3.new(0, ARROW_HEIGHT[kind] or ARROW_HEIGHT.other, 0))
			local meters = if distanceStuds then math.floor(distanceStuds * METERS_PER_STUD + 0.5) else 0
			worldLabel.Text = if label ~= "" then `{label} · {meters} m` else `{meters} m`
			billboard.Enabled = true
			startBounce()
			guide:setTarget(position)
		else
			billboard.Enabled = false
			edge.Visible = false
			guide:clear()
		end
	end

	-- Copie au bord de l'écran quand la cible est hors champ.
	RunService.RenderStepped:Connect(function()
		local position = lastPosition
		local camera = workspace.CurrentCamera
		if not billboard.Enabled or not position or not camera then
			edge.Visible = false
			return
		end
		local world = anchor.Position
		local viewport = camera.ViewportSize
		local point, inFront = camera:WorldToViewportPoint(world)
		local onScreen = inFront
			and point.X >= 0
			and point.X <= viewport.X
			and point.Y >= 0
			and point.Y <= viewport.Y
		if onScreen then
			edge.Visible = false
			return
		end
		local center = viewport / 2
		local direction = Vector2.new(point.X, point.Y) - center
		if not inFront then
			direction = -direction
		end
		if direction.Magnitude < 1 then
			direction = Vector2.new(0, 1)
		end
		direction = direction.Unit
		local half = center - Vector2.new(EDGE_MARGIN, EDGE_MARGIN)
		local scale = math.min(
			if direction.X ~= 0 then half.X / math.abs(direction.X) else math.huge,
			if direction.Y ~= 0 then half.Y / math.abs(direction.Y) else math.huge
		)
		local at = center + direction * scale
		edge.Position = UDim2.fromOffset(at.X, at.Y)
		edge.Rotation = math.deg(math.atan2(direction.Y, direction.X)) + 90 -- la découpe pointe vers le haut
		edge.Visible = true
	end)

	task.spawn(function()
		while gui.Parent do
			updateWorld()
			task.wait(0.25)
		end
	end)

	-- Animations de quête (CR-DESIGN-TUTO-QUETES-V2) : bannières, tampon, chapitre, grand moment, pièces.
	local fx = QuestFX.mount(playerGui)
	local counterAnchor = Instance.new("Frame") -- posé à la fin du compteur x / y (le « +1 » s'y colle)
	counterAnchor.BackgroundTransparency = 1
	counterAnchor.Size = UDim2.fromOffset(0, 24)
	counterAnchor.AnchorPoint = Vector2.new(0, 0.5)
	counterAnchor.ZIndex = 5
	counterAnchor.Parent = rowHolder

	local handle: Handle
	local function refresh()
		local ok, result = pcall(deps.getQuests)
		if ok and type(result) == "table" and result.ok then
			tracked = result.tracked
			renderCard()
			updateWorld()
		end
	end

	handle = {
		refresh = refresh,
		setHidden = function(value: boolean)
			fx.setHidden(value)
			if hidden == value then
				return
			end
			hidden = value
			card.Visible = tracked ~= nil and not hidden
			updateWorld()
		end,
		fx = fx,
		onUpdate = function(payload: any)
			if type(payload) == "table" then
				local quest: any = if type(payload.quest) == "table" then payload.quest else nil
				local title: string = (quest and quest.title)
					or (if type(payload.tracked) == "table" then payload.tracked.title else nil)
					or ""
				local story = quest ~= nil and quest.kind == "story"
				if payload.reason == "started" then
					if story then
						fx.questTaken(title)
					else
						fx.flashCard(card) -- quêtes du jour / semaine : seulement le flash de la carte
					end
				elseif payload.reason == "completed" and story then
					-- Grands tournants : moment fort ; fin de chapitre : moyen ; sinon quête terminée (moyen).
					local big = GRAND_MOMENTS[payload.id]
					if big then
						fx.grandMoment(big.variant, { name = big.name or title })
					elseif quest.chapter and quest.chapter > 0 and lastOfChapter(payload.id) then
						fx.chapterDone(quest.chapter, title)
					else
						fx.questDone(title)
					end
				elseif payload.reason == "claimed" and quest ~= nil and type(quest.rewards) == "table" then
					fx.claimed(quest.rewards, not story)
				end
				if payload.reason == "objective" or payload.reason == "progress" then
					task.defer(function()
						if payload.reason == "objective" then
							fx.objectiveDone(rowBox, rowText)
						else
							counterAnchor.Position =
								UDim2.fromOffset(40 + math.min(rowText.TextBounds.X, 340) + 4, 17)
							fx.progress(counterAnchor)
						end
					end)
				end
			end
			refresh()
		end,
	}

	player:GetAttributeChangedSignal("Location"):Connect(function()
		task.delay(0.6, updateWorld)
	end)
	task.spawn(refresh)
	return handle
end

return QuestTracker
