--!strict
-- Intro de la première connexion, deux modes :
-- • vidéo (prioritaire) : le rendu Blender joué en plein écran, identique à l'image près ;
-- • 3D (secours) : vol de caméra rejoué sur la carte « Tilleuls » (repères IntroStart / IntroEnd).
-- Dans les deux cas : titre par-dessus, bouton PASSER, fin sur fond blanc gardé jusqu'à `cleanup()`.

local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local IntroPath = require(script.Parent.IntroPath)
local IntroConfig = require(script.Parent.IntroConfig)
local IntroFXPlayer = require(script.Parent.IntroFXPlayer)
local IntroTitle = require(script.Parent.IntroTitle)
local IntroCharacter = require(script.Parent.IntroCharacter)
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color
local font = Theme.Font

local MAP_NAME = "Tilleuls"
local TITLE_TEXT = IntroConfig.TITLE_TEXT
local TITLE_IN_FRAME = IntroConfig.TITLE_IN_FRAME
local TITLE_OUT_FRAME = IntroConfig.TITLE_OUT_FRAME
local END_FADE_SECONDS = 0.8

local IntroCinematic = {}

-- Secousse de caméra à l'impact de l'éclair (t = 18,5 s) : ±0,3 stud, amortie sur 0,5 s.
local SHAKE_START_FRAME = 444
local SHAKE_FRAMES = 12
local SHAKE_AMPLITUDE = 0.3

local function shakeOffset(frame: number): CFrame
	local t = frame - SHAKE_START_FRAME
	if t < 0 or t > SHAKE_FRAMES then
		return CFrame.identity
	end
	local amplitude = SHAKE_AMPLITUDE * (1 - t / SHAKE_FRAMES)
	return CFrame.new(math.sin(t * 2.7) * amplitude, math.cos(t * 3.1) * amplitude, 0)
end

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
	-- Vitre de la porte (« <porte>__Glass ») : opaque pendant l'intro, aucune lumière ne passe avant l'ouverture.
	glass: BasePart?,
	glassOffset: CFrame,
	glassSaved: { transparency: number, material: Enum.Material, color: Color3 }?,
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
			local glass = map:FindFirstChild(name .. "__Glass")
			local glassPart: BasePart? = if glass and glass:IsA("BasePart") then glass else nil
			local glassSaved = nil
			if glassPart then
				glassSaved = {
					transparency = glassPart.Transparency,
					material = glassPart.Material,
					color = glassPart.Color,
				}
				glassPart.Transparency = 0
				glassPart.Material = Enum.Material.SmoothPlastic
				glassPart.Color = Color3.fromRGB(22, 28, 40)
			end
			table.insert(tracks, {
				part = part,
				original = part.CFrame,
				glass = glassPart,
				glassOffset = if glassPart then part.CFrame:Inverse() * glassPart.CFrame else CFrame.identity,
				glassSaved = glassSaved,
				-- Décalage entre le repère Blender de la porte et la pièce importée (pivot différent).
				offset = initial:Inverse() * part.CFrame,
				byIndex = byIndex,
				initial = initial,
			})
		end
	end
	return tracks
end

-- Le hub des joueurs (place, hologrammes, stations) n'apparaît pas dans l'intro : retiré localement
-- pendant le vol de caméra, remis en place à la fin.
-- Tout ce qui compose le hub, dans la carte ou dans Workspace (y compris ce qui est créé pendant l'intro :
-- bus de l'équipe cloné par le serveur, effets des stations créés par HubHologram).
local HUB_NAMES = { Hub = true, HubHolo = true, HubStationFX = true, TeamBus = true }

local function hideHub(map: Instance): () -> ()
	local removed: { { instance: Instance, parent: Instance } } = {}
	local function hide(item: Instance)
		if HUB_NAMES[item.Name] and item.Parent then
			local parent = item.Parent :: Instance
			table.insert(removed, { instance = item, parent = parent })
			task.defer(function()
				if item.Parent == parent then
					item.Parent = nil
				end
			end)
		end
	end
	local connections = {}
	for _, root in { map, workspace } :: { Instance } do
		for _, child in root:GetChildren() do
			hide(child)
		end
		table.insert(connections, root.ChildAdded:Connect(hide))
	end
	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		for _, entry in removed do
			if entry.parent.Parent then
				entry.instance.Parent = entry.parent
			end
		end
	end
end

local function setCoreGui(enabled: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, enabled)
	end)
