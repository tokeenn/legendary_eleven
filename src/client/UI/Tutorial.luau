--!strict
-- Tutoriel guidé, une étape à la fois (progression sauvegardée par le serveur : AdvanceTutorial).
-- Guide léger qui ne bloque jamais le jeu : pas d'écran assombri, pas de HUD verrouillé,
-- pas de caméra prise de force. Le joueur fait l'action demandée quand il veut.
-- • Bouton à toucher : anneau qui pulse + flèche, bulle de Lina à côté.
-- • Station du terrain : repère flottant au-dessus de la station (nom, distance, flèche).
-- • Étape de lecture (accueil, victoire) : bulle avec SUIVANT.
-- Charte Arène (UI-012) : bulle nuit penchée + bandeau du guide, Titillium 600 18, SUIVANT = PressButton cyan,
-- flèche = sprite chevron.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TutorialConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local AdvanceTutorial =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AdvanceTutorial") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font
local player = Players.LocalPlayer

local CALLOUT_WIDTH = 330
local GUIDE_REFRESH = 0.4 -- secondes entre deux vérifications du guide 3D (pas à chaque image)

export type Options = {
	-- Renvoie l'élément à désigner pour la cible de l'étape (selon ce qui est ouvert), ou nil.
	resolveTarget: (target: TutorialConfig.Target) -> GuiObject?,
	-- Renvoie la pièce d'une station du terrain (avec son attachement « Guide »), pour le guide 3D.
	resolveStation: ((stationId: string) -> BasePart?)?,
	-- Verrouillage du HUD : toujours désactivé (`active` = false), le joueur garde la main.
	lockHud: (target: TutorialConfig.Target?, active: boolean) -> (),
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
		local height = gui.AbsoluteSize.Y
		bubbleScale.Scale = if height > 0 then math.clamp(height / 720, 0.6, 1.5) else 1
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
		text = string.upper(("%s · %s"):format(TutorialConfig.SPEAKER, TutorialConfig.SPEAKER_ROLE)),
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
	local message =
		C.text({ text = "", font = font.body, size = 18, color = color.white, order = 1, parent = card })
	local nextSlot = Instance.new("Frame")
	nextSlot.BackgroundTransparency = 1
	nextSlot.Size = UDim2.fromOffset(180, 54)
	nextSlot.LayoutOrder = 2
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

	local function refresh()
		local step = currentStep()
		options.lockHud(if step then step.target else nil, false)
		if step == nil then
			column.Visible = false
			return
		end
		local text = step.text
		if string.find(text, "%%s") then
			text = string.format(text, profile.firstName)
		end
		message.Text = text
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
	marker.Size = UDim2.fromOffset(180, 96)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
	marker.AlwaysOnTop = false -- « toujours devant » ne s'affichait pas de façon fiable
	marker.LightInfluence = 0
	marker.ResetOnSpawn = false
	marker.Enabled = false
	local markerTitle = Instance.new("TextLabel")
	markerTitle.BackgroundTransparency = 1
	markerTitle.Size = UDim2.new(1, 0, 0, 22)
	markerTitle.FontFace = font.display
	markerTitle.TextSize = 20
	markerTitle.TextColor3 = color.white
	markerTitle.TextStrokeColor3 = color.ink
	markerTitle.TextStrokeTransparency = 0
	markerTitle.Parent = marker
	local markerDistance = Instance.new("TextLabel")
	markerDistance.BackgroundTransparency = 1
	markerDistance.Position = UDim2.fromOffset(0, 22)
	markerDistance.Size = UDim2.new(1, 0, 0, 18)
	markerDistance.FontFace = font.label
	markerDistance.TextSize = 15
	markerDistance.TextColor3 = color.lightning
	markerDistance.TextStrokeColor3 = color.ink
	markerDistance.TextStrokeTransparency = 0
	markerDistance.Parent = marker
	local markerArrow = Instance.new("TextLabel")
	markerArrow.BackgroundTransparency = 1
	markerArrow.Position = UDim2.fromOffset(0, 40)
	markerArrow.Size = UDim2.new(1, 0, 0, 44)
	markerArrow.FontFace = font.display
	markerArrow.TextSize = 40
	markerArrow.Text = "▼"
	markerArrow.TextColor3 = color.lightning
	markerArrow.TextStrokeColor3 = color.ink
	markerArrow.TextStrokeTransparency = 0
	markerArrow.Parent = marker

	local ARRIVED = 10 -- studs : le joueur est dans la zone de la station

	local function setWorldGuide(station: BasePart?, label: string?)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if not station or not root then
			marker.Enabled = false
			return
		end
		local distance = (root.Position - station.Position).Magnitude
		if marker.Parent ~= station then
			marker.Parent = station -- copie locale : seul ce joueur voit son repère
		end
		markerTitle.Text = label or ""
		markerDistance.Text = ("%d m"):format(math.floor(distance / 3.571 + 0.5))
		marker.Enabled = distance > ARRIVED
	end

	-- Vérification espacée (changement d'étape, déplacement, réapparition), pas à chaque image.
	task.spawn(function()
		while gui.Parent do
			local step = currentStep()
			local stationId = if step and not suspended then TutorialConfig.stationOf(step.target) else nil
			local station = if stationId and options.resolveStation
				then options.resolveStation(stationId)
				else nil
			local label = if station then station:GetAttribute("StationLabel") else nil
			setWorldGuide(station, if type(label) == "string" then label else nil)
			task.wait(GUIDE_REFRESH)
		end
	end)

	-- ─── Placement de la bulle, de l'anneau et de la flèche ────────────────
	RunService.RenderStepped:Connect(function()
		local step = currentStep()
		local active = step ~= nil and not suspended
		local target = if active and step and step.target then options.resolveTarget(step.target) else nil
		local hasTarget = target ~= nil and target.Visible and target.AbsoluteSize.X > 0

		ring.Visible = hasTarget
		arrow.Visible = hasTarget
		column.Visible = active and (hasTarget or not dialogHidden)
		local pulse = math.sin(os.clock() * 5)
		if marker.Enabled then
			markerArrow.Position = UDim2.fromOffset(0, 40 + pulse * 4)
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
			-- Sans bouton à désigner : bulle discrète en bas à droite (laisse le centre de l'écran libre).
			column.Position = UDim2.fromOffset(screen.X - bubble.X - 18, screen.Y - bubble.Y - 18)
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
