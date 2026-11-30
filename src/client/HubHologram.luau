--!strict
-- Hologrammes animés du hub (build_holo.py) : rendus et animés côté client uniquement.
-- Pièces importées en pose de repos (Workspace.Tilleuls.HubHolo) ; toutes les animations bouclent sur 10 s.
-- • Invocation (rouge) : avatar R6 flottant, cône de projection, anneau scanner, gyroscopes, portail, particules.
-- • Cosmétiques (violet) : avatar sur plateau tournant, changement de tenue toutes les 2 s, cartes en orbite.
-- • Match amical (or) : ballon géant, mini-terrain tournant, deux mini-joueurs qui se font des passes,
--   anneau de compte à rebours.
-- Animations coupées au-delà de 250 studs (performance).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Hub = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("Hub"))
local Theme = require(script.Parent:WaitForChild("UI"):WaitForChild("Theme"))

local LOOP = 10
local CULL_DISTANCE = 250
local BASE_TRANSPARENCY = 0.5
local HOLO_TINT = 0.35 -- remplissage éclairci vers le blanc (lueur rose / lilas des rendus Blender)
local PARTICLE_SIZE = 0.35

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

-- ─── Pôle « Match amical » : mise en scène VS (Gala) ───────────────────────
-- Deux avatars R6 holographiques face à face, un ballon scripté, un emblème VS, une arène miniature
-- et un anneau de compte à rebours. Construit en pièces Roblox animées côté client (≤ 60 pièces).

local VS_GOLD = Color3.fromHex("D9BE86")
local VS_ACCENT = Color3.fromRGB(255, 184, 46)
local VS_RED = Color3.fromRGB(220, 60, 64)
local VS_UNIT = 0.35

local function vsPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	tint: Color3,
	transparency: number,
	material: Enum.Material?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Size = size
	part.CFrame = cframe
	part.Color = tint
	part.Transparency = transparency
	part.Material = material or Enum.Material.Neon
	part.Parent = parent
	return part
end

type VSAvatar = {
	root: CFrame,
	torso: Part,
	head: Part,
	armL: Part,
	armR: Part,
	legL: Part,
	legR: Part,
}

local function vsAvatar(parent: Instance, name: string, root: CFrame, tint: Color3): VSAvatar
	local u = VS_UNIT
	local function outline(part: Part)
		local box = Instance.new("SelectionBox")
		box.Adornee = part
		box.Color3 = tint
		box.LineThickness = 0.05
		box.SurfaceTransparency = 1
		box.Transparency = 0.1
		box.Parent = part
	end
	local torso = vsPart(
		parent,
		name .. "_Torso",
		Vector3.new(2, 2, 1) * u,
		root * CFrame.new(0, 1.35, 0),
		tint,
		0.2,
		Enum.Material.Neon
	)
	local head = vsPart(
		parent,
		name .. "_Head",
		Vector3.new(1.2, 1.2, 1.2) * u,
		root * CFrame.new(0, 1.95, 0),
		tint:Lerp(Color3.new(1, 1, 1), 0.35),
		0.05,
		Enum.Material.Neon
	)
	local armL = vsPart(
		parent,
		name .. "_ArmL",
		Vector3.new(0.9, 1.8, 0.9) * u,
		root * CFrame.new(-0.55, 1.35, 0),
		tint,
		0.28,
		Enum.Material.Neon
	)
	local armR = vsPart(
		parent,
		name .. "_ArmR",
		Vector3.new(0.9, 1.8, 0.9) * u,
		root * CFrame.new(0.55, 1.35, 0),
		tint,
		0.28,
		Enum.Material.Neon
	)
	local legL = vsPart(
		parent,
		name .. "_LegL",
		Vector3.new(0.9, 2, 0.9) * u,
		root * CFrame.new(-0.22, 0.65, 0),
		tint,
		0.3,
		Enum.Material.Neon
	)
	local legR = vsPart(
		parent,
		name .. "_LegR",
		Vector3.new(0.9, 2, 0.9) * u,
		root * CFrame.new(0.22, 0.65, 0),
		tint,
		0.3,
		Enum.Material.Neon
	)
	for _, part in { torso, head, armL, armR, legL, legR } do
		outline(part)
		local light = Instance.new("PointLight")
		light.Color = tint
		light.Range = 6
		light.Brightness = 0.5
		light.Shadows = false
		light.Parent = part
	end
	return { root = root, torso = torso, head = head, armL = armL, armR = armR, legL = legL, legR = legR }
