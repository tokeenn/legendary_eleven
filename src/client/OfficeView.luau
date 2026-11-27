--!strict
-- Vue du hub : caméra fixe face au coach assis à son bureau, commandes de déplacement coupées.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local OfficeView = {}

local function disableControls()
	local playerScripts = player:WaitForChild("PlayerScripts")
	local ok, playerModule = pcall(function()
		return require(playerScripts:WaitForChild("PlayerModule", 10) :: ModuleScript) :: any
	end)
	if ok and playerModule then
		local controls = playerModule:GetControls()
		if controls then
			controls:Disable()
		end
	end
end

local function lockCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		-- L'état « saut » est géré côté client : on l'interdit pour ne pas quitter le fauteuil.
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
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

	-- La caméra par défaut reprend la main après une réapparition : on la refixe à chaque image.
	RunService:BindToRenderStep("OfficeCamera", Enum.RenderPriority.Camera.Value + 1, function()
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
	end)

	task.spawn(disableControls)
	player.CharacterAdded:Connect(lockCharacter)
	if player.Character then
		task.spawn(lockCharacter, player.Character)
	end
end

return OfficeView
