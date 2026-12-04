--!strict
-- FIELD-001 : capitaines adverses à défier sur chaque terrain (Config/FieldOpponents), côté client uniquement.
-- Un joueur R15 (gabarit des matchs) aux couleurs de l'équipe, en attente, avec son étiquette (équipe, niveau) et une
-- invite « DÉFIER ». Le serveur revalide le lieu et la distance au lancement (StartMatch « field »).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FieldOpponents =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("FieldOpponents"))
local MatchAnims =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("MatchAnims"))

local MatchAnimator = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchAnimator"))
local MatchRig = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer

local FieldNPCs = {}

local challengeCallback: ((id: string) -> ())? = nil
local folder: Folder? = nil
local built: { [string]: Model } = {}

local function label(parent: Instance, text: string, y: number, h: number, face: Font, tint: Color3)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(0, y)
	l.Size = UDim2.new(1, 0, 0, h)
	l.FontFace = face
	l.TextScaled = true
	l.TextColor3 = tint
	l.TextStrokeColor3 = Theme.Color.night
	l.TextStrokeTransparency = 0.1
	l.Text = text
	l.Parent = parent
end

local function build(o: FieldOpponents.Opponent, parent: Folder)
	local model = MatchRig.build({ shirt = o.shirt, shorts = o.shorts }, "FieldNPC_" .. o.id, "R15")
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return
	end
	model.Parent = parent
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local height = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local position = o.position + Vector3.new(0, height, 0)
	root.CFrame = CFrame.lookAt(position, position + o.facing)

	local head = model:FindFirstChild("Head")
	local anchor: BasePart = if head and head:IsA("BasePart") then head else root
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FieldName"
	billboard.Size = UDim2.fromOffset(230, 52)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.4, 0)
	billboard.MaxDistance = 80
	billboard.Parent = anchor
	label(billboard, string.upper(o.team), 0, 26, Theme.Font.world, Theme.Color.cyan)
	label(billboard, ("%s · NIV. %d"):format(o.captain, o.level), 26, 22, Theme.Font.ui, Theme.Color.white)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "DÉFIER"
	prompt.ObjectText = ("%s · 4 contre 4"):format(o.team)
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = FieldOpponents.RANGE
	prompt.RequiresLineOfSight = false
	-- Invite sur une pièce invisible à part : posée sur le HumanoidRootPart du rig, elle ne s'affichait jamais.
	local promptPart = Instance.new("Part")
	promptPart.Name = "PromptAnchor"
	promptPart.Anchored = true
	promptPart.CanCollide = false
	promptPart.CanTouch = false
	promptPart.Transparency = 1
	promptPart.Size = Vector3.new(2, 2, 2)
	promptPart.CFrame = CFrame.new(o.position + Vector3.new(0, 3, 0))
	promptPart.Parent = model
	prompt.Parent = promptPart
	prompt.Triggered:Connect(function()
		if challengeCallback then
			challengeCallback(o.id)
		end
	end)

	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		local anim = MatchAnimator.new(model, MatchAnims, "MatchAnims")
		anim.play("Idle")
	end
	built[o.id] = model
end

-- Construit les capitaines du lieu courant ; les autres sont retirés (pas de rigs animés loin du joueur).
local function refresh()
	local location = player:GetAttribute("Location")
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "FieldNPCs_Client"
		f.Parent = workspace
		folder = f
	end
	local parent = folder :: Folder
	for _, o in FieldOpponents.LIST do
		local model = built[o.id]
		if o.location == location then
			if not model or not model.Parent then
				build(o, parent)
			end
		elseif model then
			model:Destroy()
			built[o.id] = nil
		end
	end
end

-- Pendant un match 3D, les capitaines sont masqués (ils seraient au bord de la zone de jeu).
local function setVisible(visible: boolean)
	if folder then
		folder.Parent = if visible then workspace else nil
	end
end

function FieldNPCs.onChallenge(callback: (id: string) -> ())
	challengeCallback = callback
end

function FieldNPCs.start()
	refresh()
	player:GetAttributeChangedSignal("Location"):Connect(function()
		task.delay(0.5, refresh) -- laisse le streaming charger le sol du lieu
	end)
	player:GetAttributeChangedSignal("Match3DActive"):Connect(function()
		setVisible(player:GetAttribute("Match3DActive") ~= true)
	end)
end

return FieldNPCs
