--!strict
-- Vue selon le lieu du joueur (attribut « Location » posé par le serveur) :
-- • bureau (dans le collège des Tilleuls) : caméra fixe face au coach assis, déplacements et saut coupés, aile du collège
--   et bureaux des autres joueurs masqués localement ;
-- • terrain, Académie : caméra et commandes normales de Roblox (le joueur marche).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local OfficePlacement =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Office"):WaitForChild("OfficePlacement"))

local player = Players.LocalPlayer

local OfficeView = {}

local DEFAULT_FOV = 70

local controls: any = nil

local function getControls(): any
	if controls then
		return controls
	end
	local ok, playerModule = pcall(function()
		return require(
				player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 10) :: ModuleScript
			) :: any
	end)
	if ok and playerModule then
		controls = playerModule:GetControls()
	end
	return controls
end

local function inOffice(): boolean
	local location = player:GetAttribute("Location")
	-- Match 3D lancé depuis le bureau : la caméra du match a la main (sinon les deux caméras se battaient).
	if player:GetAttribute("Match3DActive") == true then
		return false
	end
	-- Seul le bureau garde la caméra fixe. (« College » manquait : envoyé au terrain du collège, on restait filmé
	-- dans le bureau — créateur, 2026-12-03 : « pas d'accès au terrain du collège ».)
	return location ~= "Field"
		and location ~= "College"
		and location ~= "Academy"
		and location ~= "Stadium"
		and location ~= "Nova"
end

local function applyCharacterRules(character: Model?)
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		-- L'état « saut » est géré côté client : interdit au bureau pour rester assis.
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, not inOffice())
	end
end

local function applyLocation()
	local c = getControls()
	if c then
		if inOffice() then
			c:Disable()
		else
			c:Enable()
		end
	end
	applyCharacterRules(player.Character)
	if not inOffice() then
		-- Retour à la caméra normale qui suit le personnage.
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = DEFAULT_FOV
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

-- ─── Bureau dans le collège (ART-005 § 5) : masquage local ─────────────────────────────────────────
-- Tous les bureaux sont au même endroit de l'aile ouest des Tilleuls. Au bureau, le client masque l'aile et la
-- passerelle (elles boucheraient la baie), les bureaux des autres joueurs et les autres coachs assis ; il rétablit
-- tout en sortant. LocalTransparencyModifier ne touche que ce client.

local hidden: { [BasePart]: boolean } = {}
local schoolParts: { BasePart }? = nil

local function hidePart(part: BasePart)
	hidden[part] = true
	part.LocalTransparencyModifier = 1
end

local function hideModel(model: Instance)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			hidePart(d)
		end
	end
end

local function restoreAll()
	for part in hidden do
		if part.Parent then
			part.LocalTransparencyModifier = 0
		end
	end
	table.clear(hidden)
end

-- Pièces du collège à cacher (recherchées une fois : la carte est grande).
local function collectSchoolParts(): { BasePart }
	if schoolParts then
		return schoolParts
	end
	local list: { BasePart } = {}
	local map = workspace:FindFirstChild(OfficePlacement.MAP_NAME)
	if map then
		local names: { [string]: boolean } = {}
		for _, name in OfficePlacement.HIDE_INSIDE do
			names[name] = true
		end
		for _, d in map:GetDescendants() do
			if names[d.Name] then
				if d:IsA("BasePart") then
					table.insert(list, d)
				end
				for _, p in d:GetDescendants() do
					if p:IsA("BasePart") then
						table.insert(list, p)
					end
				end
			end
		end
		schoolParts = list
	end
	return list
end

local function refreshHidden(myOffice: Model?)
	if not inOffice() then
		restoreAll()
		return
	end
	for _, part in collectSchoolParts() do
		hidePart(part)
	end
	local offices = workspace:FindFirstChild("Offices")
	if offices then
		for _, other in offices:GetChildren() do
			if other ~= myOffice then
				hideModel(other)
			end
		end
	end
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("Location") == "Office" and other.Character then
			hideModel(other.Character)
		end
	end
end

function OfficeView.start()
	local camera = workspace.CurrentCamera
	local lastRefresh = 0

	local office: Model? = nil
	local function findOffice(): Model?
		local name = player:GetAttribute("OfficeName")
		local offices = workspace:FindFirstChild("Offices")
		if type(name) ~= "string" or not offices then
			return nil
		end
		return offices:FindFirstChild(name) :: Model?
	end

	-- Pions de la table tactique (boucle de 12 s), animés côté client.
	local pawns: { BasePart } = {}
	local pawnBase: { [BasePart]: CFrame } = {}
	local function collectPawns(model: Model)
		for _, descendant in model:GetDescendants() do
			if
				descendant:IsA("BasePart")
				and string.find(descendant.Name, "^TacticPawn")
				and pawnBase[descendant] == nil
			then
				table.insert(pawns, descendant)
				pawnBase[descendant] = descendant.CFrame
			end
		end
	end

	-- Au bureau, la caméra par défaut reprend la main après une réapparition : on la refixe à chaque image.
	RunService:BindToRenderStep("OfficeCamera", Enum.RenderPriority.Camera.Value + 1, function()
		if not inOffice() then
			return
		end
		if office == nil or office.Parent == nil then
			office = findOffice()
			if office == nil then
				return
			end
		end
		-- Masquage local, rafraîchi chaque seconde (joueurs qui arrivent, personnages qui réapparaissent).
		local now = os.clock()
		if now - lastRefresh > 1 then
			lastRefresh = now
			refreshHidden(office)
		end
		local target = office:GetAttribute("CameraCFrame")
		if typeof(target) ~= "CFrame" then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = target
		local fov = office:GetAttribute("FieldOfView")
		if type(fov) == "number" then
			camera.FieldOfView = fov
		end

		-- Pions tactiques : petits cercles lents autour de leur position de repos.
		collectPawns(office)
		local t = os.clock()
		for i, pawn in pawns do
			local base = pawnBase[pawn]
			if base and pawn.Parent then
				local angle = 2 * math.pi * (t / 12) + i * 0.7
				pawn.CFrame = base * CFrame.new(0.45 * math.cos(angle), 0, 0.45 * math.sin(angle))
			end
		end
	end)

	player:GetAttributeChangedSignal("Location"):Connect(function()
		applyLocation()
		lastRefresh = 0
		if not inOffice() then
			restoreAll() -- sortie du bureau : le collège redevient visible tout de suite
		end
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		applyLocation()
	end)
	task.spawn(applyLocation)
end

return OfficeView
