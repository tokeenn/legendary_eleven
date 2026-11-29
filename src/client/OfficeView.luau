--!strict
-- Vue selon le lieu du joueur (attribut « Location » posé par le serveur) :
-- • bureau : caméra fixe face au coach assis, déplacements et saut coupés ;
-- • terrain, Académie : caméra et commandes normales de Roblox (le joueur marche).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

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
	return location ~= "Field" and location ~= "Academy" and location ~= "Stadium"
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

function OfficeView.start()
	local camera = workspace.CurrentCamera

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

	player:GetAttributeChangedSignal("Location"):Connect(applyLocation)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		applyLocation()
	end)
	task.spawn(applyLocation)
end

return OfficeView