end

-- Pose : balancement, bras (radians), jambes (radians), tête (radians).
local function vsPose(
	av: VSAvatar,
	bob: number,
	armL: number,
	armR: number,
	legL: number,
	legR: number,
	headYaw: number
)
	local root = av.root
	local u = VS_UNIT
	av.torso.CFrame = root * CFrame.new(0, 1.35 + bob, 0)
	av.head.CFrame = root * CFrame.new(0, 1.95 + bob, 0) * CFrame.Angles(0, headYaw, 0)
	local shoulderY = 1.65 + bob
	local armHalf = 1.8 * u / 2
	av.armL.CFrame = root
		* CFrame.new(-0.55, shoulderY, 0)
		* CFrame.Angles(armL, 0, 0)
		* CFrame.new(0, -armHalf, 0)
	av.armR.CFrame = root
		* CFrame.new(0.55, shoulderY, 0)
		* CFrame.Angles(armR, 0, 0)
		* CFrame.new(0, -armHalf, 0)
	local hipY = 1.0 + bob
	local legHalf = 2 * u / 2
	av.legL.CFrame = root
		* CFrame.new(-0.22, hipY, 0)
		* CFrame.Angles(legL, 0, 0)
		* CFrame.new(0, -legHalf, 0)
	av.legR.CFrame = root * CFrame.new(0.22, hipY, 0) * CFrame.Angles(legR, 0, 0) * CFrame.new(0, -legHalf, 0)
end

-- Une seule sphère de match : supprime les doublons, garde/recrée « Hub_MatchBall ».
local function sanitizeBall(parent: Instance, fallbackCFrame: CFrame): BasePart
	local kept: BasePart? = nil
	for _, descendant in workspace:GetDescendants() do
		if descendant:IsA("BasePart") then
			if descendant.Name == "Hub_MatchBall" then
				if kept == nil and descendant:IsDescendantOf(workspace) then
					kept = descendant
				else
					descendant:Destroy()
				end
			elseif descendant.Name == "Holo_Match_Ball" then
				descendant:SetAttribute("VSHidden", true)
				descendant.Transparency = 1
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
			end
		end
	end
	local ball = kept
	if not ball then
		ball = Instance.new("Part")
		ball.Name = "Hub_MatchBall"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 1.4
		ball.Parent = parent
	end
	if ball:IsA("BasePart") then
		if ball:IsA("MeshPart") then
			ball.TextureID = ""
		end
		if ball.Size.Magnitude > 5 then
			ball.Size = Vector3.one * 1.4
		end
		ball.Anchored = true
		ball.CanCollide = false
		ball.CanQuery = false
		ball.CanTouch = false
		ball.Massless = true
		ball.Material = Enum.Material.Neon
		ball.Color = Color3.new(1, 1, 1)
		ball.Transparency = 0.25
		ball.CFrame = fallbackCFrame
		ball.Parent = ball.Parent or parent
	end
	return ball
end

