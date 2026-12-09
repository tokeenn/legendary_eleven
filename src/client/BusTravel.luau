--!strict
-- Bus d'équipe (Workspace.Tilleuls.Hub.TeamBus et copies sur l'Académie / le Stade) : voyage entre les cartes.
-- • La porte s'ouvre quand le joueur approche (< 12 studs) ; refermée 2 s après son départ.
-- • Entrer dans la zone du bus (StationZones) ouvre le menu des destinations, style Gala : fond illustré de la
--   destination survolée, une carte par lieu, bouton crème « Partir », bouton secondaire « Rester ».
-- • « Partir » : fondu au noir, carte de chargement, voyage validé par le serveur (Main), fondu d'entrée.
-- Plus aucune touche : tout passe par la zone (mobile inclus).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ClubName = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ClubName"))
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Hub = require(Config:WaitForChild("Hub"))
local Travel = require(Config:WaitForChild("Travel"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local UIImages = require(Config:WaitForChild("UIImages"))

local UI = script.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local OPEN_DISTANCE = 12
local CLOSE_DELAY = 2
local PUSH_OUT = 0.21
local SLIDE = 2.14
local DOOR_TWEEN = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

export type Destination = "Office" | "Field" | "Academy" | "Stadium"

local BusTravel = {}

type Door = { part: BasePart, closed: CFrame, open: CFrame }

local doors: { Door } = {}
local doorOpen = false
local lastNear = 0
local menu: ScreenGui? = nil
local activePoint: BasePart? = nil
local currentBus: Model? = nil
local onChoose: ((Destination) -> ())? = nil
local travelling = false
local profile: any = nil

local function tierRank(id: string): number
	for i, tier in Notoriety.TIERS do
		if tier.id == id then
			return i
		end
	end
	return math.huge
end

-- Une destination verrouillée tant que le palier de Notoriété n'est pas atteint.
local function destinationLocked(destination: Travel.Destination): boolean
	if not destination.requiredTier then
		return false
	end
	local lifetime = if profile and type(profile.notorietyLifetime) == "number"
		then profile.notorietyLifetime
		else 0
	local current = Notoriety.getTier(lifetime)
	return tierRank(current.id) < tierRank(destination.requiredTier)
end

-- Bloque les clics vers le HUD sous un plein écran de voyage.
local function inputBlocker(parent: Instance, zIndex: number): TextButton
	local blocker = Instance.new("TextButton")
	blocker.Name = "InputBlocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.BorderSizePixel = 0
	blocker.Text = ""
	blocker.AutoButtonColor = false
	blocker.ZIndex = zIndex
	blocker.Parent = parent
	return blocker
end

local function rootPart(): BasePart?
	local character = player.Character
	return if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
end

-- Bus connus : celui du hub (Workspace.Tilleuls.Hub.TeamBus) et les copies posées sur les cartes
-- (Workspace.Maps.<carte>.TeamBus). Pas de parcours profond de la carte.
local function busCandidates(): { Model }
	local list: { Model } = {}
	local hubMap = workspace:FindFirstChild(Hub.MAP_NAME)
	local hub = if hubMap then hubMap:FindFirstChild(Hub.GEOMETRY) else nil
	local hubBus = if hub then hub:FindFirstChild("TeamBus") else nil
	if hubBus and hubBus:IsA("Model") then
		table.insert(list, hubBus)
	end
	local maps = workspace:FindFirstChild("Maps")
	if maps then
		for _, map in maps:GetChildren() do
			local bus = map:FindFirstChild("TeamBus")
			if bus and bus:IsA("Model") then
				table.insert(list, bus)
			end
		end
	end
	return list
end

-- Le bus le plus proche (hub ou carte d'arrivée).
local function nearestBus(): Model?
	local root = rootPart()
	if not root then
		return nil
	end
	local best: Model? = nil
	local bestDistance = math.huge
	for _, bus in busCandidates() do
		if bus.PrimaryPart then
			local distance = (root.Position - bus.PrimaryPart.Position).Magnitude
			if distance < bestDistance then
				bestDistance = distance
				best = bus
			end
		end
	end
	return best
end

local function nearestBusPoint(): BasePart?
	local root = rootPart()
	if not root then
		return nil
	end
	local points: { BasePart } = {}
	-- Repère du hub (posé à côté du modèle TeamBus, pas dedans).
	local hubPoint = Hub.part(Hub.BUS_POINT)
	if hubPoint then
		table.insert(points, hubPoint)
	end
	-- Repères des bus de retour (créés dans le modèle par HubService).
	for _, bus in busCandidates() do
		local point = bus:FindFirstChild(Hub.BUS_POINT)
		if point and point:IsA("BasePart") then
			table.insert(points, point)
		end
	end
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, point in points do
		local distance = (root.Position - point.Position).Magnitude
		if distance < bestDistance then
			bestDistance = distance
			best = point
		end
	end
	return best
end

local function prepareDoors(bus: Model)
	-- Referme les portes du bus précédent avant de changer de modèle.
	for _, door in doors do
		door.part.CFrame = door.closed
	end
	table.clear(doors)
	doorOpen = false
	local body = bus:FindFirstChild("Bus_Body")
	local left, right = bus:FindFirstChild("Bus_DoorLeft"), bus:FindFirstChild("Bus_DoorRight")
	if
		not body
		or not body:IsA("BasePart")
		or not left
		or not left:IsA("BasePart")
		or not right
		or not right:IsA("BasePart")
	then
		warn("[Bus] Bus_Body / portes introuvables : le menu reste utilisable, pas d'animation de porte.")
		return
	end
	local bodyPart = body :: BasePart
	local outwardVector = (left :: BasePart).Position - bodyPart.Position
	local outward = Vector3.new(outwardVector.X, 0, outwardVector.Z).Unit
	-- Coulissement le long du bus (axe droit du châssis), quel que soit le lieu.
	local rightVector = bodyPart.CFrame.RightVector
	local east = Vector3.new(rightVector.X, 0, rightVector.Z).Unit
	for _, entry in { { left, -1 }, { right, 1 } } do
		local part = entry[1] :: BasePart
		local side = entry[2] :: number
		table.insert(doors, {
			part = part,
			closed = part.CFrame,
			open = part.CFrame + outward * PUSH_OUT + east * side * SLIDE,
		})
	end
end

local function setDoor(open: boolean)
	if open == doorOpen then
		return
	end
	doorOpen = open
	for _, door in doors do
		TweenService:Create(door.part, DOOR_TWEEN, { CFrame = if open then door.open else door.closed })
			:Play()
	end
end

-- ─── Image de fond (illustration téléversée, sinon dégradé nuit + accent) ───

local function buildArt(parent: Instance, imageKey: string, accent: Color3): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Art"
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundColor3 = color.night
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.ZIndex = 0
	holder.Parent = parent
	local id = UIImages.get(imageKey)
	if id then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromScale(1, 1)
		img.BackgroundTransparency = 1
		img.ScaleType = Enum.ScaleType.Crop
		img.Image = id
		img.Parent = holder
	else
		local glow = Instance.new("Frame")
		glow.Size = UDim2.fromScale(1, 1)
		glow.BackgroundColor3 = accent
		glow.BackgroundTransparency = 0.82
		glow.BorderSizePixel = 0
		glow.Parent = holder
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = 90
		gradient.Transparency =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
		gradient.Parent = glow
	end
	return holder
end

-- ─── Menu des destinations ─────────────────────────────────────────────────

local function currentDestination(): Destination?
	local location = player:GetAttribute("Location")
	if location == "Academy" or location == "Stadium" or location == "Office" then
		return location
	end
	if location == "Field" then
		return "Field"
	end
	return nil
end

local function closeMenu()
	if menu then
		menu:Destroy()
		menu = nil
	end
end

-- Déclaré avant le menu (appelé au clic sur « Partir »), défini plus bas.
local startTravel: (destination: Destination) -> ()

local function openMenu()
	if menu or travelling then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	closeMenu()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BusTravel"
	gui.DisplayOrder = 30
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	menu = gui
	inputBlocker(gui, 0)

	local here = currentDestination()
	local chosen: Destination? = nil
	for _, destination in Travel.LIST do
		if destination.id ~= here then
			chosen = destination.id
			break
		end
	end

	local artHolder = Instance.new("Frame")
	artHolder.Size = UDim2.fromScale(1, 1)
	artHolder.BackgroundTransparency = 1
	artHolder.ZIndex = 0
	artHolder.Parent = gui

	C.veil(gui, "left", 1)
	C.veil(gui, "bottom", 1)
	C.veil(gui, "top", 1)
	C.veil(gui, "full", 0.35)

	-- Titre (haut gauche).
	local header = Instance.new("Frame")
	header.BackgroundTransparency = 1
	header.Position = UDim2.fromOffset(72, 56)
	header.Size = UDim2.new(0.5, 0, 0, 0)
	header.AutomaticSize = Enum.AutomaticSize.Y
	header.ZIndex = 5
	header.Parent = gui
	C.list(header, 6)
	C.tag(header, "VOYAGE", 1)
	local title = C.text({
		text = "OÙ VA L'ÉQUIPE ?",
		font = font.title,
		size = 44,
		color = color.text,
		order = 2,
		parent = header,
	})
	title.TextWrapped = true
	-- (filet or Gala retiré : charte Arène)

	-- Colonne des destinations (gauche).
	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0, 0.5)
	column.Position = UDim2.new(0, 72, 0.56, 0)
	column.Size = UDim2.new(0, 380, 0, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.ZIndex = 6
	column.Parent = gui
	C.list(column, 12)

	-- Boutons en bas à droite.
	local actions = Instance.new("Frame")
	actions.BackgroundTransparency = 1
	actions.AnchorPoint = Vector2.new(1, 1)
	actions.Position = UDim2.new(1, -64, 1, -56)
	actions.Size = UDim2.fromOffset(300, 0)
	actions.AutomaticSize = Enum.AutomaticSize.Y
	actions.ZIndex = 10
	actions.Parent = gui
	local actionsList = C.list(actions, 12)
	actionsList.HorizontalAlignment = Enum.HorizontalAlignment.Right

	-- PARTIR = PressButton cyan (destination en sous-titre), RESTER = bouton secondaire.
	local partir = C.pressButton(actions, Vector2.new(280, 66), color.cyan, color.cyanDeep, "PARTIR")
	partir.frame.LayoutOrder = 1
	local primary = {
		button = partir.button,
		setAction = function(text: string)
			partir.setAction(ClubName.upper(text))
		end,
		setCost = function(text: string?, _: boolean?)
			partir.setCost(if text then ClubName.upper(text) else "")
		end,
		setEnabled = partir.setEnabled,
	}
	local secondary = C.secondaryButton(actions, "Rester", 2)
	secondary.Size = UDim2.fromOffset(280, 38)

	-- Échelle § 10 (hauteur / 720, bornée) pour le titre, la colonne et les boutons.
	local function scaled(target: GuiObject)
		local uiScale = Instance.new("UIScale")
		uiScale.Parent = target
		local function fit()
			local height = gui.AbsoluteSize.Y
			uiScale.Scale = if height > 0 then math.clamp(height / 720, 0.6, 1.5) else 1
		end
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
	end
	scaled(header)
	scaled(column)
	scaled(actions)

	type Card = { scale: UIScale, stroke: UIStroke, id: Destination, locked: boolean, background: TextButton }
	local cards: { Card } = {}

	local function refresh()
		for _, card in cards do
			local isChosen = chosen == card.id
			card.scale.Scale = if isChosen then 1.05 else 1
			card.stroke.Transparency = if isChosen then 0 else 0.6
			card.stroke.Thickness = if isChosen then 2 else 1.3
			if not card.locked and card.id ~= here then
				card.background.BackgroundTransparency = if isChosen then 0.18 else 0.45
			end
		end
		local destination = if chosen then Travel.BY_ID[chosen] else nil
		primary.setAction(if destination then "Partir" else "Choisis une destination")
		primary.setCost(if destination then destination.label else nil, false)
		primary.setEnabled(destination ~= nil and not travelling)
	end

	local function showBackground(id: Destination)
		for _, child in artHolder:GetChildren() do
			child:Destroy()
		end
		local destination = Travel.BY_ID[id]
		if not destination then
			return
		end
		local accent = Theme.Accent[destination.accent] or color.cyan
		buildArt(artHolder, destination.image, accent)
	end

	for _, destination in Travel.LIST do
		local locked = destinationLocked(destination)
		local isHere = destination.id == here
		local card = Instance.new("TextButton")
		card.Name = "Card_" .. destination.id
		card.AutoButtonColor = false
		card.BorderSizePixel = 0
		card.BackgroundColor3 = color.night
		card.BackgroundTransparency = if isHere or locked then 0.7 else 0.45
		card.Size = UDim2.new(1, 0, 0, 92)
		card.Text = ""
		card.ZIndex = 7
		card.Parent = column
		local stroke = C.stroke(card, color.cyan, 1.3)
		stroke.Transparency = 0.6
		local scale = Instance.new("UIScale")
		scale.Parent = card

		local thumb = Instance.new("ImageLabel")
		thumb.Position = UDim2.fromOffset(12, 12)
		thumb.Size = UDim2.fromOffset(116, 68)
		thumb.BackgroundColor3 = Theme.Accent[destination.accent] or color.night
		thumb.BackgroundTransparency = 0.7
		thumb.BorderSizePixel = 0
		thumb.ScaleType = Enum.ScaleType.Crop
		local thumbId = UIImages.get(destination.image)
		if thumbId then
			thumb.Image = thumbId
			thumb.BackgroundTransparency = 0
		end
		thumb.ZIndex = 8
		thumb.Parent = card
		-- (angles droits : charte Arène)
		C.stroke(thumb, color.cyan, 1).Transparency = 0.5

		local name = C.text({
			text = destination.label,
			font = font.title,
			size = 17,
			color = color.text,
			parent = card,
		})
		name.AutomaticSize = Enum.AutomaticSize.None
		name.Size = UDim2.new(1, -152, 0, 24)
		name.Position = UDim2.fromOffset(142, 18)
		name.ZIndex = 8
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		if isHere or locked then
			name.TextColor3 = color.dim
		end

		local subtitle = C.text({
			text = destination.subtitle,
			font = font.subtitle,
			size = 13,
			color = color.cyan,
			parent = card,
		})
		subtitle.AutomaticSize = Enum.AutomaticSize.None
		subtitle.Size = UDim2.new(1, -152, 0, 20)
		subtitle.Position = UDim2.fromOffset(142, 44)
		subtitle.ZIndex = 8
		subtitle.TextWrapped = false

		local tagText = if isHere then "VOUS ÊTES ICI" elseif locked then "VERROUILLÉ" else nil
		if tagText then
			local tag = C.tag(card, tagText, 0)
			tag.AnchorPoint = Vector2.new(1, 0)
			tag.Position = UDim2.new(1, -12, 1, -34)
			tag.ZIndex = 9
		end

		card.Activated:Connect(function()
			if isHere or locked or travelling then
				return
			end
			chosen = destination.id
			showBackground(destination.id)
			refresh()
		end)
		card.MouseEnter:Connect(function()
			if not isHere and not locked then
				scale.Scale = if chosen == destination.id then 1.05 else 0.99
			end
		end)
		card.MouseLeave:Connect(function()
			scale.Scale = if chosen == destination.id then 1.05 else 1
		end)

		table.insert(cards, {
			scale = scale,
			stroke = stroke,
			id = destination.id,
			locked = locked,
			background = card,
		})
	end

	secondary.Activated:Connect(closeMenu)
	primary.button.Activated:Connect(function()
		if travelling or not chosen then
			return
		end
		startTravel(chosen :: Destination)
	end)

	refresh()
	if chosen then
		showBackground(chosen :: Destination)
	end
	C.popIn(artHolder)
end

-- ─── Transition de voyage ──────────────────────────────────────────────────

startTravel = function(destination: Destination)
	if travelling then
		return
	end
	travelling = true
	local destinationDef = Travel.BY_ID[destination]
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	closeMenu()

	local gui = Instance.new("ScreenGui")
	gui.Name = "BusTransition"
	gui.DisplayOrder = 60
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.Parent = playerGui
	inputBlocker(gui, 0)

	-- Fondu au noir (0,3 s).
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.ZIndex = 1
	black.Parent = gui
	local blackIn =
		TweenService:Create(black, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { BackgroundTransparency = 0 })
	blackIn:Play()
	blackIn.Completed:Wait()

	-- Carte de chargement Gala.
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(560, 220)
	card.BackgroundColor3 = color.night
	card.BackgroundTransparency = 0.15
	card.BorderSizePixel = 0
	card.ZIndex = 2
	card.Parent = gui
	C.stroke(card, color.cyan, 1.5).Transparency = 0.2
	C.padding(card, 28, 24)
	C.list(card, 6)
	if destinationDef then
		local id = UIImages.get(destinationDef.image)
		if id then
			local art = Instance.new("ImageLabel")
			art.AnchorPoint = Vector2.new(1, 0)
			art.Position = UDim2.new(1, 0, 0, 0)
			art.Size = UDim2.fromOffset(200, 90)
			art.BackgroundTransparency = 1
			art.ScaleType = Enum.ScaleType.Crop
			art.Image = id
			art.ZIndex = 3
			art.Parent = card
		end
		C.tag(card, "VOYAGE", 1)
		C.text({
			text = destinationDef.label,
			font = font.title,
			size = 30,
			color = color.text,
			order = 2,
			parent = card,
		})
		-- (filet Gala retiré)
		C.text({
			text = "L'équipe prend la route…",
			font = font.subtitle,
			size = 16,
			color = color.cyan,
			order = 4,
			parent = card,
		})
	end
	C.popIn(card)

	-- Laisse la carte s'afficher, puis le voyage est validé par le serveur.
	task.wait(0.6)
	if onChoose then
		task.spawn(onChoose, destination)
	end
	task.wait(0.6)

	-- Fondu d'entrée (0,4 s).
	card:Destroy()
	local out =
		TweenService:Create(black, TweenInfo.new(0.4, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
	out:Play()
	out.Completed:Wait()
	gui:Destroy()
	travelling = false
end

-- ─── API ───────────────────────────────────────────────────────────────────

-- StationZones a détecté l'entrée dans la zone du bus : porte ouverte, menu des destinations.
function BusTravel.board()
	if menu or travelling then
		return
	end
	activePoint = nearestBusPoint()
	local bus = nearestBus()
	-- Ne recalcule les portes fermées que si l'on change de bus (sinon on mémoriserait une position ouverte).
	if bus and (bus ~= currentBus or #doors == 0) then
		currentBus = bus
		prepareDoors(bus)
	end
	setDoor(true)
	lastNear = os.clock()
	openMenu()
end

function BusTravel.isMenuOpen(): boolean
	return menu ~= nil
end

-- Profil du coach (palier de Notoriété) pour les destinations verrouillées.
function BusTravel.setProfile(newProfile: any)
	profile = newProfile
end

function BusTravel.close()
	closeMenu()
end

function BusTravel.isTravelling(): boolean
	return travelling
end

function BusTravel.start(choose: (Destination) -> ())
	onChoose = choose
	task.spawn(function()
		local sinceScan = math.huge
		while true do
			local root = rootPart()
			-- Recherche du bus la plus proche toutes les 2 s (parcours de carte coûteux).
			sinceScan += 0.2
			if sinceScan >= 2 then
				sinceScan = 0
				local found = nearestBus()
				if found and found ~= currentBus then
					currentBus = found
					prepareDoors(found)
				end
			end
			local near = false
			if root then
				for _, door in doors do
					if (root.Position - door.closed.Position).Magnitude < OPEN_DISTANCE then
						near = true
					end
				end
			end
			local inZone = menu ~= nil
				and activePoint ~= nil
				and root ~= nil
				and (root.Position - activePoint.Position).Magnitude <= Hub.BUS_ZONE_RADIUS + 3
			if near or inZone then
				lastNear = os.clock()
				setDoor(true)
			elseif doorOpen and os.clock() - lastNear > CLOSE_DELAY then
				setDoor(false)
			end
			-- Sortir de la zone du bus referme le menu.
			if menu and activePoint and root then
				local offset = root.Position - activePoint.Position
				if Vector3.new(offset.X, 0, offset.Z).Magnitude > Hub.BUS_ZONE_RADIUS + 3 then
					closeMenu()
				end
			end
			task.wait(0.2)
		end
	end)
end

-- Pour l'avenir (réutiliser le bus ailleurs) : modèle du bus courant.
BusTravel.busModel = function(): Model?
	return currentBus
end

return BusTravel
