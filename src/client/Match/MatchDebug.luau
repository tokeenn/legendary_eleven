--!strict
-- Console de debug du match 3D (Studio uniquement, demande du créateur 2026-12-04) : sait à chaque image où sont
-- les joueurs et le ballon, et relève les anomalies visuelles au lieu de les découvrir en vidéo.
--   • mini-carte vue de dessus (touche F8 pour l'afficher / la masquer) : joueurs, porteur, ballon, caméra ;
--   • détecteurs : joueur hors terrain, corps superposés, téléportation, flottement, ballon loin du porteur,
--     ballon hors terrain, ballon hors champ, caméra vers le ciel, verrou bloqué, joueur sans animation, NaN ;
--   • rapport texte (MatchDebug.report) lu par l'agent via le BindableFunction « MatchLabControl ».
-- Ne modifie jamais le match : lecture seule de MatchView.debugState().

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local MatchPitch =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Match"):WaitForChild("MatchPitch"))

type Entry = { t: number, code: string, detail: string }

local MatchDebug = {}

local OVERLAP = 3 -- studs : deux corps plus proches = superposés (3,3-3,5 = épaule contre épaule, normal)
local TELEPORT_SPEED = 45 -- studs/s : au-delà, déplacement visible comme un saut
local CARRIER_GAP = 5 -- studs : ballon trop loin de son porteur
local LOCK_MAX = 12 -- s : verrou d'interaction trop long (décision 7 s + plans de tir ≈ 9 s = normal)
local OFFSCREEN_MAX = 1 -- s : ballon hors champ trop longtemps

local view: any = nil
local started = os.clock()
local counts: { [string]: number } = {}
local log: { Entry } = {}
local lastSeen: { [string]: number } = {} -- anti-spam : une entrée par (code, sujet) et par seconde
local previous: { [any]: Vector3 } = {}
local lockedSince: { [any]: number } = {}
local offscreenSince: number? = nil
local frames = 0
local gui: ScreenGui? = nil
local mapFrame: Frame? = nil
local logLabel: TextLabel? = nil
local dots: { [any]: Frame } = {}
local ballDot: Frame? = nil
local camDot: Frame? = nil
local visible = false -- masquée par défaut (Studio uniquement, F8 pour l'afficher)

local function now(): number
	return os.clock() - started
end

local function record(code: string, subject: string, detail: string)
	local key = code .. "|" .. subject
	local t = now()
	if lastSeen[key] and t - lastSeen[key] < 1 then
		return
	end
	lastSeen[key] = t
	counts[code] = (counts[code] or 0) + 1
	table.insert(log, { t = t, code = code, detail = subject .. " " .. detail })
	if #log > 400 then
		table.remove(log, 1)
	end
end

local function isNan(v: Vector3): boolean
	return v.X ~= v.X or v.Y ~= v.Y or v.Z ~= v.Z
end

-- Coordonnées pelouse : le long de l'axe (vers le but de l'équipe à domicile) et en travers.
local function pitchCoords(center: Vector3, p: Vector3): (number, number)
	local axis = MatchPitch.attackDirection("home")
	local lat = Vector3.new(-axis.Z, 0, axis.X)
	local rel = p - center
	return rel:Dot(axis), rel:Dot(lat)
end

local function buildGui()
	if gui then
		return
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "MatchDebugConsole"
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 200
	screen.IgnoreGuiInset = true
	local map = Instance.new("Frame")
	map.Name = "Map"
	map.Position = UDim2.fromOffset(12, 60)
	map.Size = UDim2.fromOffset(360, 234)
	map.BackgroundColor3 = Color3.fromRGB(28, 90, 40)
	map.BackgroundTransparency = 0.15
	map.BorderSizePixel = 0
	map.Parent = screen
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Thickness = 1
	stroke.Parent = map
	local mid = Instance.new("Frame")
	mid.AnchorPoint = Vector2.new(0.5, 0)
	mid.Position = UDim2.fromScale(0.5, 0)
	mid.Size = UDim2.new(0, 1, 1, 0)
	mid.BackgroundColor3 = Color3.new(1, 1, 1)
	mid.BackgroundTransparency = 0.5
	mid.BorderSizePixel = 0
	mid.Parent = map
	local label = Instance.new("TextLabel")
	label.Name = "Log"
	label.Position = UDim2.fromOffset(12, 300)
	label.Size = UDim2.fromOffset(360, 170)
	label.BackgroundColor3 = Color3.new(0, 0, 0)
	label.BackgroundTransparency = 0.35
	label.TextColor3 = Color3.fromRGB(255, 220, 120)
	label.Font = Enum.Font.Code
	label.TextSize = 12
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
	label.Text = ""
	label.Parent = screen
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui, mapFrame, logLabel = screen, map, label
end

local function dot(key: any, color: Color3, size: number): Frame
	local existing = dots[key]
	if existing and existing.Parent then
		return existing
	end
	local d = Instance.new("Frame")
	d.AnchorPoint = Vector2.new(0.5, 0.5)
	d.Size = UDim2.fromOffset(size, size)
	d.BackgroundColor3 = color
	d.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = d
	d.Parent = mapFrame
	dots[key] = d
	return d
end

local function place(d: Frame, along: number, across: number)
	local hl, hw = MatchPitch.halfLength(), MatchPitch.halfWidth()
	d.Position = UDim2.fromScale(0.5 + along / (2 * hl), 0.5 + across / (2 * hw))
end

local function sample(dt: number)
	if not view then
		return
	end
	local state = view.debugState()
	local folder = state.folder
	local center: Vector3? = state.pitchCenter
	if not folder or not center then
		if gui then
			gui.Enabled = false
		end
		table.clear(previous)
		return
	end
	frames += 1
	buildGui()
	if gui then
		gui.Enabled = visible
	end
	local hl, hw = MatchPitch.halfLength(), MatchPitch.halfWidth()
	-- Écran au noir (remise en place après un but) : les sauts y sont invisibles, donc pas des anomalies.
	local fadeGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
		and (Players.LocalPlayer :: any).PlayerGui:FindFirstChild("MatchFade")
	local fade = fadeGui and fadeGui:FindFirstChildOfClass("Frame")
	local hidden = fade ~= nil and fade.BackgroundTransparency < 0.5
	local scripted = state.sequenceActive or state.shotPlansActive or hidden
	local all = {}
	for _, list in state.teams do
		for _, a in list do
			table.insert(all, a)
		end
	end
	for _, a in all do
		local name = a.model and a.model.Name or "?"
		local p: Vector3 = a.root.Position
		if isNan(p) then
			record("NAN", name, "position NaN")
			continue
		end
		local along, across = pitchCoords(center, p)
		if math.abs(along) > hl + 0.5 or math.abs(across) > hw + 0.5 then
			record("HORS_TERRAIN", name, ("long=%.0f travers=%.0f"):format(along, across))
		end
		-- Saut mesuré sur le corps visible (torse animé), pas sur la racine : en fin de clip, la racine rejoint le corps
		-- déplacé par l'animation (report d'endOffset) sans que rien ne bouge à l'écran.
		local torso = a.model and (a.model:FindFirstChild("LowerTorso") or a.model:FindFirstChild("Torso"))
		local body: Vector3 = if torso and torso:IsA("BasePart") then torso.Position else p
		local before = previous[a]
		if before and dt > 0 then
			local speed = Vector3.new(body.X - before.X, 0, body.Z - before.Z).Magnitude / dt
			if speed > TELEPORT_SPEED and not scripted then
				record("TELEPORT", name, ("%.0f studs/s"):format(speed))
			end
		end
		previous[a] = body
		if not a.locked and math.abs((p.Y - a.height) - (a.slot.Y - a.height)) > 1.5 then
			record("FLOTTE", name, ("dY=%.1f"):format(p.Y - a.slot.Y))
		end
		if a.locked then
			lockedSince[a] = lockedSince[a] or now()
			if now() - (lockedSince[a] :: number) > LOCK_MAX then
				record("VERROU_BLOQUE", name, ("%.0f s"):format(now() - (lockedSince[a] :: number)))
			end
		else
			lockedSince[a] = nil
		end
		local humanoid = a.model:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
		if animator and #animator:GetPlayingAnimationTracks() == 0 then
			record("SANS_ANIM", name, "aucune piste jouée")
		end
		if mapFrame then
			local color = if a.side == "home"
				then Color3.fromRGB(70, 140, 255)
				else Color3.fromRGB(240, 70, 60)
			local d = dot(a, color, if a == state.carrier then 11 else 7)
			d.Size =
				UDim2.fromOffset(if a == state.carrier then 11 else 7, if a == state.carrier then 11 else 7)
			d.BackgroundColor3 = if a.locked then Color3.fromRGB(255, 230, 0) else color
			place(d, along, across)
		end
	end
	-- Corps superposés (hors paire de duellistes, qui jouent leur clip au contact).
	for i = 1, #all do
		for j = i + 1, #all do
			local a, b = all[i], all[j]
			if not scripted and not (a.locked and b.locked) then
				local pa, pb = a.root.Position, b.root.Position
				local d = Vector3.new(pa.X - pb.X, 0, pa.Z - pb.Z).Magnitude
				if d < OVERLAP then
					record("SUPERPOSES", a.model.Name .. "/" .. b.model.Name, ("%.1f studs"):format(d))
				end
			end
		end
	end
	-- Ballon.
	local ball: BasePart? = state.ball
	local planBalls = 0
	for _, child in folder:GetChildren() do
		if child.Name == "PlanBall" then
			planBalls += 1
		end
	end
	if planBalls > 1 then
		record("PLUSIEURS_BALLONS", "plan", tostring(planBalls))
	end
	if ball then
		local bp = ball.Position
		local along, across = pitchCoords(center, bp)
		if not scripted and (math.abs(along) > hl + 12 or math.abs(across) > hw + 2) then
			record("BALLON_HORS", "ballon", ("long=%.0f travers=%.0f"):format(along, across))
		end
		local carrier = state.carrier
		if carrier and not scripted and not state.interaction then
			local gap =
				Vector3.new(bp.X - carrier.root.Position.X, 0, bp.Z - carrier.root.Position.Z).Magnitude
			if gap > CARRIER_GAP then
				record("BALLON_LOIN_PORTEUR", carrier.model.Name, ("%.1f studs"):format(gap))
			end
		end
		if ball.Transparency >= 1 and not state.shotPlansActive then
			record("BALLON_INVISIBLE", "ballon", "")
		end
		if mapFrame then
			ballDot = dot("ball", Color3.new(1, 1, 1), 6)
			place(ballDot :: Frame, along, across)
		end
		-- Caméra.
		local camera = workspace.CurrentCamera
		if camera then
			local look = camera.CFrame.LookVector
			if look.Y > 0.15 then
				record("CAMERA_CIEL", "camera", ("regard Y=%.2f"):format(look.Y))
			end
			if (camera.CFrame.Position - center).Magnitude > 450 then
				record(
					"CAMERA_LOIN",
					"camera",
					("%.0f studs du centre"):format((camera.CFrame.Position - center).Magnitude)
				)
			end
			local screenPoint, onScreen =
				camera:WorldToViewportPoint(if state.shotPlansActive then bp else bp)
			local inside = onScreen
				and screenPoint.Z > 0
				and screenPoint.X >= 0
				and screenPoint.Y >= 0
				and screenPoint.X <= camera.ViewportSize.X
				and screenPoint.Y <= camera.ViewportSize.Y
			if not inside and not state.shotPlansActive then
				offscreenSince = offscreenSince or now()
				if now() - (offscreenSince :: number) > OFFSCREEN_MAX then
					record(
						"BALLON_HORS_CHAMP",
						"camera",
						("%.1f s"):format(now() - (offscreenSince :: number))
					)
				end
			else
				offscreenSince = nil
			end
			if mapFrame then
				local ca, cx = pitchCoords(center, camera.CFrame.Position)
				camDot = dot("camera", Color3.fromRGB(255, 0, 255), 8)
				place(camDot :: Frame, math.clamp(ca, -hl, hl), math.clamp(cx, -hw, hw))
			end
		end
	end
	if logLabel and frames % 10 == 0 then
		local lines = {}
		for i = math.max(1, #log - 9), #log do
			local e = log[i]
			table.insert(lines, ("%5.1f %s %s"):format(e.t, e.code, e.detail))
		end
		logLabel.Text = if #lines > 0 then table.concat(lines, "\n") else "aucune anomalie"
	end
end

function MatchDebug.reset()
	started = os.clock()
	table.clear(counts)
	table.clear(log)
	table.clear(lastSeen)
	table.clear(previous)
	table.clear(lockedSince)
	frames = 0
	offscreenSince = nil
end

-- Rapport texte : totaux par anomalie, dernières entrées, et position actuelle de chaque joueur.
function MatchDebug.report(maxEntries: number?): string
	local out = { ("images=%d durée=%.1fs"):format(frames, now()) }
	local codes = {}
	for code, n in counts do
		table.insert(codes, ("%s=%d"):format(code, n))
	end
	table.sort(codes)
	table.insert(out, "anomalies: " .. (if #codes > 0 then table.concat(codes, " ") else "aucune"))
	local n = maxEntries or 25
	for i = math.max(1, #log - n + 1), #log do
		local e = log[i]
		table.insert(out, ("  %6.1f %-20s %s"):format(e.t, e.code, e.detail))
	end
	if view then
		local state = view.debugState()
		if state.folder and state.pitchCenter then
			local parts = {}
			for _, list in state.teams do
				for _, a in list do
					local along, across = pitchCoords(state.pitchCenter, a.root.Position)
					table.insert(
						parts,
						("%s(%s)%.0f,%.0f%s"):format(
							a.model.Name,
							a.role,
							along,
							across,
							if a == state.carrier then "*" else ""
						)
					)
				end
			end
			table.insert(out, "positions: " .. table.concat(parts, " "))
		end
	end
	return table.concat(out, "\n")
end

function MatchDebug.start(matchView: any)
	if not RunService:IsStudio() then
		return
	end
	view = matchView
	-- Mesure en toute fin d'étape de rendu, après toutes les écritures de MatchView : ce qui sera affiché, pas un
	-- état intermédiaire de l'image (faux sauts au report de fin de clip).
	RunService:BindToRenderStep("MatchDebugSample", Enum.RenderPriority.Last.Value + 10, function(dt)
		local ok, err = pcall(sample, dt)
		if not ok then
			record("ERREUR_CONSOLE", "debug", tostring(err))
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.F8 then
			visible = not visible
		end
	end)
end

return MatchDebug
