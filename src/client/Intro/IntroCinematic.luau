--!strict
-- Intro de la première connexion : vol de caméra dans l'allée du Collège des Tilleuls (animation Blender
-- rejouée dans le moteur), titre, ouverture des portes de l'école, puis fondu vers la fiche d'inscription.
-- Nécessite la carte importée dans Workspace (modèle « Tilleuls ») avec ses repères IntroStart et IntroEnd ;
-- sans carte, l'intro est simplement sautée.

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local IntroPath = require(script.Parent.IntroPath)
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font

local MAP_NAME = "Tilleuls"
local TITLE_TEXT = "LEGENDARY ELEVEN" -- provisoire, en attendant le logo
local TITLE_IN_FRAME = 443
local TITLE_OUT_FRAME = 560
local END_FADE_SECONDS = 0.8

local IntroCinematic = {}

type Calibration = { offset: Vector3, yaw: CFrame, scale: number }

local function findMarker(root: Instance, name: string): BasePart?
	local found = root:FindFirstChild(name, true)
	return if found and found:IsA("BasePart") then found else nil
end

-- Recale le repère de l'export (mètres) sur la carte importée, à partir de deux repères.
local function calibrate(map: Instance): Calibration?
	local startPart = findMarker(map, "IntroStart")
	local endPart = findMarker(map, "IntroEnd")
	local q1, q2 = IntroPath.MARKERS.IntroStart, IntroPath.MARKERS.IntroEnd
	if not startPart or not endPart or not q1 or not q2 then
		return nil
	end
	local r1, r2 = startPart.Position, endPart.Position
	local dq, dr = q2 - q1, r2 - r1
	if dq.Magnitude < 1e-3 or dr.Magnitude < 1e-3 then
		return nil
	end
	local scale = dr.Magnitude / dq.Magnitude
	local yawAngle = math.atan2(dr.X, dr.Z) - math.atan2(dq.X, dq.Z)
	local yaw = CFrame.Angles(0, yawAngle, 0)
	return { offset = r1 - yaw:VectorToWorldSpace(q1 * scale), yaw = yaw, scale = scale }
end

local function toWorld(cal: Calibration, row: { number }, first: number?): CFrame
	local i = first or 1
	local position = Vector3.new(row[i], row[i + 1], row[i + 2])
	local rotation = CFrame.new(
		0,
		0,
		0,
		row[i + 3],
		row[i + 4],
		row[i + 5],
		row[i + 6],
		row[i + 7],
		row[i + 8],
		row[i + 9],
		row[i + 10],
		row[i + 11]
	)
	return CFrame.new(cal.offset + cal.yaw:VectorToWorldSpace(position * cal.scale)) * (cal.yaw * rotation)
end

type DoorTrack = {
	part: BasePart,
	original: CFrame,
	offset: CFrame,
	byIndex: { [number]: CFrame },
	initial: CFrame,
}

local function prepareDoors(map: Instance, cal: Calibration): { DoorTrack }
	local tracks = {}
	for name, data in IntroPath.DOORS do
		local part = findMarker(map, name)
		if part then
			local initial = toWorld(cal, data.initial)
			local byIndex = {}
			for _, row in data.moving do
				byIndex[row[1]] = toWorld(cal, row, 2)
			end
			table.insert(tracks, {
				part = part,
				original = part.CFrame,
				-- Décalage entre le repère Blender de la porte et la pièce importée (pivot différent).
				offset = initial:Inverse() * part.CFrame,
				byIndex = byIndex,
				initial = initial,
			})
		end
	end
	return tracks
end

local function setCoreGui(enabled: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, enabled)
	end)
end

