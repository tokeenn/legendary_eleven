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
local Routes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Routes"))
local UIImages =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("UIImages"))

local MatchAnimator = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchAnimator"))
local MatchRig = require(script.Parent:WaitForChild("Match"):WaitForChild("MatchRig"))

local player = Players.LocalPlayer

local FieldNPCs = {}

local challengeCallback: ((id: string) -> ())? = nil
local routesCallback: (() -> ())? = nil
local folder: Folder? = nil
local built: { [string]: Model } = {}

-- Au-dessus des PNJ : un logo de Design, jamais de texte (créateur, 2026-12-07 : « ne mets pas d'écritures
-- pareilles pour les PNJ »). Clés Config/UIImages : npc_logo_4v4 (capitaines 4v4), npc_logo_routes (PNJ des routes).
-- Tant que le logo n'est pas livré, rien n'est affiché (l'invite de proximité reste).
local function logo(anchor: BasePart, key: string)
	local image = UIImages.get(key)
	if not image then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "NpcLogo"
	billboard.Size = UDim2.fromOffset(72, 72)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 2.8, 0)
	billboard.MaxDistance = 90
	billboard.Parent = anchor
	local icon = Instance.new("ImageLabel")
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(1, 1)
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Image = image
	icon.Parent = billboard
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

-- PNJ des routes (Config/Routes.KEEPERS) : un PNJ ordinaire à qui on parle ; invite « PARLER », qui ouvre
-- l'arbre des routes de match 11v11 (UI/RoutesUI).
-- Modèle vierge (créateur, 2026-12-07 : « pas de modèle particulier pour l'instant, prends un modèle vierge »).
local KEEPER_SHIRT = Color3.fromHex("A3A2A5")
local KEEPER_SHORTS = Color3.fromHex("A3A2A5")

local function buildKeeper(k: Routes.Keeper, parent: Folder)
	local model =
		MatchRig.build({ shirt = KEEPER_SHIRT, shorts = KEEPER_SHORTS }, "RouteKeeper_" .. k.id, "R15")
	local root = model.PrimaryPart
	if not root then
		model:Destroy()
		return
	end
	model.Parent = parent
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local height = if humanoid then humanoid.HipHeight + root.Size.Y / 2 else 3
	local position = k.position + Vector3.new(0, height, 0)
	root.CFrame = CFrame.lookAt(position, position + k.facing)

	local head = model:FindFirstChild("Head")
	local anchor: BasePart = if head and head:IsA("BasePart") then head else root
	logo(anchor, "npc_logo_routes")

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "PARLER"
	prompt.ObjectText = "Routes de match"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Routes.KEEPER_RANGE
	prompt.RequiresLineOfSight = false
	local promptPart = Instance.new("Part")
	promptPart.Name = "PromptAnchor"
	promptPart.Anchored = true
	promptPart.CanCollide = false
	promptPart.CanTouch = false
	promptPart.Transparency = 1
	promptPart.Size = Vector3.new(2, 2, 2)
	promptPart.CFrame = CFrame.new(k.position + Vector3.new(0, 3, 0))
	promptPart.Parent = model
	prompt.Parent = promptPart
	prompt.Triggered:Connect(function()
		if routesCallback then
			routesCallback()
		end
	end)

	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15 then
		local anim = MatchAnimator.new(model, MatchAnims, "MatchAnims")
		anim.play("Idle")
	end
	built[k.id] = model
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
	for _, k in Routes.KEEPERS do
		local model = built[k.id]
		if k.location == location then
			if not model or not model.Parent then
				buildKeeper(k, parent)
			end
		elseif model then
			model:Destroy()
			built[k.id] = nil
		end
	end
end

-- Pendant un match 3D, les capitaines sont masqués (ils seraient au bord de la zone de jeu).
local function setVisible(visible: boolean)
	if folder then
		folder.Parent = if visible then workspace else nil
	end
end

function FieldNPCs.onRoutes(callback: () -> ())
	routesCallback = callback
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