end

-- Masque toute l'interface du jeu sauf `keep` ; renvoie de quoi la rétablir.
local function hideOtherGuis(playerGui: PlayerGui, keep: ScreenGui): () -> ()
	setCoreGui(false)
	local hidden: { ScreenGui } = {}
	for _, other in playerGui:GetChildren() do
		if other:IsA("ScreenGui") and other ~= keep and other.Enabled then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	return function()
		setCoreGui(true)
		for _, other in hidden do
			if other.Parent then
				other.Enabled = true
			end
		end
	end
end

-- ─── Mode vidéo ────────────────────────────────────────────────────────────

local function playVideo(playerGui: PlayerGui): (boolean, (() -> ())?)
	local gui = Instance.new("ScreenGui")
	gui.Name = "IntroVideo"
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local black = Instance.new("Frame")
	black.BorderSizePixel = 0
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.Size = UDim2.fromScale(1, 1)
	black.Parent = gui

	-- Vidéo 16:9 centrée, bandes noires si l'écran a un autre format.
	local video = Instance.new("VideoFrame")
	video.AnchorPoint = Vector2.new(0.5, 0.5)
	video.Position = UDim2.fromScale(0.5, 0.5)
	video.Size = UDim2.fromScale(1, 1)
	video.BackgroundTransparency = 1
	video.Looped = false
	video.Volume = 0
	video.Video = IntroConfig.VIDEO_ID
	video.ZIndex = 2
	video.Parent = black
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 16 / 9
	ratio.Parent = video

	-- Chargement ; en cas d'échec, l'intro 3D prend le relais.
	local started = os.clock()
	while not video.IsLoaded and os.clock() - started < IntroConfig.LOAD_TIMEOUT do
		task.wait(0.1)
	end
	if not video.IsLoaded then
		warn("[Intro] vidéo non chargée (" .. IntroConfig.VIDEO_ID .. ") : intro 3D à la place.")
		gui:Destroy()
		return false, nil
	end

	local restore = hideOtherGuis(playerGui, gui)

	local title = C.text({
		text = TITLE_TEXT,
		font = font.display,
		size = 84,
		color = color.white,
		align = Enum.TextXAlignment.Center,
		parent = gui,
	})
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.42)
	title.TextStrokeColor3 = color.ink
	title.TextStrokeTransparency = 0
	title.Rotation = -4
	title.Visible = false
	title.ZIndex = 9
	local titleScale = Instance.new("UIScale")
	titleScale.Parent = title

	local white = Instance.new("Frame")
	white.BorderSizePixel = 0
	white.BackgroundColor3 = color.white
	white.BackgroundTransparency = 1
	white.Size = UDim2.fromScale(1, 1)
	white.ZIndex = 10
	white.Parent = gui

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

	local ended = false
	video.Ended:Connect(function()
		ended = true
	end)
	video:Play()

	local duration = IntroConfig.LAST_FRAME / IntroConfig.FPS
	local titleShown, titleHidden = false, false
	while not ended and not skipped and video.TimePosition < duration do
		local frame = video.TimePosition * IntroConfig.FPS
		if not titleShown and frame >= TITLE_IN_FRAME then
			titleShown = true
			title.Visible = true
			titleScale.Scale = 2.2
			TweenService:Create(titleScale, Theme.Tween.slam, { Scale = 1 }):Play()
		elseif titleShown and not titleHidden and frame >= TITLE_OUT_FRAME then
			titleHidden = true
			TweenService:Create(title, Theme.Tween.fade, { TextTransparency = 1, TextStrokeTransparency = 1 })
				:Play()
		end
		task.wait()
	end

	-- La vidéo finit déjà sur du blanc : on fige un blanc par-dessus (passée ou terminée).
	local fadeOut = TweenService:Create(white, TweenInfo.new(if skipped then END_FADE_SECONDS else 0.2), {
		BackgroundTransparency = 0,
	})
	fadeOut:Play()
	fadeOut.Completed:Wait()
	video:Pause()
	skipSlot.Visible = false
	title.Visible = false
	return true, function()
		restore()
		gui:Destroy()
	end
