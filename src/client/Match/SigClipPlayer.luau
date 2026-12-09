--!strict
-- Lecteur des cinématiques de super-technique (Config/SigClips, [MSG-020-CODE]) : place les rigs du match dans le
-- repère du clip, joue leurs animations publiées, applique les caméras image par image (coupes franches, FOV
-- d'après la focale), le ballon et sa traînée, l'aura (Highlight + braises, arrêts et tirs seulement) et les impact
-- frames / le titre en UI. `play` renvoie false SANS rien changer si une animation n'est pas publiée (id vide) :
-- l'appelant garde alors l'animation de match actuelle.
--
--   SigClipPlayer.play(clip, { actorForRig1, actorForRig2 }, anchorCFrame, techniqueName, onDone) -> boolean

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")

local SigClips =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("SigClips"))
local Theme = require(script.Parent.Parent.UI.Theme)

export type Clip = SigClips.Clip
export type RigActor = {
	root: BasePart,
	model: Model,
	anim: { playRaw: (string, number?, number?) -> AnimationTrack? },
}

local SigClipPlayer = {}

local BIND = "SigClipCamera"
local playing = false

local function cframeOf(row: { number }, from: number): CFrame
	return CFrame.new(
		row[from],
		row[from + 1],
		row[from + 2],
		row[from + 3],
		row[from + 4],
		row[from + 5],
		row[from + 6],
		row[from + 7],
		row[from + 8],
		row[from + 9],
		row[from + 10],
		row[from + 11]
	)
end

-- Ligne de racine d'un rig à l'image `frame` : 12 nombres (x, y, z, r00..r22).
local function rootAt(rig: SigClips.Rig, frame: number): CFrame
	local root: any = rig.root
	if rig.moving then
		return cframeOf(root[math.clamp(frame, 1, #root)], 1)
	end
	return cframeOf(root, 1)
end

function SigClipPlayer.isPlaying(): boolean
	return playing
end

-- Toutes les animations du clip sont-elles publiées ?
function SigClipPlayer.available(clip: Clip): boolean
	for _, rig in clip.rigs do
		if rig.animationId == "" then
			return false
		end
	end
	return #clip.rigs > 0
end

local function makeBall(): (Part, Attachment)
	local ball = Instance.new("Part")
	ball.Name = "SigBall"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.4, 1.4, 1.4)
	ball.Anchored, ball.CanCollide, ball.CanQuery, ball.CanTouch = true, false, false, false
	ball.Color = Color3.new(1, 1, 1)
	ball.Material = Enum.Material.SmoothPlastic
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.4, 0)
	a0.Parent = ball
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -0.4, 0)
	a1.Parent = ball
	return ball, a0
end

