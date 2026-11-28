--!strict
-- Hologrammes animés du hub (build_holo.py) : rendus et animés côté client uniquement.
-- Pièces importées en pose de repos (Workspace.Tilleuls.HubHolo) ; toutes les animations bouclent sur 10 s.
-- • Invocation (rouge) : avatar R6 flottant, cône de projection, anneau scanner, gyroscopes, portail, particules.
-- • Cosmétiques (violet) : avatar sur plateau tournant, changement de tenue toutes les 2 s, cartes en orbite.
-- • Match amical (or) : ballon géant, mini-terrain tournant, deux mini-joueurs qui se font des passes,
--   anneau de compte à rebours.
-- Animations coupées au-delà de 250 studs (performance).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hub = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Hub"))

local LOOP = 10
local CULL_DISTANCE = 250
local BASE_TRANSPARENCY = 0.5
local HOLO_TINT = 0.35 -- remplissage éclairci vers le blanc (lueur rose / lilas des rendus Blender)
local PARTICLE_SIZE = 0.35
local BALL_AXIS = Vector3.new(0.3, 1, 0).Unit -- inclinaison du ballon géant

local RED = Color3.fromRGB(255, 41, 51)
local VIOLET = Color3.fromRGB(158, 77, 255)
local GOLD = Color3.fromRGB(255, 184, 46)
local CYAN = Color3.fromRGB(38, 230, 255)

-- Scintillement (image Blender, intensité) sur 240 images = 10 s.
local FLICKER = {
	{ 17, 0.82 },
	{ 43, 0.45 },
	{ 45, 0.7 },
	{ 80, 0.9 },
	{ 103, 0.3 },
	{ 151, 0.75 },
	{ 190, 0.5 },
}

local DEFAULT_OUTFITS = {
	Color3.fromRGB(51, 140, 255),
	Color3.fromRGB(255, 56, 64),
	Color3.fromRGB(255, 191, 51),
	Color3.fromRGB(235, 242, 255),
	Color3.fromRGB(64, 255, 128),
}

local HubHologram = {}

type Piece = { part: BasePart, rest: CFrame, edges: { { part: BasePart, offset: CFrame } } }
type Avatar = {
	pieces: { [string]: Piece },
	root: CFrame, -- repère de repos de l'avatar (centre du torse, Y vertical)
	lateral: Vector3, -- axe épaule gauche → épaule droite (repos)
	height: number,
	bottom: number,
}

local folder: Instance? = nil
local pieces: { [string]: Piece } = {}
local fills: { BasePart } = {}
local outfitColors = table.clone(DEFAULT_OUTFITS)
local avatarOverride: Model? = nil

local function phase(t: number, period: number): number
	return 2 * math.pi * (t % period) / period
end

local function flickerFactor(t: number): number
	local frame = math.floor((t % LOOP) * 24) + 1
	for _, key in FLICKER do
		if frame == key[1] then
			return key[2]
		end
	end
	return 1
end

-- Déplace une pièce et ses arêtes (pièces « __Edge » solidaires).
local function place(piece: Piece?, cframe: CFrame)
	if not piece then
		return
	end
	piece.part.CFrame = cframe
	for _, edge in piece.edges do
		edge.part.CFrame = cframe * edge.offset
	end
end

-- Rotation `rotation` (repère monde) autour du point `pivot`, appliquée au repère `cf`.
local function rotateAround(cf: CFrame, pivot: Vector3, rotation: CFrame): CFrame
	return CFrame.new(pivot) * rotation * CFrame.new(-pivot) * cf
end

local function smallestAxis(part: BasePart): Vector3
	local s = part.Size
	if s.X <= s.Y and s.X <= s.Z then
		return Vector3.xAxis
	elseif s.Y <= s.Z then
		return Vector3.yAxis
	end
	return Vector3.zAxis
end

-- ─── Look hologramme ───────────────────────────────────────────────────────