-- Renvoie (true, cleanup) si l'intro a été jouée ou passée : l'écran reste blanc jusqu'à `cleanup()`.
-- Renvoie (false, nil) si la carte est absente.
function IntroCinematic.play(playerGui: PlayerGui): (boolean, (() -> ())?)
	local map = workspace:FindFirstChild(MAP_NAME) or workspace
	local cal = calibrate(map)
	if not cal then
		warn("[Intro] carte « Tilleuls » ou repères IntroStart/IntroEnd introuvables : intro sautée.")
		return false, nil
	end
	local samples = IntroPath.CAMERA
	local doors = prepareDoors(map, cal)
	local cameraFrames = table.create(#samples) :: { CFrame }
	for i, row in samples do
		cameraFrames[i] = toWorld(cal, row)
	end

	-- Calque de l'intro : bandes cinéma, titre, fondu, bouton PASSER.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Intro"
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	for _, top in { true, false } do
		local bar = Instance.new("Frame")
		bar.BorderSizePixel = 0
		bar.BackgroundColor3 = Color3.new(0, 0, 0)
		bar.AnchorPoint = Vector2.new(0, if top then 0 else 1)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1)
		bar.Size = UDim2.fromScale(1, 0.09)
		bar.Parent = gui
	end

	local fade = Instance.new("Frame")
	fade.BorderSizePixel = 0
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.Size = UDim2.fromScale(1, 1)
	fade.ZIndex = 10
	fade.Parent = gui

	local flash = Instance.new("Frame")
	flash.BorderSizePixel = 0
	flash.BackgroundColor3 = color.white
	flash.BackgroundTransparency = 1
	flash.Size = UDim2.fromScale(1, 1)
	flash.ZIndex = 8
	flash.Parent = gui

	local title = C.text({
		text = TITLE_TEXT,
		font = font.display,
		size = 84,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = gui,
	})
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.45)
	title.TextStrokeColor3 = color.ink
	title.TextStrokeTransparency = 0
	title.Rotation = -4
	title.Visible = false
	title.ZIndex = 9
	local titleScale = Instance.new("UIScale")
	titleScale.Parent = title

	local skipped = false
	local skipSlot = Instance.new("Frame")
	skipSlot.BackgroundTransparency = 1
	skipSlot.AnchorPoint = Vector2.new(1, 1)
	skipSlot.Position = UDim2.new(1, -20, 1, -20)
	skipSlot.Size = UDim2.fromOffset(130, 0)
	skipSlot.AutomaticSize = Enum.AutomaticSize.Y
	skipSlot.ZIndex = 12
	skipSlot.Parent = gui
	local skipButton = C.button(skipSlot, "PASSER", color.ink, 1)
	skipButton.ZIndex = 13
	skipButton.Activated:Connect(function()
		skipped = true
	end)

	-- Lecture : on masque toute l'interface du jeu (HUD, fiches, tutoriel) pendant l'intro.
	setCoreGui(false)
	local hidden: { ScreenGui } = {}
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= gui and other.Enabled then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = IntroPath.FIELD_OF_VIEW
	camera.CFrame = cameraFrames[1]
	TweenService:Create(fade, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()

	local duration = (IntroPath.LAST_FRAME - IntroPath.FIRST_FRAME) / IntroPath.FPS
	local started = os.clock()
	local titleShown, titleHidden = false, false
	local done = false

	RunService:BindToRenderStep("IntroCinematic", Enum.RenderPriority.Camera.Value + 2, function()
		local elapsed = os.clock() - started
		local frame = IntroPath.FIRST_FRAME + elapsed * IntroPath.FPS
		local position = (frame - IntroPath.FIRST_FRAME) / IntroPath.STEP + 1
		local index = math.clamp(math.floor(position), 1, #cameraFrames)
		local nextIndex = math.min(index + 1, #cameraFrames)
		local alpha = math.clamp(position - index, 0, 1)
		-- Passe après la caméra du bureau (priorité plus haute) : l'intro garde la main.
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = IntroPath.FIELD_OF_VIEW
		camera.CFrame = cameraFrames[index]:Lerp(cameraFrames[nextIndex], alpha)

		for _, door in doors do
			local target = door.byIndex[index] or door.initial
			door.part.CFrame = target * door.offset
		end

		if not titleShown and frame >= TITLE_IN_FRAME then
			titleShown = true
			title.Visible = true
			titleScale.Scale = 2.2
			TweenService:Create(titleScale, Theme.Tween.slam, { Scale = 1 }):Play()
			flash.BackgroundTransparency = 0.2
			TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		elseif titleShown and not titleHidden and frame >= TITLE_OUT_FRAME then
			titleHidden = true
			TweenService:Create(title, Theme.Tween.fade, { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
		if elapsed >= duration then
			done = true
		end
	end)

	while not done and not skipped do
		task.wait()
	end
	RunService:UnbindFromRenderStep("IntroCinematic")

	-- Fondu au blanc (fin de l'animation), puis remise en place des portes.
	-- L'écran blanc reste affiché : l'écran de chargement prend le relais puis appelle `cleanup`.
	fade.BackgroundColor3 = color.white
	local fadeOut = TweenService:Create(fade, TweenInfo.new(END_FADE_SECONDS), { BackgroundTransparency = 0 })
	fadeOut:Play()
	fadeOut.Completed:Wait()
	for _, door in doors do
		door.part.CFrame = door.original
	end
	skipSlot.Visible = false
	title.Visible = false
	return true,
		function()
			setCoreGui(true) -- la caméra du bureau reprend la main à l'image suivante
			for _, other in hidden do
				if other.Parent then
					other.Enabled = true
				end
			end
			gui:Destroy()
		end
end

return IntroCinematic
