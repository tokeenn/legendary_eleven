--!strict
-- Présentation d'un stade de match (Config/VenueIntros, générée depuis les *_intro.json de Design) : survol caméra
-- image par image (30 i/s, ~5 s) avec le titre du stade, jouée avant l'entrée des joueurs. Passable après
-- `skippableAfter` images (clic / Espace). La caméra est relative au centre du terrain, en repère monde.
--
--   if VenueIntroPlayer.available(venue) then
--       local cancel = VenueIntroPlayer.play({ venue = ..., center = ..., done = function() end })
--   end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local VenueIntros = require(Shared:WaitForChild("Config"):WaitForChild("VenueIntros"))
local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))

export type Options = {
	venue: string,
	center: Vector3, -- centre de la pelouse (MatchVenues.center)
	done: () -> (),
}

local FADE = 0.35 -- s, apparition et disparition du titre
local MAX_DURATION = 8 -- s : filet de sécurité

local VenueIntroPlayer = {}

function VenueIntroPlayer.available(venue: string): boolean
	local intro = VenueIntros.VENUES[venue]
	return intro ~= nil and #intro.camera >= 2
end

-- Titre : bandeau en bas à gauche, couleurs du stade. Renvoie la fonction d'affichage (0 à 1) et le nettoyage.
local function buildTitle(intro: VenueIntros.Intro): ((alpha: number) -> (), () -> ())
	local gui = Instance.new("ScreenGui")
	gui.Name = "VenueIntroTitle"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 24
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local holder = Instance.new("Frame")
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0, 1)
	holder.Position = UDim2.fromScale(0.06, 0.86)
	holder.Size = UDim2.fromScale(0.6, 0.16)
	holder.Parent = gui

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = Theme.Font.title
	label.Text = intro.title
	label.TextColor3 = intro.titleColor
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Size = UDim2.fromScale(1, 0.78)
	label.Parent = holder
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = 72
	limit.MinTextSize = 18
	limit.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = intro.accentColor
	stroke.Thickness = 3
	stroke.Parent = label

	local line = Instance.new("Frame")
	line.BorderSizePixel = 0
	line.BackgroundColor3 = intro.trimColor
	line.AnchorPoint = Vector2.new(0, 1)
	line.Position = UDim2.fromScale(0, 1)
	line.Size = UDim2.new(0.55, 0, 0, 4)
	line.Parent = holder

	local function show(alpha: number)
		label.TextTransparency = 1 - alpha
		stroke.Transparency = 1 - alpha
		line.BackgroundTransparency = 1 - alpha
		line.Size = UDim2.new(0.55 * alpha, 0, 0, 4)
	end
	show(0)
	return show, function()
		gui:Destroy()
	end
end

function VenueIntroPlayer.play(options: Options): () -> ()
	local intro = VenueIntros.VENUES[options.venue]
	if not intro or #intro.camera < 2 then
		task.defer(options.done)
		return function() end
	end
	local frames = intro.camera
	local count = #frames
	local fps = VenueIntros.FPS
	local cutAt: { [number]: boolean } = {}
	for _, f in intro.cuts do
		cutAt[f] = true
	end
	local center = options.center
	local camera = workspace.CurrentCamera
	local showTitle, destroyTitle = buildTitle(intro)

	local start = os.clock()
	local finished = false
	local connection: RBXScriptConnection? = nil
	local input: RBXScriptConnection? = nil

	local function disconnect()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		if input then
			input:Disconnect()
			input = nil
		end
		destroyTitle()
	end

	local function finish()
		if finished then
			return
		end
		finished = true
		disconnect()
		options.done()
	end

	local function apply(frameTime: number)
		local index = math.clamp(math.floor(frameTime), 0, count - 1)
		local a = frames[index + 1]
		-- Interpolation entre deux images voisines, sauf à une coupe de plan.
		local b = if index + 1 < count and not cutAt[a[1] + 1] then frames[index + 2] else a
		local t = if b == a then 0 else frameTime - index
		local pos = Vector3.new(a[2], a[3], a[4]):Lerp(Vector3.new(b[2], b[3], b[4]), t)
		local look = Vector3.new(a[5], a[6], a[7]):Lerp(Vector3.new(b[5], b[6], b[7]), t)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(center + pos, center + look)
		camera.FieldOfView = a[8] + (b[8] - a[8]) * t
	end

	-- Première image posée tout de suite (pas de saut de caméra avant le premier rendu).
	apply(0)

	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		local frameTime = elapsed * fps
		if frameTime >= count - 1 or elapsed >= MAX_DURATION then
			finish()
			return
		end
		apply(frameTime)
		local alpha = math.clamp((frameTime - intro.titleShow) / (FADE * fps), 0, 1)
			* math.clamp((intro.titleHide - frameTime) / (FADE * fps), 0, 1)
		showTitle(alpha)
	end)

	input = UserInputService.InputBegan:Connect(function(io, processed)
		if processed then
			return
		end
		local skip = io.UserInputType == Enum.UserInputType.MouseButton1
			or io.UserInputType == Enum.UserInputType.Touch
			or io.KeyCode == Enum.KeyCode.Space
			or io.KeyCode == Enum.KeyCode.ButtonA
		if skip and (os.clock() - start) * fps >= intro.skippableAfter then
			finish()
		end
	end)

	return function()
		finished = true
		disconnect()
	end
end

return VenueIntroPlayer