local function holoLook(part: BasePart, color: Color3, outline: boolean)
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Material = Enum.Material.Neon
	part.Color = color:Lerp(Color3.new(1, 1, 1), HOLO_TINT)
	part.Transparency = BASE_TRANSPARENCY
	table.insert(fills, part)
	if outline then
		local box = Instance.new("SelectionBox")
		box.Adornee = part
		box.Color3 = color
		box.LineThickness = 0.04
		box.SurfaceTransparency = 1
		box.Transparency = 0.1
		box.Parent = part
	end
end

local function neonLook(part: BasePart, color: Color3, transparency: number)
	if part:IsA("MeshPart") then
		part.TextureID = ""
	end
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
end

local function colorOf(name: string): Color3
	if string.find(name, "^Holo_Invoc") then
		return RED
	elseif string.find(name, "^Holo_Cosmo") then
		return VIOLET
	elseif string.find(name, "^Holo_Match_B") then
		return CYAN
	end
	return GOLD
end

local AVATAR_PARTS = { Head = true, Torso = true, ArmL = true, ArmR = true, LegL = true, LegR = true }

local function styleAll()
	for name, piece in pieces do
		local color = colorOf(name)
		local kind = string.match(name, "_(%a+)$") or ""
		local isAvatar = AVATAR_PARTS[kind] == true or string.find(name, "_Card%d$") ~= nil
		if name == "Holo_Match_Ball" then
			neonLook(piece.part, CYAN, 0)
		elseif string.find(name, "_Count%d+$") then
			neonLook(piece.part, GOLD, 0.85)
		elseif string.find(name, "_Beam$") then
			neonLook(piece.part, color, 0.85)
			piece.part.Material = Enum.Material.ForceField
		elseif
			string.find(name, "_Scan$")
			or string.find(name, "Gyro")
			or string.find(name, "PortalRing")
		then
			neonLook(piece.part, color, 0.15)
		elseif
			string.find(name, "_Flash$")
			or string.find(name, "_Circle$")
			or string.find(name, "_Lines$")
			or string.find(name, "_P%d+$")
		then
			neonLook(piece.part, color, 0.2)
		else
			holoLook(piece.part, color, isAvatar)
		end
		for _, edge in piece.edges do
			neonLook(edge.part, color, 0.05)
		end
	end
	-- Une petite lumière de la couleur du pôle dans chaque hologramme.
	for _, name in { "Holo_Invoc_Torso", "Holo_Cosmo_Torso", "Holo_Match_Field" } do
		local piece = pieces[name]
		if piece then
			local light = Instance.new("PointLight")
			light.Color = colorOf(name)
			light.Range = 14
			light.Brightness = 1.2
			light.Shadows = false
			light.Parent = piece.part
		end
	end
end

-- ─── Avatars R6 ────────────────────────────────────────────────────────────

local function avatar(prefix: string): Avatar?
	local list: { [string]: Piece } = {}
	for kind in AVATAR_PARTS do
		local piece = pieces[prefix .. kind]
		if not piece then
			return nil
		end
		list[kind] = piece
	end
	local torso = list.Torso.part
	local lateralVector = list.ArmR.rest.Position - list.ArmL.rest.Position
	local lateral = Vector3.new(lateralVector.X, 0, lateralVector.Z).Unit
	local bottom = math.min(
		list.LegL.rest.Position.Y - list.LegL.part.Size.Y / 2,
		list.LegR.rest.Position.Y - list.LegR.part.Size.Y / 2
	)
	local top = list.Head.rest.Position.Y + list.Head.part.Size.Y / 2
	return {
		pieces = list,
		root = CFrame.new(torso.Position),
		lateral = lateral,
		height = top - bottom,
		bottom = bottom,
	}
end

-- Pose de l'avatar : racine (tour, flottement), bras en opposition, tête, jambes (angles en radians).
type Pose = {
	yaw: number,
	lift: number,
	armL: number,
	armR: number,
	head: number,
	legL: number?,
	legR: number?,
}

