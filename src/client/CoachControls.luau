--!strict
-- Commandes du coach dans les lieux (demande du créateur) :
-- • Shift maintenu = sprint ;
-- • Ctrl = verrouillage de la caméra sur le joueur (bascule) : souris au centre, personnage tourné dans l'axe de la
--   caméra, léger décalage d'épaule. Remplace le verrouillage Roblox par défaut (Shift), coupé dans le projet
--   (StarterPlayer.EnableMouseLockOption = false).
-- Rien ne s'applique pendant un match 3D (attribut Match3DActive) : la caméra y est pilotée par MatchView.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer

local WALK_SPEED = 16
local SPRINT_SPEED = 26
local SHOULDER = Vector3.new(1.75, 0, 0)

local CoachControls = {}

local sprinting = false
local locked = false

local function humanoid(): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function inMatch(): boolean
	return player:GetAttribute("Match3DActive") == true
end

local function applySpeed()
	local h = humanoid()
	if h then
		h.WalkSpeed = if sprinting and not inMatch() then SPRINT_SPEED else WALK_SPEED
	end
end

local function setLocked(value: boolean)
	locked = value
	local h = humanoid()
	if h then
		h.AutoRotate = not value
		h.CameraOffset = if value then SHOULDER else Vector3.zero
	end
	if not value then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	end
end

function CoachControls.start()
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift then
			sprinting = true
			applySpeed()
		elseif (key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.RightControl) and not inMatch() then
			setLocked(not locked)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			sprinting = false
			applySpeed()
		end
	end)
	player.CharacterAdded:Connect(function()
		sprinting = false
		task.defer(function()
			setLocked(false)
			applySpeed()
		end)
	end)
	player:GetAttributeChangedSignal("Match3DActive"):Connect(function()
		if inMatch() then
			setLocked(false)
		end
		applySpeed()
	end)

	-- Verrouillage : la souris reste au centre (Roblox la relâche sinon) et le personnage suit la caméra.
	RunService:BindToRenderStep("CoachCameraLock", Enum.RenderPriority.Camera.Value + 1, function()
		if not locked then
			return
		end
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local camera = workspace.CurrentCamera
		if root and root:IsA("BasePart") and camera then
			local look = camera.CFrame.LookVector
			local flat = Vector3.new(look.X, 0, look.Z)
			if flat.Magnitude > 0.01 then
				root.CFrame = CFrame.lookAt(root.Position, root.Position + flat.Unit)
			end
		end
	end)
end

return CoachControls