end

-- ─── Mode 3D (secours) ─────────────────────────────────────────────────────

-- Renvoie (true, cleanup) si l'intro a été jouée ou passée : l'écran reste blanc jusqu'à `cleanup()`.
-- Renvoie (false, nil) si la carte est absente.
local function playFlight(playerGui: PlayerGui): (boolean, (() -> ())?)
	local map = workspace:FindFirstChild(MAP_NAME) or workspace
	local cal = calibrate(map)
	if not cal then
		warn("[Intro] carte « Tilleuls » ou repères IntroStart/IntroEnd introuvables : intro sautée.")
		return false, nil
	end
	local samples = IntroPath.CAMERA
	local restoreHub = hideHub(map)
	local doors = prepareDoors(map, cal)
	local cameraFrames = table.create(#samples) :: { CFrame }
	for i, row in samples do
		cameraFrames[i] = toWorld(cal, row)
	end
	-- Effets Blender (éclairs, charge, étincelles, onde de choc, halo, rayons, lumière des portes).
	local fx = IntroFXPlayer.prepare(map, cameraFrames, function(row: { number }, first: number?): CFrame
		return toWorld(cal, row, first)
	end, cal.scale)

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

	local title = IntroTitle.create(gui)
	local shines = table.clone(IntroConfig.TITLE_SHINE_FRAMES)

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
	local characterHandle = IntroCharacter.hide()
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
		camera.CFrame = cameraFrames[index]:Lerp(cameraFrames[nextIndex], alpha) * shakeOffset(frame)
		if fx then
			fx.update(position)
		end

		for _, door in doors do
			local target = door.byIndex[index] or door.initial
			door.part.CFrame = target * door.offset
			if door.glass then
				door.glass.CFrame = door.part.CFrame * door.glassOffset
			end
		end

		-- Impact (18,5 s) : flash blanc 0,15 → 1 en 0,5 s et claquement du titre.
		if not titleShown and frame >= TITLE_IN_FRAME then
			titleShown = true
			-- Logo suspendu entre la caméra et la porte, assez loin pour qu'on ait le temps de le lire avant que la
			-- caméra le traverse en filant vers elle (créateur, 2026-12-01 : « fais-le reculer un peu »).
			local door = doors[1]
			local toDoor = if door then (door.part.Position - camera.CFrame.Position).Magnitude else 60
			title.slam(math.clamp(toDoor * 0.7, 6, 70))
			flash.BackgroundTransparency = 0.15
			TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		elseif titleShown and not titleHidden and frame >= TITLE_OUT_FRAME then
			titleHidden = true
			title.exit()
		end
		if titleShown and not titleHidden and shines[1] and frame >= shines[1] then
			table.remove(shines, 1)
			title.shine()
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
		local glass, saved = door.glass, door.glassSaved
		if glass and saved then
			glass.CFrame = door.original * door.glassOffset
			glass.Transparency = saved.transparency
			glass.Material = saved.material
			glass.Color = saved.color
		end
	end
	if fx then
		fx.stop()
	end
	skipSlot.Visible = false
	title.hide()
	return true,
		function()
			restoreHub()
			characterHandle.restore()
			setCoreGui(true) -- la caméra du bureau reprend la main à l'image suivante
			for _, other in hidden do
				if other.Parent then
					other.Enabled = true
				end
			end
			gui:Destroy()
		end
end

-- Vidéo si elle est renseignée et se charge, sinon intro 3D sur la carte.
function IntroCinematic.play(playerGui: PlayerGui): (boolean, (() -> ())?)
	if IntroConfig.VIDEO_ID ~= "" then
		local played, cleanup = playVideo(playerGui)
		if played then
			return played, cleanup
		end
	end
	return playFlight(playerGui)
end

return IntroCinematic
