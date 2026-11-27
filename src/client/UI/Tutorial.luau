--!strict
-- Tutoriel guidé : boîte de dialogue de la manager + flèche qui désigne le bouton à toucher.
-- Une étape à la fois ; la progression est sauvegardée par le serveur (AdvanceTutorial).
-- Pendant une étape, seul le bouton désigné du HUD est actif (codes des jeux populaires).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TutorialConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Tutorial"))

local Theme = require(script.Parent.Theme)
local C = require(script.Parent.Components)

local AdvanceTutorial =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AdvanceTutorial") :: RemoteFunction

local color = Theme.Color
local font = Theme.Font

export type Options = {
	-- Renvoie l'élément à désigner pour la cible de l'étape (selon ce qui est ouvert), ou nil.
	resolveTarget: (target: TutorialConfig.Target) -> GuiObject?,
	-- Renvoie la pièce d'une station du terrain (avec son attachement « Guide »), pour le faisceau 3D.
	resolveStation: ((stationId: string) -> BasePart?)?,
	-- Verrouille le HUD : `active` = une étape est en cours ; `target` = seul bouton autorisé
	-- (nil pendant une étape = aucun bouton, on lit la manager).
	lockHud: (target: TutorialConfig.Target?, active: boolean) -> (),
}

export type Controller = {
	setProfile: (profile: any) -> (),
	notify: (event: TutorialConfig.Advance) -> (),
	setDialogHidden: (hidden: boolean) -> (), -- une fiche est ouverte : seule la flèche reste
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

	-- Boîte de dialogue (bas de l'écran)
	local column = Instance.new("Frame")
	column.BackgroundTransparency = 1
	column.AnchorPoint = Vector2.new(0.5, 1)
	column.Position = UDim2.new(0.5, 0, 1, -14)
	column.Size = UDim2.new(0.6, 0, 0, 0)
	column.AutomaticSize = Enum.AutomaticSize.Y
	column.Visible = false
	column.Parent = gui
	local limit = Instance.new("UISizeConstraint")
	limit.MinSize = Vector2.new(320, 0)
	limit.MaxSize = Vector2.new(560, math.huge)
	limit.Parent = column

	local holder, card = C.paperCard(column)
	C.padding(card, 18, 14)
	C.list(card, 8)
	local nameTag = Instance.new("Frame")
	nameTag.BackgroundColor3 = color.kraft
	nameTag.BorderSizePixel = 0
	nameTag.AnchorPoint = Vector2.new(0, 1)
	nameTag.Position = UDim2.fromOffset(14, 4)
	nameTag.Size = UDim2.fromOffset(230, 26)
	nameTag.ZIndex = 3
	nameTag.Parent = holder
	C.stroke(nameTag)
	local nameLabel = C.text({
		text = ("%s — %s"):format(TutorialConfig.SPEAKER, string.upper(TutorialConfig.SPEAKER_ROLE)),
		font = font.label,
		size = 14,
		align = Enum.TextXAlignment.Center,
		parent = nameTag,
	})
	nameLabel.AutomaticSize = Enum.AutomaticSize.None
	nameLabel.Size = UDim2.fromScale(1, 1)
	nameLabel.TextYAlignment = Enum.TextYAlignment.Center

	local message = C.text({ text = "", font = font.hand, size = 22, order = 1, parent = card })
	local nextSlot = Instance.new("Frame")
	nextSlot.BackgroundTransparency = 1
	nextSlot.Size = UDim2.fromOffset(180, 50 + Theme.BUTTON_DEPTH)
	nextSlot.LayoutOrder = 2
	nextSlot.Parent = card
	local nextButton = C.button(nextSlot, "SUIVANT", color.pitch, 1)

	-- Flèche + cadre de mise en évidence qui suivent la cible
	local highlight = Instance.new("Frame")
	highlight.BackgroundTransparency = 1
	highlight.Visible = false
	highlight.ZIndex = 5
	highlight.Parent = gui
	local highlightStroke = C.stroke(highlight, color.lightning, 5)

	local arrow = Instance.new("TextLabel")
	arrow.BackgroundTransparency = 1
	arrow.Size = UDim2.fromOffset(56, 56)
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.FontFace = font.display
	arrow.TextSize = 54
	arrow.TextColor3 = color.lightning
	arrow.TextStrokeColor3 = color.ink
	arrow.TextStrokeTransparency = 0
	arrow.Visible = false
	arrow.ZIndex = 6
	arrow.Parent = gui

	-- ─── État ──────────────────────────────────────────────────────────────

	local profile: any = nil
	local done = 0 -- étapes terminées (optimiste, réaligné sur le profil)
	local dialogHidden = false
	local suspended = false
	local sending = false

	local function currentStep(): TutorialConfig.Step?
		if profile == nil or type(profile.firstName) ~= "string" then
			return nil
		end
		return TutorialConfig.get(done + 1)
	end

	local function refresh()
		local step = currentStep()
		options.lockHud(if step then step.target else nil, step ~= nil)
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
		nextButton.Text = if done + 1 == #TutorialConfig.STEPS then "TERMINER" else "SUIVANT"
		local wasVisible = column.Visible
		column.Visible = not dialogHidden and not suspended
		if column.Visible and not wasVisible then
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

	-- Guide 3D vers une station du terrain : faisceau depuis le personnage + surbrillance de la station.
	local beam = Instance.new("Beam")
	beam.Color = ColorSequence.new(color.lightning)
	beam.Width0, beam.Width1 = 1.4, 1.4
	beam.FaceCamera = true
	beam.LightEmission = 0.6
	beam.Transparency = NumberSequence.new(0.15)
	beam.Segments = 24
	beam.CurveSize0, beam.CurveSize1 = 6, -6
	beam.TextureSpeed = 1.5
	beam.Enabled = false
	local stationHighlight = Instance.new("Highlight")
	stationHighlight.FillColor = color.lightning
	stationHighlight.FillTransparency = 0.55
	stationHighlight.OutlineColor = color.white
	stationHighlight.Enabled = false
	local guideFrom: Attachment? = nil

	local function updateWorldGuide(stationId: string?)
		local station = if stationId and options.resolveStation
			then options.resolveStation(stationId)
			else nil
		local guideTo = if station then station:FindFirstChild("Guide") else nil
		local character = game:GetService("Players").LocalPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not station or not guideTo or not guideTo:IsA("Attachment") or not root then
			beam.Enabled = false
			stationHighlight.Enabled = false
			return
		end
		if guideFrom == nil or guideFrom.Parent ~= root then
			local attachment = Instance.new("Attachment")
			attachment.Name = "TutorialGuide"
			attachment.Position = Vector3.new(0, -2, 0)
			attachment.Parent = root
			guideFrom = attachment
		end
		beam.Attachment0 = guideFrom
		beam.Attachment1 = guideTo
		beam.Parent = station
		beam.Enabled = true
		stationHighlight.Adornee = station
		stationHighlight.Parent = station
		stationHighlight.Enabled = true
	end

	-- Suivi de la cible, image par image (la cible peut bouger ou changer de taille).
	RunService.RenderStepped:Connect(function()
		local step = currentStep()
		updateWorldGuide(if step and not suspended then TutorialConfig.stationOf(step.target) else nil)
		local target = if step
				and step.target
				and not suspended
			then options.resolveTarget(step.target)
			else nil
		if target == nil or target.AbsoluteSize.X <= 0 then
			highlight.Visible = false
			arrow.Visible = false
			return
		end
		local pos = target.AbsolutePosition
		local size = target.AbsoluteSize
		local bounce = math.sin(os.clock() * 6) * 6
		highlight.Visible = true
		highlight.Position = UDim2.fromOffset(pos.X - 4, pos.Y - 4)
		highlight.Size = UDim2.fromOffset(size.X + 8, size.Y + 8)
		highlightStroke.Transparency = 0.25 + 0.25 * math.sin(os.clock() * 6)
		arrow.Visible = true
		local screen = gui.AbsoluteSize
		if pos.X + size.X / 2 < screen.X * 0.35 then
			-- Cible à gauche (menu) : flèche à droite, pointée vers elle.
			arrow.Text = "◀"
			arrow.Position = UDim2.fromOffset(pos.X + size.X + 34 + bounce, pos.Y + size.Y / 2)
		else
			-- Cible au centre (bouton d'une fiche) : flèche au-dessus, pointée vers le bas.
			arrow.Text = "▼"
			arrow.Position = UDim2.fromOffset(pos.X + size.X / 2, pos.Y - 30 + bounce)
		end
	end)

	return {
		setProfile = function(newProfile: any)
			profile = newProfile
			if type(newProfile.tutorialStep) == "number" and not sending then
				done = math.max(done, newProfile.tutorialStep)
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