local function poseAvatar(a: Avatar, pose: Pose, base: CFrame?)
	local origin = a.root.Position
	local root = CFrame.new(origin + Vector3.new(0, pose.lift, 0))
		* CFrame.Angles(0, pose.yaw, 0)
		* CFrame.new(-origin)
	local world = if base then base * root else root
	local function joint(kind: string, pivotOffset: number, axis: Vector3, angle: number)
		local piece = a.pieces[kind]
		local rest = piece.rest
		local pivot = rest.Position + Vector3.new(0, pivotOffset, 0)
		place(piece, world * rotateAround(rest, pivot, CFrame.fromAxisAngle(axis, angle)))
	end
	local armTop = a.pieces.ArmL.part.Size.Y / 2 - a.pieces.ArmL.part.Size.X / 2
	local legTop = a.pieces.LegL.part.Size.Y / 2
	joint("ArmL", armTop, a.lateral, pose.armL)
	joint("ArmR", armTop, a.lateral, pose.armR)
	joint("LegL", legTop, a.lateral, pose.legL or 0)
	joint("LegR", legTop, a.lateral, pose.legR or 0)
	joint("Head", -a.pieces.Head.part.Size.Y / 2, Vector3.yAxis, pose.head)
	place(a.pieces.Torso, world * a.pieces.Torso.rest)
end

local function idlePose(t: number, turns: number): Pose
	local swing = math.rad(13) * math.sin(phase(t, 5))
	return {
		yaw = turns * phase(t, LOOP),
		lift = 0.5 * math.sin(phase(t, 5)),
		armL = swing,
		armR = -swing,
		head = math.rad(14) * math.sin(phase(t, LOOP)),
	}
end

-- ─── Scènes ────────────────────────────────────────────────────────────────

local function spin(name: string, axis: Vector3, angle: number)
	local piece = pieces[name]
	if piece then
		place(piece, rotateAround(piece.rest, piece.rest.Position, CFrame.fromAxisAngle(axis, angle)))
	end
end