local function makeMatch(): ((t: number) -> ())?
	local pole = Hub.part(Hub.POLE_MATCH)
	if not pole then
		return nil
	end
	local frame = Hub.frame()
	local axis = if frame then frame.XVector else Vector3.xAxis
	local ground = pole.Position.Y - pole.Size.Y / 2
	-- La scène flotte au-dessus du socle, face au ciel : lisible même en plein jour.
	local center = Vector3.new(pole.Position.X, ground + 12, pole.Position.Z)

	local container = Instance.new("Model")
	container.Name = "VS"
	container.Parent = folder or pole

	-- Socles.
	vsPart(
		container,
		"Socle_A",
		Vector3.new(3.2, 0.3, 3.2),
		CFrame.new(center - axis * 3 + Vector3.new(0, 0.15, 0)),
		VS_GOLD,
		0.35,
		Enum.Material.SmoothPlastic
	)
	vsPart(
		container,
		"Socle_B",
		Vector3.new(3.2, 0.3, 3.2),
		CFrame.new(center + axis * 3 + Vector3.new(0, 0.15, 0)),
		VS_GOLD,
		0.35,
		Enum.Material.SmoothPlastic
	)

	local posA = center - axis * 3
	local posB = center + axis * 3
	local rootA = CFrame.lookAt(posA, Vector3.new(posB.X, posA.Y, posB.Z))
	local rootB = CFrame.lookAt(posB, Vector3.new(posA.X, posB.Y, posA.Z))
	local avatarA = vsAvatar(container, "VS_A", rootA, Color3.fromRGB(80, 150, 255))
	local avatarB = vsAvatar(container, "VS_B", rootB, VS_RED)

	-- Arène miniature : lignes Neon fines au sol (pas de disque plein qui éblouit).
	local line1 = vsPart(
		container,
		"VS_LineA",
		Vector3.new(0.08, 0.06, 6),
		CFrame.new(center + Vector3.new(0, 0.12, 0)),
		VS_GOLD,
		0.45
	)
	local line2 = vsPart(
		container,
		"VS_LineB",
		Vector3.new(6, 0.06, 0.08),
		CFrame.new(center + Vector3.new(0, 0.12, 0)),
		VS_GOLD,
		0.45
	)

	-- Ballon (une seule sphère).
	local ballA = posA + Vector3.new(0, 0.6, 0) - axis * 0.6
	local ball = sanitizeBall(container, CFrame.new(ballA))
	local trail = Instance.new("Trail")
	local attach0 = Instance.new("Attachment")
	local attach1 = Instance.new("Attachment")
	attach0.Parent = ball
	attach1.Parent = ball
	attach0.Position = Vector3.new(0, 0.3, 0)
	attach1.Position = Vector3.new(0, -0.3, 0)
	trail.Attachment0 = attach0
	trail.Attachment1 = attach1
	trail.Lifetime = 0.25
	trail.Color = ColorSequence.new(VS_GOLD)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.Parent = ball
	local glow = Instance.new("PointLight")
	glow.Color = Color3.new(1, 1, 1)
	glow.Range = 4
	glow.Brightness = 0.4
	glow.Parent = ball

	-- Emblème « VS » : deux chevrons dorés qui se croisent + lettres Merriweather.
	local emblem = vsPart(
		container,
		"VS_Emblem",
		Vector3.new(0.1, 0.9, 1.8),
		CFrame.new(center + Vector3.new(0, 4.6, 0)) * CFrame.Angles(0, math.rad(90), 0),
		VS_GOLD,
		0.15,
		Enum.Material.SmoothPlastic
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0
	gui.Parent = emblem
	local letters = Instance.new("TextLabel")
	letters.Size = UDim2.fromScale(1, 1)
	letters.BackgroundTransparency = 1
	letters.FontFace = Theme.Font.world
	letters.TextScaled = true
	letters.TextColor3 = VS_GOLD
	letters.Text = "V S"
	letters.Parent = gui
	local chevronL = vsPart(
		container,
		"VS_ChevronL",
		Vector3.new(0.06, 0.14, 2.0),
		CFrame.new(center + Vector3.new(-0.2, 4.6, 0)) * CFrame.Angles(math.rad(40), 0, 0),
		VS_GOLD,
		0.35
	)
	local chevronR = vsPart(
		container,
		"VS_ChevronR",
		Vector3.new(0.06, 0.14, 2.0),
		CFrame.new(center + Vector3.new(0.2, 4.6, 0)) * CFrame.Angles(math.rad(-40), 0, 0),
		VS_GOLD,
		0.35
	)
	chevronL.CanQuery = false
	chevronR.CanQuery = false

	-- Particules dorées de l'emblème.
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 6
	emitter.Lifetime = NumberRange.new(1, 2)
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.Acceleration = Vector3.new(0, 1.5, 0)
	emitter.Size = NumberSequence.new(0.15)
	emitter.Color = ColorSequence.new(VS_GOLD)
	emitter.LightEmission = 1
	emitter.Parent = emblem

	-- Anneau de compte à rebours (12 segments).
	local counts: { Part } = {}
	for i = 0, 11 do
		local a = 2 * math.pi * i / 12
		local offset = Vector3.new(math.cos(a), 0, math.sin(a)) * 4.4
		local tangent = Vector3.new(-math.sin(a), 0, math.cos(a))
		local seg = vsPart(
			container,
			("VS_Count%02d"):format(i),
			Vector3.new(0.35, 0.08, 0.35),
			CFrame.lookAt(
				center + offset + Vector3.new(0, 0.2, 0),
				center + offset + tangent + Vector3.new(0, 0.2, 0)
			),
			VS_ACCENT,
			0.85
		)
		counts[i + 1] = seg
	end

	-- Balayage lumineux (un trait fin qui monte le long des avatars).
	local scan = vsPart(
		container,
		"VS_Scan",
		Vector3.new(6, 0.03, 0.2),
		CFrame.new(center + Vector3.new(0, 0.6, 0)),
		VS_ACCENT,
		0.7
	)

	local footA = posA + Vector3.new(0, 0.45, 0) - axis * 0.5
	local chestB = posB + Vector3.new(0, 1.5, 0)
	local kneeB = posB + Vector3.new(0, 1.1, 0)

	return function(t: number)
		local loop = t % LOOP
		local breathe = math.sin(phase(t, 2.5)) * 0.04
		local juggle = loop < 3
		local lobbing = loop >= 3 and loop < 4.2
		local control = loop >= 4.2 and loop < 5.4

		-- Le joueur dans la zone : les avatars tournent la tête vers lui et l'emblème s'illumine.
		local character = Players.LocalPlayer.Character
		local rootPart = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local near = rootPart ~= nil and (rootPart.Position - center).Magnitude <= Hub.ZONE_RADIUS + 2
		local headTurn = if near then math.rad(18) else math.rad(6) * math.sin(phase(t, 5))

		-- Avatars : respiration ; A jongle (jambe droite), B contrôle (bras levés).
		local kickA = if juggle then math.rad(45) * math.max(0, math.sin(loop * math.pi)) else 0
		local armB = if control then math.rad(80) else math.rad(8) * math.sin(phase(t, 3))
		vsPose(
			avatarA,
			breathe,
			math.rad(10) * math.sin(phase(t, 3)),
			-math.rad(10) * math.sin(phase(t, 3)),
			0,
			kickA,
			headTurn
		)
		vsPose(avatarB, -breathe, armB, -armB, 0, 0, -headTurn)

		-- Ballon scripté (aucune physique).
		local ballCFrame: CFrame
		if juggle then
			local bounce = math.abs(math.sin(loop * math.pi)) -- 3 touches en 3 s
			ballCFrame = CFrame.new(footA + Vector3.new(0, 0.2 + 1.4 * bounce, 0))
		elseif lobbing then
			local u = (loop - 3) / 1.2
			local arc = footA:Lerp(chestB, u) + Vector3.new(0, 3 * 4 * u * (1 - u), 0)
			ballCFrame = CFrame.new(arc)
		elseif control then
			local u = math.clamp((loop - 4.2) / 1.2, 0, 1)
			ballCFrame = CFrame.new(chestB + Vector3.new(0, -0.6 * math.sin(u * math.pi), 0))
		else
			ballCFrame = CFrame.new(kneeB + Vector3.new(0, 0.2, 0))
		end
		ball.CFrame = ballCFrame
		ball.Transparency = 0.25

		-- Emblème : rotation lente (±12°) et pulsation à la passe.
		local angle = math.rad(12) * math.sin(phase(t, 8))
		emblem.CFrame = CFrame.new(center + Vector3.new(0, 4.6, 0))
			* CFrame.Angles(0, math.rad(90) + angle, 0)
		local pulse = if lobbing then 1 else 0
		emblem.Transparency = if near then 0.05 else 0.15 + 0.25 * (1 - pulse)

		-- Arène : demi-tour par boucle.
		local rotation = CFrame.new(center) * CFrame.Angles(0, loop * math.pi / LOOP, 0) * CFrame.new(-center)
		line1.CFrame = rotation * CFrame.new(center + Vector3.new(0, 0.12, 0))
		line2.CFrame = rotation
			* CFrame.new(center + Vector3.new(0, 0.12, 0))
			* CFrame.Angles(0, math.rad(90), 0)

		-- Compte à rebours : un segment de plus toutes les 0,7 s.
		local lit = if loop < 8.9 then math.floor(loop / 0.7) + 1 else 0
		for i, seg in counts do
			seg.Transparency = if i <= lit then 0.15 else 0.85
		end

		-- Balayage : monte en 2 s puis repart.
		local scanU = (loop % 2) / 2
		scan.CFrame = CFrame.new(center + Vector3.new(0, 0.3 + scanU * 4.2, 0))
		scan.Transparency = 0.6 + 0.35 * scanU

		-- Scintillement léger (3 fois par boucle).
		local flickering = flickerFactor(t) < 0.6
		line1.Transparency = if flickering then 0.65 else 0.45
		line2.Transparency = if flickering then 0.65 else 0.45
		if flickering then
			for _, seg in counts do
				if seg.Transparency < 0.5 then
					seg.Transparency = math.min(seg.Transparency + 0.2, 1)
				end
			end
		end
	end
end

-- Masque les pièces importées du pôle Match (remplacées par la scène VS) et les retire du scintillement.
local function hideImportedMatch()
	-- Géométrie du pôle d'origine (socle doré, obélisque) : masquée sous la scène VS.
	local hubFolder = folder and folder.Parent
	if hubFolder then
		for _, descendant in hubFolder:GetDescendants() do
			if descendant:IsA("BasePart") and string.find(descendant.Name, "^Hub_MatchAmical") then
				descendant.Transparency = 1
				descendant.CanCollide = false
				descendant.CanQuery = false
				descendant.CanTouch = false
			end
		end
	end
	local names = {
		"Holo_Match_A_Head",
		"Holo_Match_A_Torso",
		"Holo_Match_A_ArmL",
		"Holo_Match_A_ArmR",
		"Holo_Match_A_LegL",
		"Holo_Match_A_LegR",
		"Holo_Match_B_Head",
		"Holo_Match_B_Torso",
		"Holo_Match_B_ArmL",
		"Holo_Match_B_ArmR",
		"Holo_Match_B_LegL",
		"Holo_Match_B_LegR",
		"Holo_Match_Field",
		"Holo_Match_Lines",
		"Holo_Match_Circle",
		"Holo_Match_Beam",
	}
	for _, name in names do
		local piece = pieces[name]
		if piece then
			piece.part.Transparency = 1
			piece.part.CanQuery = false
			piece.part.CanTouch = false
		end
	end
	for i = 0, 11 do
		local piece = pieces[("Holo_Match_Count%02d"):format(i)]
		if piece then
			piece.part.Transparency = 1
		end
	end
	local kept = {}
	for _, part in fills do
		if not string.find(part.Name, "^Holo_Match") then
			table.insert(kept, part)
		end
	end
	table.clear(fills)
	for _, part in kept do
		table.insert(fills, part)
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
		hideImportedMatch()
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
