--!strict
-- FIELD-001 : capitaines adverses à défier sur chaque terrain (Config/FieldOpponents), côté client uniquement.
-- Un joueur R15 (gabarit des matchs) aux couleurs de l'équipe, en attente, avec son étiquette (équipe, niveau) et une
-- invite « DÉFIER ». Le serveur revalide le lieu et la distance au lancement (StartMatch « field »).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FieldOpponents =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("FieldOpponents"))
local MatchAnims =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("MatchAnims"))
local Npcs = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Npcs"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local MatchAnimator = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchAnimator"))
local MatchRig = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local player = Players.LocalPlayer

local FieldNPCs = {}

local challengeCallback: ((id: string) -> ())? = nil
local talkCallback: ((npcId: string) -> ())? = nil
local folder: Folder? = nil
local built: { [string]: Model } = {}

-- Au-dessus des PNJ : un logo de Design, jamais de texte (créateur, 2026-12-07 : « ne mets pas d'écritures
-- pareilles pour les PNJ »). Clés Config/UIImages : npc_logo_4v4 (capitaines 4v4), npc_logo_routes (les 2 PNJ des routes).
-- Tant que le logo n'est pas livré, rien n'est affiché (l'invite de proximité reste).
type Floating = { billboard: BillboardGui, icon: ImageLabel, scale: UIScale, anchor: BasePart, phase: number }
local floating: { Floating } = {}
local FLOAT = { height = 3, bob = 0.25, sway = 4, breathe = 0.04, period = 2.4, range = 90 }

local function logo(anchor: BasePart, key: string, level: number?)
	local image = UIImages.get(key)
	if not image then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NpcLogo"
	billboard.Size = UDim2.fromOffset(72, 72)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, FLOAT.height, 0)
	billboard.MaxDistance = FLOAT.range
	billboard.Parent = anchor
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromScale(1, 1)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = image
	icon.Parent = billboard
	if level then
		local number = Instance.new("TextLabel")
		number.Name = "Level"
		number.BackgroundTransparency = 1
		number.AnchorPoint = Vector2.new(0.5, 0.5)
		number.Position = UDim2.fromScale(0.5, 0.52)
		number.Size = UDim2.fromScale(0.62, 0.5)
		number.FontFace = Theme.Font.display
		number.TextScaled = true
		number.Text = tostring(level)
		number.TextColor3 = Color3.new(1, 1, 1)
		number.TextStrokeColor3 = Color3.fromHex("0B1430")
		number.TextStrokeTransparency = 0
		number.ZIndex = 2
		number.Parent = icon
	end
	local scale = Instance.new("UIScale")
	scale.Parent = icon
	-- Phase dérivée du nom du PNJ, dans [0 ; 1[ : les logos ne flottent pas ensemble.
	local name = anchor.Parent and anchor.Parent.Name or key
	local hash = 0
	for i = 1, #name do
		hash = (hash * 31 + string.byte(name, i)) % 1000
	end
	table.insert(
		floating,
		{ billboard = billboard, icon = icon, scale = scale, anchor = anchor, phase = hash / 1000 }
	)
end

-- Flottaison des logos (créateur, via Design [CR-DESIGN-NPC-FLOAT]) : boucle de 2,4 s calculée chaque image,
-- une seule boucle pour tous ; seuls les logos à moins de 90 studs sont mis à jour ; figés si animations réduites.
local function animateLogos()
	local camera = workspace.CurrentCamera
	local t = os.clock()
	for index = #floating, 1, -1 do
		local f = floating[index]
		if not f.billboard.Parent then
			table.remove(floating, index)
		elseif Theme.reducedMotion then
			f.billboard.StudsOffsetWorldSpace = Vector3.new(0, FLOAT.height, 0)
			f.icon.Rotation = 0
			f.scale.Scale = 1
		elseif camera and (camera.CFrame.Position - f.anchor.Position).Magnitude < FLOAT.range then
			local a = 2 * math.pi * (t / FLOAT.period + f.phase)
			f.billboard.StudsOffsetWorldSpace = Vector3.new(0, FLOAT.height + FLOAT.bob * math.sin(a), 0)
			f.icon.Rotation = FLOAT.sway * math.sin(a + math.pi / 2)
			f.scale.Scale = 1 + FLOAT.breathe * (0.5 + 0.5 * math.sin(a))
		end
	end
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
	logo(anchor, "npc_logo_4v4")

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "DÉFIER"
	prompt.ObjectText = `Niveau {o.level} · 4 contre 4`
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

-- PNJ à qui l'on parle (Config/Npcs) : la manager Lina (quêtes) et les PNJ des routes. Invite « PARLER » ; la touche E
-- ouvre le dialogue (voir NpcTalk), qui passe par TalkToNpc.
-- Modèle vierge (créateur, 2026-12-07 : « pas de modèle particulier pour l'instant, prends un modèle vierge »).
local KEEPER_SHIRT = Color3.fromHex("A3A2A5")
local KEEPER_SHORTS = Color3.fromHex("A3A2A5")

-- Logo flottant : un par type de PNJ (routes : npc_logo_routes ; manager Lina : npc_logo_manager).
local function buildNpc(npc: Npcs.Npc, parent: Folder)
	local at, facing = npc.position, npc.facing
	if not at or not facing then
		return
	end
	local model = MatchRig.build({ shirt = KEEPER_SHIRT, shorts = KEEPER_SHORTS }, "Npc_" .. npc.id, "R15")
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return
	end
	model.Parent = parent
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local height = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local position = at + Vector3.new(0, height, 0)
	root.CFrame = CFrame.lookAt(position, position + facing)

	local head = model:FindFirstChild("Head")
	local anchor: BasePart = if head and head:IsA("BasePart") then head else root
	if npc.routes then
		logo(anchor, "npc_logo_routes")
	else
		logo(anchor, "npc_logo_manager")
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "PARLER"
	prompt.ObjectText = if npc.routes then "Routes de match" else "Manager"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Npcs.RANGE
	prompt.RequiresLineOfSight = false
	local promptPart = Instance.new("Part")
	promptPart.Name = "PromptAnchor"
	promptPart.Anchored = true
	promptPart.CanCollide = false
	promptPart.CanTouch = false
	promptPart.Transparency = 1
	promptPart.Size = Vector3.new(2, 2, 2)
	promptPart.CFrame = CFrame.new(at + Vector3.new(0, 3, 0))
	promptPart.Parent = model
	prompt.Parent = promptPart
	prompt.Triggered:Connect(function()
		if talkCallback then
			talkCallback(npc.id)
		end
	end)

	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		local anim = MatchAnimator.new(model, MatchAnims, "MatchAnims")
		anim.play("Idle")
	end
	built[npc.id] = model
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
	for _, npc in Npcs.LIST do
		local model = built[npc.id]
		if npc.location == location and npc.position then
			if not model or not model.Parent then
				buildNpc(npc, parent)
			end
		elseif model then
			model:Destroy()
			built[npc.id] = nil
		end
	end
end

-- Pendant un match 3D, les capitaines sont masqués (ils seraient au bord de la zone de jeu).
local function setVisible(visible: boolean)
	if folder then
		folder.Parent = if visible then workspace else nil
	end
end

function FieldNPCs.onTalk(callback: (npcId: string) -> ())
	talkCallback = callback
end

-- Pièce d'ancrage d'un PNJ construit (id de Config/Npcs, ou id de capitaine 4v4) : cible de guide.
function FieldNPCs.partOf(id: string): BasePart?
	local model = built[id]
	local part = if model then model:FindFirstChild("PromptAnchor") else nil
	return if part and part:IsA("BasePart") then part else nil
end

-- Tête du PNJ (cadrage de la caméra pendant un dialogue).
function FieldNPCs.headOf(id: string): BasePart?
	local model = built[id]
	local head = if model then model:FindFirstChild("Head") else nil
	return if head and head:IsA("BasePart") then head else FieldNPCs.partOf(id)
end

function FieldNPCs.onChallenge(callback: (id: string) -> ())
	challengeCallback = callback
end

function FieldNPCs.start()
	refresh()
	RunService.RenderStepped:Connect(animateLogos)
	player:GetAttributeChangedSignal("Location"):Connect(function()
		task.delay(0.5, refresh) -- laisse le streaming charger le sol du lieu
	end)
	player:GetAttributeChangedSignal("Match3DActive"):Connect(function()
		setVisible(player:GetAttribute("Match3DActive") ~= true)
	end)
end

return FieldNPCs