local function makeInvocation(): ((t: number) -> ())?
	local a = avatar("Holo_Invoc_")
	if not a then
		return nil
	end
	local particles: { Piece } = {}
	for i = 0, 21 do
		local piece = pieces[("Holo_Invoc_P%02d"):format(i)]
		if piece then
			piece.part.Size = Vector3.one * PARTICLE_SIZE
			table.insert(particles, piece)
		end
	end
	local scan = pieces.Holo_Invoc_Scan
	local halo = Hub.part("Hub_Invocation_Halo__HubRed")
	local portal = pieces.Holo_Invoc_PortalRing
	local portalAxis = if portal then smallestAxis(portal.part) else Vector3.zAxis
	return function(t)
		poseAvatar(a, idlePose(t, 1))
		spin("Holo_Invoc_Beam", Vector3.yAxis, t * math.pi / LOOP) -- continu : pas de retour brusque
		spin("Holo_Invoc_Gyro0", Vector3.new(1, 0, 0.35).Unit, phase(t, LOOP))
		spin("Holo_Invoc_Gyro1", Vector3.new(-0.35, 0, 1).Unit, -phase(t, LOOP))
		spin("Holo_Invoc_PortalRing", portalAxis, phase(t, LOOP))
		if scan then
			-- Monte puis redescend le long de l'avatar (aller-retour 5 s).
			local u = 0.5 - 0.5 * math.cos(phase(t, 5))
			local y = a.bottom + u * a.height
			place(scan, CFrame.new(scan.rest.Position.X, y, scan.rest.Position.Z))
		end
		for i, piece in particles do
			local u = ((t + i * 2.5 / #particles) % 2.5) / 2.5
			place(piece, piece.rest + Vector3.new(0, 18 * u, 0))
			piece.part.Transparency = 0.15 + 0.85 * u
		end
		if halo then
			halo.Transparency = 0.15 + 0.2 * (0.5 + 0.5 * math.sin(phase(t, 2.5)))
		end
	end
end

local function makeCosmetics(): ((t: number) -> ())?
	local a = avatar("Holo_Cosmo_")
	if not a then
		return nil
	end
	local scan, flash = pieces.Holo_Cosmo_Scan, pieces.Holo_Cosmo_Flash
	local flashSize = if flash then flash.part.Size else Vector3.one
	local outfit = { a.pieces.Torso.part, a.pieces.ArmL.part, a.pieces.ArmR.part }
	local center = a.root.Position
	local lastOutfit = -1
	return function(t)
		poseAvatar(a, idlePose(t, 1))
		-- Cartes de maillots en orbite (sens inverse de l'avatar), légère ondulation.
		for i = 0, 3 do
			local piece = pieces["Holo_Cosmo_Card" .. i]
			if piece then
				local orbit = CFrame.new(center) * CFrame.Angles(0, -phase(t, LOOP), 0) * CFrame.new(-center)
				local wave = 0.3 * math.sin(phase(t, 5) + i * math.pi / 2)
				place(piece, orbit * piece.rest + Vector3.new(0, wave, 0))
			end
		end
		-- Cycle de 2 s : balayage de haut en bas en 0,6 s, onde au sol, tenue changée à mi-balayage.
		local cycle = t % 2
		local index = math.floor(t / 2) % #outfitColors + 1
		if cycle >= 0.3 and index ~= lastOutfit then
			lastOutfit = index
			for _, part in outfit do
				part.Color = outfitColors[index]
			end
		end
		if scan then
			local u = math.clamp(cycle / 0.6, 0, 1)
			local y = a.bottom + a.height * (1 - u)
			place(scan, CFrame.new(scan.rest.Position.X, y, scan.rest.Position.Z))
			scan.part.Transparency = if cycle < 0.6 then 0.1 else 1
		end
		if flash then
			local u = math.clamp((cycle - 0.6) / 0.8, 0, 1)
			local grow = 1 + 9 * u
			flash.part.Size = Vector3.new(flashSize.X * grow, flashSize.Y, flashSize.Z * grow)
			flash.part.Transparency = if cycle < 0.6 then 1 else 0.2 + 0.8 * u
		end
	end
end

local function makeMatch(): ((t: number) -> ())?
	local playerA, playerB = avatar("Holo_Match_A_"), avatar("Holo_Match_B_")
	local field = pieces.Holo_Match_Field
	local ball = pieces.Holo_Match_Ball
	if not playerA or not playerB or not field or not ball then
		return nil
	end
	local giant = Hub.part("Hub_MatchBall")
	local giantRest = if giant then giant.CFrame else nil
	local center = field.rest.Position
	local footA = ball.rest.Position
	local footB = footA + 2 * (Vector3.new(center.X, footA.Y, center.Z) - footA)
	local pitchParts = { "Holo_Match_Field", "Holo_Match_Lines", "Holo_Match_Circle" }
	local counts: { Piece } = {}
	for i = 0, 11 do
		local piece = pieces[("Holo_Match_Count%02d"):format(i)]
		if piece then
			table.insert(counts, piece)
		end
	end

	-- Frappe : jambe droite −55° puis +14°, bras qui s'écartent ; s = temps depuis la frappe.
	local function kickPose(s: number): Pose
		local leg = 0
		if s < 0.25 then
			leg = -math.rad(55) * (s / 0.25)
		elseif s < 0.4 then
			leg = -math.rad(55) + math.rad(69) * ((s - 0.25) / 0.15)
		elseif s < 0.8 then
			leg = math.rad(14) * (1 - (s - 0.4) / 0.4)
		end
		local arms = if s < 0.8 then math.rad(25) * math.sin(math.pi * s / 0.8) else 0
		return { yaw = 0, lift = 0, armL = arms, armR = -arms, head = 0, legR = leg }
	end

	return function(t)
		local pitch = CFrame.new(center) * CFrame.Angles(0, t * math.pi / LOOP, 0) * CFrame.new(-center) -- ½ tour / 10 s, continu
		for _, name in pitchParts do
			local piece = pieces[name]
			if piece then
				place(piece, pitch * piece.rest)
			end
		end
		local cycle = t % 2
		poseAvatar(playerA, kickPose(cycle), pitch)
		poseAvatar(playerB, kickPose((cycle - 1) % 2), pitch)
		-- Balle en cloche (3 studs) : A → B pendant la 1re seconde, B → A pendant la 2e.
		local from, to = footA, footB
		local u = cycle
		if cycle >= 1 then
			from, to, u = footB, footA, cycle - 1
		end
		local arc = from:Lerp(to, u) + Vector3.new(0, 3 * 4 * u * (1 - u), 0)
		place(ball, pitch * CFrame.new(arc))
		-- Compte à rebours : un segment de plus toutes les 0,7 s, tous éteints à 8,9 s.
		local lit = if (t % LOOP) < 8.9 then math.floor((t % LOOP) / 0.7) + 1 else 0
		for i, piece in counts do
			piece.part.Transparency = if i <= lit then 0 else 0.85
		end
		if giant and giantRest then
			giant.CFrame = rotateAround(
				giantRest,
				giantRest.Position,
				CFrame.fromAxisAngle(BALL_AXIS, phase(t, LOOP)) -- 1 tour / 10 s sur un axe légèrement incliné
			)
		end
	end
end

-- ─── API ───────────────────────────────────────────────────────────────────

-- Couleurs des tenues du pôle Cosmétiques (plus tard : vrais cosmétiques du joueur).
function HubHologram.setOutfitColors(list: { Color3 })
	if #list > 0 then
		outfitColors = table.clone(list)
	end
end

-- Remplacer plus tard l'avatar holographique de l'Invocation par l'avatar du joueur (à brancher).
function HubHologram.setAvatarModel(model: Model?)
	avatarOverride = model
end

function HubHologram.getAvatarModel(): Model?
	return avatarOverride
end

local function collect(root: Instance)
	for _, part in root:GetChildren() do
		if part:IsA("BasePart") and not string.find(part.Name, "__Edge$") then
			pieces[part.Name] = { part = part, rest = part.CFrame, edges = {} }
		end
	end
	for _, part in root:GetChildren() do
		local base = string.match(part.Name, "^(.+)__Edge$")
		if base and part:IsA("BasePart") and pieces[base] then
			table.insert(
				pieces[base].edges,
				{ part = part, offset = pieces[base].rest:Inverse() * part.CFrame }
			)
		end
	end
end

function HubHologram.start()
	task.spawn(function()
		local map = workspace:WaitForChild(Hub.MAP_NAME, 60)
		local holo = if map then map:WaitForChild(Hub.HOLO, 60) else nil
		if not holo then
			warn("[Hub] hologrammes introuvables (Workspace.Tilleuls.HubHolo).")
			return
		end
		folder = holo
		collect(holo)
		styleAll()
		local scenes = {}
		for _, make in { makeInvocation, makeCosmetics, makeMatch } do
			local scene = make()
			if scene then
				table.insert(scenes, scene)
			end
		end
		local center = Hub.center()
		local started = os.clock()
		RunService.RenderStepped:Connect(function()
			local camera = workspace.CurrentCamera
			if not center or not folder or folder.Parent == nil then
				return
			end
			if (camera.CFrame.Position - center).Magnitude > CULL_DISTANCE then
				return
			end
			local t = os.clock() - started
			for _, scene in scenes do
				scene(t)
			end
			local factor = flickerFactor(t)
			local transparency = BASE_TRANSPARENCY + (1 - factor) * (0.8 - BASE_TRANSPARENCY) / 0.7
			for _, part in fills do
				part.Transparency = math.min(transparency, 0.85)
			end
		end)
	end)
end

return HubHologram