function SigClipPlayer.play(
	clip: Clip,
	actors: { RigActor },
	anchor: CFrame,
	techniqueName: string,
	onDone: (() -> ())?
): boolean
	if playing or not SigClipPlayer.available(clip) or #actors < #clip.rigs then
		return false
	end
	playing = true
	local camera = workspace.CurrentCamera
	local tint = if clip.flat
		then Color3.fromRGB(clip.flat[1], clip.flat[2], clip.flat[3])
		else Color3.fromRGB(255, 220, 120)
	local saved: { { root: BasePart, cf: CFrame, anchored: boolean } } = {}
	local tracks: { AnimationTrack } = {}
	local extras: { Instance } = {}
	local fx: { ColorCorrectionEffect } = {}

	for index, rig in clip.rigs do
		local actor = actors[index]
		table.insert(saved, { root = actor.root, cf = actor.root.CFrame, anchored = actor.root.Anchored })
		actor.root.Anchored = true
		local track = actor.anim.playRaw(rig.animationId, 0, 1)
		if track then
			track.Looped = false
			table.insert(tracks, track)
		end
		if clip.aura then
			local glow = Instance.new("Highlight")
			glow.FillColor, glow.OutlineColor = tint, tint
			glow.FillTransparency, glow.OutlineTransparency = 0.75, 0.1
			glow.DepthMode = Enum.HighlightDepthMode.Occluded
			glow.Parent = actor.model
			table.insert(extras, glow)
			local embers = Instance.new("ParticleEmitter")
			embers.Color = ColorSequence.new(tint, Color3.new(1, 1, 1))
			embers.Size = NumberSequence.new(0.5, 0)
			embers.Lifetime = NumberRange.new(0.6, 1.2)
			embers.Rate = 40
			embers.Speed = NumberRange.new(4, 9)
			embers.EmitterSize = Vector3.new(2, 0, 1)
			embers.LightEmission = 1
			embers.Acceleration = Vector3.new(0, 6, 0)
			embers.Parent = actor.root
			table.insert(extras, embers)
		end
	end

	local ballTrack: { { number } }? = nil
	for name, points in clip.props do
		if string.sub(name, -7) == "_Ballon" then
			ballTrack = points
		end
	end
	local ball, trailFrom = nil :: Part?, nil :: Attachment?
	if ballTrack then
		ball, trailFrom = makeBall()
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 =
			trailFrom, (ball :: Part):FindFirstChildWhichIsA("Attachment", true)
		trail.Color = ColorSequence.new(tint)
		trail.Lifetime = 0.35
		trail.LightEmission = 1
		trail.Transparency = NumberSequence.new(0.1, 1)
		trail.Parent = ball;
		(ball :: Part).Parent = workspace
		table.insert(extras, ball :: Part)
	end

	-- UI : impact frames et titre.
	local gui = Instance.new("ScreenGui")
	gui.Name = "SigClipGui"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 50
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local flat = Instance.new("Frame")
	flat.Size = UDim2.fromScale(1, 1)
	flat.BackgroundColor3 = tint
	flat.BackgroundTransparency = 1
	flat.BorderSizePixel = 0
	flat.Parent = gui
	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.78)
	title.Size = UDim2.fromScale(0.8, 0.14)
	title.BackgroundTransparency = 1
	title.FontFace = Theme.Font.impact
	title.TextScaled = true
	title.TextColor3 = Color3.new(1, 1, 1)
	title.TextStrokeColor3 = tint
	title.TextStrokeTransparency = 0
	title.Text = ""
	title.Parent = gui
	local negative = Instance.new("ColorCorrectionEffect")
	negative.Enabled = false
	negative.Parent = Lighting
	table.insert(fx, negative)

	local started = os.clock()
	local fps = clip.fps
	local lastCut = 0
	local finished = false
	local function finish()
		if finished then
			return
		end
		finished = true
		RunService:UnbindFromRenderStep(BIND)
		for _, track in tracks do
			track:Stop(0.1)
		end
		for _, item in saved do
			item.root.CFrame = item.cf
			item.root.Anchored = item.anchored
		end
		for _, item in extras do
			item:Destroy()
		end
		for _, effect in fx do
			effect:Destroy()
		end
		gui:Destroy()
		playing = false
		if onDone then
			onDone()
		end
	end

	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Last.Value, function()
		local frame = math.floor((os.clock() - started) * fps) + 1
		if frame > clip.frames then
			finish()
			return
		end
		local row = clip.cams[frame]
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = anchor * cframeOf(row, 1)
		camera.FieldOfView = row[13]
		for index, rig in clip.rigs do
			actors[index].root.CFrame = anchor * rootAt(rig, frame)
		end
		if ball and ballTrack then
			local p = ballTrack[math.clamp(frame, 1, #ballTrack)]
			ball.Position = anchor:PointToWorldSpace(Vector3.new(p[1], p[2], p[3]))
		end
		-- Impact frames : micro-gel (négatif) sur 2 images, noir et blanc sur 2, aplat de couleur sur 2.
		local impact = clip.impact
		if impact then
			local d = frame - impact
			negative.Enabled = d >= 0 and d < 4
			negative.Saturation = if d >= 2 then -1 else 0
			negative.Contrast = if d >= 0 and d < 4 then 1.5 else 0
			negative.TintColor = if d >= 0 and d < 2
				then Color3.fromRGB(120, 255, 255)
				else Color3.new(1, 1, 1)
			flat.BackgroundTransparency = if d >= 4 and d < 6 then 0 else 1
		end
		-- Transitions : éclair blanc sur une image.
		for _, cut in clip.transitions or {} do
			if frame == cut and cut ~= lastCut then
				lastCut = cut
				flat.BackgroundTransparency = 0.3
			end
		end
		-- Titre lettre par lettre.
		local from = clip.titleFrame
		if from and frame >= from then
			local letters = math.min(utf8.len(techniqueName) or #techniqueName, 1 + (frame - from) // 2)
			title.Text = string.sub(
				techniqueName,
				1,
				utf8.offset(techniqueName, letters + 1)
						and (utf8.offset(techniqueName, letters + 1) :: number) - 1
					or #techniqueName
			)
		end
	end)
	return true
end

return SigClipPlayer
