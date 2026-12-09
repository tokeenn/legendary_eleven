--!strict
-- Intro d'entrée dans l'Académie d'élite (25 s, d'après anim_entry.py), jouée à chaque visite :
-- 1. marche dans l'allée sombre : chaque tronçon s'allume à l'approche (douches, bannières, faisceaux) ;
-- 2. sortie dans la halle : les projecteurs du stade s'allument en cascade ;
-- 3. le plan s'élève : l'emblème de l'Académie s'illumine sur la citadelle.
-- Tout est local au joueur (les autres voient l'Académie allumée). Bouton PASSER.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Academy = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Academy")
local AcademyData = require(Academy:WaitForChild("AcademyData"))
local AcademyMap = require(Academy:WaitForChild("AcademyMap"))
local IntroCharacter = require(script.Parent:WaitForChild("IntroCharacter"))
local ZoneLighting = require(script.Parent.Parent:WaitForChild("ZoneLighting"))
local UI = script.Parent.Parent:WaitForChild("UI")
local Theme = require(UI:WaitForChild("Theme"))
local C = require(UI:WaitForChild("Components"))

local color = Theme.Color

local WALK_END_FRAME = 331 -- sortie de l'allée (13,75 s)
local START_DARKNESS = -0.25 -- étalonnage au départ, remonte à 0 en sortie d'allée

type LampTrack = { light: Light, base: number, beams: { Beam }, onSeconds: number, peak: number }
type GlowTrack = { part: BasePart, base: Color3, curve: { number } }

local AcademyIntro = {}

local function lamps(map: Model): { LampTrack }
	local list = {}
	local folder = map:FindFirstChild(AcademyMap.LIGHTS_FOLDER)
	if not folder then
		return list
	end
	for _, holder in folder:GetChildren() do
		local light = holder:FindFirstChildWhichIsA("Light")
		local onFrame = holder:GetAttribute("OnFrame")
		if not light or type(onFrame) ~= "number" then
			continue
		end
		local beams = {}
		for _, child in holder:GetChildren() do
			if child:IsA("Beam") then
				table.insert(beams, child)
			end
		end
		local base = light:GetAttribute("Brightness")
		local peak = holder:GetAttribute("Peak")
		table.insert(list, {
			light = light,
			base = if type(base) == "number" then base else light.Brightness,
			beams = beams,
			onSeconds = (onFrame - AcademyData.FIRST_FRAME) / AcademyData.FPS,
			peak = if type(peak) == "number" then peak else 1,
		})
	end
	return list
end

local function glows(map: Model): { GlowTrack }
	local list = {}
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") then
			local kind = part:GetAttribute("GlowKind")
			local curve = if type(kind) == "string" then AcademyData.GLOW[kind] else nil
			local style = if type(kind) == "string" then AcademyMap.GLOW_PARTS[kind] else nil
			if curve and style then
				table.insert(list, { part = part, base = style.color, curve = curve })
			end
		end
	end
	return list
end

local function sample(curve: { number }, position: number): number
	local i = math.clamp(math.floor(position), 1, #curve)
	local j = math.min(i + 1, #curve)
	local a = math.clamp(position - i, 0, 1)
	return curve[i] + (curve[j] - curve[i]) * a
end

-- Couleur d'un néon selon son intensité : sombre → couleur pleine → surbrillance blanche (flash).
local function glowColor(base: Color3, factor: number): Color3
	if factor <= 1 then
		return Color3.new(0, 0, 0):Lerp(base, math.max(factor, 0.02))
	end
	return base:Lerp(Color3.new(1, 1, 1), math.min((factor - 1) * 0.5, 0.6))
end

-- Le bus de retour (garé derrière le point d'apparition) ne doit pas apparaître dans l'intro : invisible
-- côté client pendant l'animation, rendu ensuite.
local function setBusHidden(map: Model, hidden: boolean)
	local bus = map:FindFirstChild("TeamBus")
	if not bus then
		return
	end
	for _, part in bus:GetDescendants() do
		if part:IsA("BasePart") then
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function setCoreGui(enabled: boolean)
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, enabled)
	end)
end

-- Joue l'intro ; rend la main une fois terminée (ou passée), lumières de l'Académie toutes allumées.
function AcademyIntro.play(playerGui: PlayerGui): boolean
	local map = AcademyMap.find()
	local cal = if map then AcademyMap.calibrate(map) else nil
	if not map or not cal then
		warn("[Académie] carte ou repères introuvables : intro sautée.")
		return false
	end
	local samples = AcademyData.CAMERA
	local frames = table.create(#samples) :: { CFrame }
	local fovs = table.create(#samples) :: { number }
	for i, row in samples do
		frames[i], fovs[i] = AcademyMap.camera(cal, row)
	end
	local lampTracks = lamps(map)
	local glowTracks = glows(map)

	-- Calque : bandes cinéma, fondu, bouton PASSER.
	local gui = Instance.new("ScreenGui")
	gui.Name = "AcademyIntro"
	gui.DisplayOrder = 40
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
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

	local characterHandle = IntroCharacter.hide()
	setBusHidden(map, true)
	-- Un bus qui se charge (streaming) en cours d'intro reste masqué aussi.
	local busWatcher = map.DescendantAdded:Connect(function(instance)
		if instance:IsA("BasePart") and instance:FindFirstAncestor("TeamBus") then
			instance.LocalTransparencyModifier = 1
		end
	end)

	-- Masque le reste de l'interface pendant l'intro.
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
	camera.CFrame = frames[1]
	camera.FieldOfView = fovs[1]
	TweenService:Create(fade, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()

	local duration = (AcademyData.LAST_FRAME - AcademyData.FIRST_FRAME) / AcademyData.FPS
	local walkEnd = (WALK_END_FRAME - AcademyData.FIRST_FRAME) / AcademyData.FPS
	local started = os.clock()
	local done = false

	RunService:BindToRenderStep("AcademyIntro", Enum.RenderPriority.Camera.Value + 2, function()
		local elapsed = os.clock() - started
		local position = elapsed * AcademyData.FPS / AcademyData.STEP + 1
		local index = math.clamp(math.floor(position), 1, #frames)
		local nextIndex = math.min(index + 1, #frames)
		local alpha = math.clamp(position - index, 0, 1)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = frames[index]:Lerp(frames[nextIndex], alpha)
		camera.FieldOfView = fovs[index] + (fovs[nextIndex] - fovs[index]) * alpha

		for _, lamp in lampTracks do
			local level = AcademyMap.envelope(elapsed - lamp.onSeconds, lamp.peak)
			lamp.light.Brightness = lamp.base * level
			for _, beam in lamp.beams do
				beam.Enabled = level > 0.05
			end
		end
		for _, glow in glowTracks do
			glow.part.Color = glowColor(glow.base, sample(glow.curve, position))
		end
		local grade = ZoneLighting.academyGrade()
		if grade then
			grade.Brightness = START_DARKNESS * (1 - math.clamp(elapsed / walkEnd, 0, 1))
		end
		if elapsed >= duration then
			done = true
		end
	end)

	while not done and not skipped do
		task.wait()
	end
	RunService:UnbindFromRenderStep("AcademyIntro")

	-- Fondu au noir, tout allumé, puis caméra rendue au joueur.
	local fadeOut = TweenService:Create(fade, TweenInfo.new(0.5), { BackgroundTransparency = 0 })
	fadeOut:Play()
	fadeOut.Completed:Wait()
	for _, lamp in lampTracks do
		lamp.light.Brightness = lamp.base
		for _, beam in lamp.beams do
			beam.Enabled = true
		end
	end
	for _, glow in glowTracks do
		glow.part.Color = glow.base
	end
	local grade = ZoneLighting.academyGrade()
	if grade then
		grade.Brightness = 0
	end
	skipSlot.Visible = false
	busWatcher:Disconnect()
	characterHandle.restore()
	setBusHidden(map, false) -- sous le fondu au noir : le bus réapparaît, droit, sur le terrain
	task.delay(0.15, function()
		TweenService:Create(fade, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
		task.wait(0.7)
		setCoreGui(true)
		for _, other in hidden do
			if other.Parent then
				other.Enabled = true
			end
		end
		gui:Destroy()
	end)
	return true
end

return AcademyIntro
