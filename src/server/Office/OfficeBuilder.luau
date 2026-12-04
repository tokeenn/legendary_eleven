--!strict
-- Bureau du coach (hub) — « loge du coach, soir de match » (DA Gala).
-- Bois sombre et moulures dorées, baie vitrée panoramique sur le stade de nuit (projecteurs allumés),
-- bureau à liseré doré, table tactique holographique, vitrine à trophées éclairée, fanion et plaque.
-- Repère local : sol en y = 0 ; le coach est assis derrière le bureau, face à la caméra (−Z) ;
-- la fenêtre est derrière lui (+Z). API inchangée (OfficeService, OfficeView).
-- Décor : modèle 3D Arène `ServerStorage.OfficeTemplate` (ART-003) si présent, sinon ancien décor par code (repli).
-- Textes en DA « Arène » (Montserrat italique, `Config/WorldStyle`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WorldStyle =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"):WaitForChild("WorldStyle"))

local OfficeBuilder = {}

local hex = Color3.fromHex

local COLOR = {
	floor = hex("1E1511"),
	floorLight = hex("2A1D16"),
	wall = hex("2A1E18"),
	panel = hex("33251D"),
	moulding = hex("D9BE86"),
	ceiling = hex("0A0F1C"),
	desk = hex("2E2019"),
	deskTop = hex("241812"),
	leather = hex("241A15"),
	metal = hex("3A3F47"),
	brass = hex("C9A24A"),
	screen = hex("0B1428"),
	cream = hex("EFE7D8"),
	glass = hex("BFD9F2"),
	grass = hex("2E8B3E"),
	grassLight = hex("379A47"),
	line = hex("FFFFFF"),
	concrete = hex("4A4A50"),
	ink = hex("0A0F1C"),
	lampWarm = hex("FFE3B0"),
	lampStadium = hex("FFF5DC"),
	turfBlue = hex("2E6FD6"),
}

export type Office = {
	model: Model,
	seat: Seat,
	pennant: BasePart,
	nameplate: TextLabel,
	-- Bloc de couleur de l'école à gauche de la plaque (OfficeService.refresh).
	nameplateAccent: Frame,
	clubLabel: TextLabel,
	-- Bandes Neon à la couleur de l'école (bureau 3D uniquement ; vide en repli).
	schoolNeons: { BasePart },
}

type PartProps = {
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	shape: Enum.PartType?,
	name: string?,
}

local function build(model: Model, origin: CFrame, props: PartProps): Part
	local p = Instance.new("Part")
	p.Name = props.name or "Part"
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		p.Shape = props.shape
	end
	p.Size = props.size
	p.CFrame = origin * props.cframe
	p.Color = props.color
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.Transparency = props.transparency or 0
	p.Reflectance = props.reflectance or 0
	p.Parent = model
	return p
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

local function surfaceText(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	font: Font,
	textColor: Color3,
	background: Color3?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	-- 40 px/stud rendait la plaque du coach floue au premier plan (texte 900 italique) : 120 px/stud.
	gui.PixelsPerStud = 120
	gui.LightInfluence = 0 -- écrans et plaques lumineux : lisibles même dans la pénombre
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if background then 0 else 1
	label.BackgroundColor3 = background or Color3.new()
	label.FontFace = font
	label.TextScaled = true
	label.TextColor3 = textColor
	label.Text = text
	label.Parent = gui
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.Parent = label
	return label
end

-- Plaque Arène : bandeau nuit (fond du SurfaceGui), bloc couleur de l'école à gauche, filet cyan, nom 900 italique.
-- `background` : couleur de fond du SurfaceGui (nil = la pièce porte déjà la couleur nuit).
local function arenaNameplate(part: BasePart, face: Enum.NormalId, background: Color3?): (TextLabel, Frame)
	local nameplate = surfaceText(part, face, "COACH", WorldStyle.Font.title, WorldStyle.Color.white)
	nameplate.Size = UDim2.fromScale(0.86, 1)
	nameplate.Position = UDim2.fromScale(0.14, 0)
	nameplate.TextXAlignment = Enum.TextXAlignment.Left
	nameplate.TextWrapped = false -- une seule ligne, réduite par TextScaled
	nameplate.ZIndex = 2
	local gui = nameplate.Parent :: SurfaceGui
	-- TextScaled plafonne à 100 px : sur la grande plaque du bureau v2 (×3,571) à 120 px/stud, le nom restait minuscule.
	-- Toile calée sur la hauteur de la plaque (≈ 150 px) : le texte remplit la plaque.
	local faceHeight = if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom
		then part.Size.Z
		else part.Size.Y
	gui.PixelsPerStud = math.min(120, 150 / math.max(faceHeight, 0.1))
	if background then
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.BorderSizePixel = 0
		fill.BackgroundColor3 = background
		fill.Size = UDim2.fromScale(1, 1)
		fill.ZIndex = 0
		fill.Parent = gui
	end
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.BorderSizePixel = 0
	accent.BackgroundColor3 = WorldStyle.Color.cyan
	accent.Size = UDim2.fromScale(0.09, 1)
	accent.ZIndex = 1
	accent.Parent = gui
	-- Filet cyan en bas du bandeau (en-têtes Arène).
	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = WorldStyle.Color.cyan
	rule.AnchorPoint = Vector2.new(0, 1)
	rule.Position = UDim2.fromScale(0, 1)
	rule.Size = UDim2.fromScale(1, 0.06)
	rule.ZIndex = 1
	rule.Parent = gui
	return nameplate, accent
end

local function pointLight(parent: Instance, color: Color3, range: number, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range
	light.Brightness = brightness
	light.Shadows = false
	light.Parent = parent
end

-- ─── Pièce ─────────────────────────────────────────────────────────────────

local ROOM_W, ROOM_D, ROOM_H = 26, 22, 14 -- x ∈ [-13, 13], z ∈ [-11, 11]
local WINDOW_X, WINDOW_Y0, WINDOW_Y1 = 9, 2.2, 12

local function buildRoom(m: Model, o: CFrame)
	local halfW, halfD = ROOM_W / 2, ROOM_D / 2
	local floor = build(m, o, {
		name = "Floor",
		size = Vector3.new(ROOM_W, 1, ROOM_D),
		cframe = at(0, -0.5, 0),
		color = COLOR.floor,
		material = Enum.Material.WoodPlanks,
		reflectance = 0.1,
	})
	floor.CanCollide = true
	-- Bandeau de parquet plus clair au centre (tapis clin d'œil).
	build(m, o, {
		size = Vector3.new(10, 0.04, 6),
		cframe = at(0, 0.02, 2),
		color = COLOR.floorLight,
		material = Enum.Material.WoodPlanks,
		reflectance = 0.15,
	})
	build(m, o, {
		name = "Ceiling",
		size = Vector3.new(ROOM_W, 1, ROOM_D),
		cframe = at(0, ROOM_H + 0.5, 0),
		color = COLOR.ceiling,
	})

	-- Murs latéraux en panneaux bois + moulures or.
	for _, side in { -1, 1 } do
		local x = side * (halfW + 0.5)
		build(m, o, {
			size = Vector3.new(1, ROOM_H, ROOM_D),
			cframe = at(x, ROOM_H / 2, 0),
			color = COLOR.wall,
			material = Enum.Material.Wood,
		})
		build(m, o, {
			size = Vector3.new(0.2, 3, ROOM_D),
			cframe = at(side * (halfW - 0.1), 1.5, 0),
			color = COLOR.panel,
			material = Enum.Material.Wood,
		})
		-- Moulures verticales (panneaux) et filet horizontal doré.
		for i = -2, 2 do
			build(m, o, {
				size = Vector3.new(0.12, ROOM_H - 1, 0.35),
				cframe = at(side * (halfW - 0.08), ROOM_H / 2, i * 4),
				color = COLOR.moulding,
				material = Enum.Material.Metal,
			})
		end
		build(m, o, {
			size = Vector3.new(0.14, 0.25, ROOM_D - 0.4),
			cframe = at(side * (halfW - 0.08), 3.1, 0),
			color = COLOR.moulding,
			material = Enum.Material.Metal,
		})
	end
	-- Mur côté caméra.
	build(m, o, {
		size = Vector3.new(ROOM_W, ROOM_H, 1),
		cframe = at(0, ROOM_H / 2, -(halfD + 0.5)),
		color = COLOR.wall,
		material = Enum.Material.Wood,
	})

	-- Mur de la baie vitrée (derrière le coach).
	local wallZ = halfD + 0.5
	build(m, o, {
		size = Vector3.new(ROOM_W, WINDOW_Y0, 1),
		cframe = at(0, WINDOW_Y0 / 2, wallZ),
		color = COLOR.panel,
		material = Enum.Material.Wood,
	})
	build(m, o, {
		size = Vector3.new(ROOM_W, ROOM_H - WINDOW_Y1, 1),
		cframe = at(0, (ROOM_H + WINDOW_Y1) / 2, wallZ),
		color = COLOR.wall,
		material = Enum.Material.Wood,
	})
	local sideWidth = halfW - WINDOW_X
	for _, side in { -1, 1 } do
		build(m, o, {
			size = Vector3.new(sideWidth, WINDOW_Y1 - WINDOW_Y0, 1),
			cframe = at(side * (WINDOW_X + sideWidth / 2), (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ),
			color = COLOR.wall,
			material = Enum.Material.Wood,
		})
	end
	build(m, o, {
		name = "Glass",
		size = Vector3.new(WINDOW_X * 2, WINDOW_Y1 - WINDOW_Y0, 0.1),
		cframe = at(0, (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ),
		color = COLOR.glass,
		material = Enum.Material.Glass,
		transparency = 0.9,
	})
	-- Montants dorés de la baie.
	for _, x in { -WINDOW_X, -WINDOW_X / 3, WINDOW_X / 3, WINDOW_X } do
		build(m, o, {
			size = Vector3.new(0.35, WINDOW_Y1 - WINDOW_Y0, 0.5),
			cframe = at(x, (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ - 0.4),
			color = COLOR.moulding,
			material = Enum.Material.Metal,
		})
	end
	for _, y in { WINDOW_Y0, WINDOW_Y1 } do
		build(m, o, {
			size = Vector3.new(WINDOW_X * 2 + 0.4, 0.35, 0.6),
			cframe = at(0, y, wallZ - 0.4),
			color = COLOR.moulding,
			material = Enum.Material.Metal,
		})
	end

	-- Plafond : deux rails de spots chauds.
	for _, z in { -3, 5 } do
		local rail = build(m, o, {
			size = Vector3.new(12, 0.18, 0.5),
			cframe = at(0, ROOM_H - 0.2, z),
			color = COLOR.metal,
			material = Enum.Material.Metal,
		})
		for x = -5, 5, 2.5 do
			local spot = build(m, o, {
				size = Vector3.new(0.5, 0.5, 0.5),
				cframe = at(x, ROOM_H - 0.5, z),
				color = COLOR.lampWarm,
				shape = Enum.PartType.Cylinder,
			})
			pointLight(spot, COLOR.lampWarm, 16, 0.8)
		end
		pointLight(rail, COLOR.lampWarm, 18, 0.4)
	end
end

-- ─── Mobilier ──────────────────────────────────────────────────────────────

local function buildFurniture(m: Model, o: CFrame): (Seat, TextLabel, Frame)
	-- Bureau sombre à liseré doré.
	build(m, o, {
		name = "DeskTop",
		size = Vector3.new(10, 0.4, 4),
		cframe = at(0, 3.2, 0),
		color = COLOR.deskTop,
		material = Enum.Material.Wood,
	})
	build(m, o, {
		name = "DeskTrim",
		size = Vector3.new(10.2, 0.12, 4.2),
		cframe = at(0, 3.44, 0),
		color = COLOR.moulding,
		material = Enum.Material.Metal,
	})
	build(m, o, {
		name = "DeskFront",
		size = Vector3.new(9.6, 3, 0.3),
		cframe = at(0, 1.5, -1.7),
		color = COLOR.desk,
		material = Enum.Material.Wood,
	})
	for _, x in { -4.6, 4.6 } do
		build(m, o, {
			size = Vector3.new(0.4, 3, 3.6),
			cframe = at(x, 1.5, 0),
			color = COLOR.desk,
			material = Enum.Material.Wood,
		})
	end

	-- Plaque nominative Arène : bandeau nuit, bloc couleur de l'école à gauche, nom en 900 italique.
	local plate = build(m, o, {
		name = "Nameplate",
		size = Vector3.new(3.8, 0.7, 0.1),
		cframe = at(0, 2.62, -1.9),
		color = WorldStyle.Color.night,
		material = Enum.Material.SmoothPlastic,
	})
	local nameplate, accent = arenaNameplate(plate, Enum.NormalId.Front, nil)

	-- Écran (SurfaceGui + lumière bleutée sur le visage du coach).
	local monitorCFrame = CFrame.lookAt(Vector3.new(-2.8, 4.9, 0.4), Vector3.new(-7, 4.9, -6))
	build(m, o, {
		size = Vector3.new(3.4, 2.1, 0.25),
		cframe = monitorCFrame,
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})
	local screen = build(m, o, {
		name = "Screen",
		size = Vector3.new(3.1, 1.8, 0.05),
		cframe = monitorCFrame * at(0, 0, -0.15),
		color = COLOR.screen,
	})
	-- Écran sans texte (demande du créateur, 2026-11-30).
	local screenLight = Instance.new("SurfaceLight")
	screenLight.Face = Enum.NormalId.Front
	screenLight.Range = 9
	screenLight.Brightness = 0.6
	screenLight.Color = Color3.fromRGB(120, 160, 255)
	screenLight.Angle = 90
	screenLight.Parent = screen
	build(m, o, {
		size = Vector3.new(0.3, 1.2, 0.3),
		cframe = at(-2.8, 3.9, 0.6),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})

	-- Lampe de bureau chaude.
	local lampHead = build(m, o, {
		size = Vector3.new(0.9, 0.5, 0.9),
		cframe = at(4, 5, 0.6),
		color = COLOR.ink,
		material = Enum.Material.Metal,
	})
	build(m, o, {
		size = Vector3.new(0.15, 1.6, 0.15),
		cframe = at(4, 4.2, 0.6),
		color = COLOR.ink,
		material = Enum.Material.Metal,
	})
	local deskLight = Instance.new("PointLight")
	deskLight.Color = COLOR.lampWarm
	deskLight.Range = 10
	deskLight.Brightness = 2
	deskLight.Shadows = false
	deskLight.Parent = lampHead

	-- Fauteuil du coach.
	local seat = Instance.new("Seat")
	seat.Name = "CoachSeat"
	seat.Anchored = true
	seat.CanCollide = false
	seat.Size = Vector3.new(2.6, 0.5, 2.6)
	seat.CFrame = o * CFrame.lookAt(Vector3.new(0, 1.9, 3.4), Vector3.new(0, 1.9, -10))
	seat.Color = COLOR.leather
	seat.Material = Enum.Material.Fabric
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = m
	build(m, o, {
		size = Vector3.new(2.8, 3.6, 0.5),
		cframe = at(0, 3.8, 4.8) * CFrame.Angles(math.rad(-8), 0, 0),
		color = COLOR.leather,
		material = Enum.Material.Fabric,
	})

	return seat, nameplate, accent
end

-- Table tactique holographique (pions animés côté client : « TacticPawn* »).
local function buildTacticsTable(m: Model, o: CFrame)
	local base = Vector3.new(-9, 0, 1.5)
	build(m, o, {
		size = Vector3.new(0.5, 3, 0.5),
		cframe = at(base.X, 1.5, base.Z),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})
	build(m, o, {
		size = Vector3.new(6, 0.4, 7),
		cframe = at(base.X, 3.1, base.Z),
		color = COLOR.deskTop,
		material = Enum.Material.SmoothPlastic,
	})
	-- Terrain en lignes neon dorées.
	build(m, o, {
		name = "TacticOutline",
		size = Vector3.new(4.6, 0.05, 0.08),
		cframe = at(base.X, 3.31, base.Z - 2.6),
		color = COLOR.moulding,
		material = Enum.Material.Neon,
	})
	build(m, o, {
		name = "TacticOutline2",
		size = Vector3.new(4.6, 0.05, 0.08),
		cframe = at(base.X, 3.31, base.Z + 2.6),
		color = COLOR.moulding,
		material = Enum.Material.Neon,
	})
	build(m, o, {
		name = "TacticCenter",
		size = Vector3.new(0.08, 0.05, 5.2),
		cframe = at(base.X, 3.31, base.Z),
		color = COLOR.moulding,
		material = Enum.Material.Neon,
	})
	-- Pions retirés (ART-004 : « blocs posés comme pions ») ; OfficeView tolère leur absence.
	local glow = build(m, o, {
		name = "TacticLight",
		size = Vector3.new(0.1, 0.1, 0.1),
		cframe = at(base.X, 3.5, base.Z),
		color = COLOR.moulding,
		transparency = 1,
	})
	pointLight(glow, COLOR.moulding, 12, 0.8)
end

-- Vitrine à trophées éclairée par le bas (mur droit).
local function buildTrophies(m: Model, o: CFrame)
	local x, z = 12.4, 2
	build(m, o, {
		size = Vector3.new(1.2, 8, 8),
		cframe = at(x, 6, z),
		color = COLOR.desk,
		material = Enum.Material.Wood,
	})
	for tier = 0, 2 do
		local y = 4 + tier * 2.2
		build(m, o, {
			size = Vector3.new(1.4, 0.12, 8),
			cframe = at(x, y, z),
			color = COLOR.glass,
			material = Enum.Material.Glass,
			transparency = 0.5,
		})
		for i = -1, 1 do
			build(m, o, {
				size = Vector3.new(0.7, 1.1, 0.7),
				cframe = at(x - 0.1, y + 0.6, z + i * 2.2) * CFrame.Angles(0, 0, math.rad(90)),
				color = COLOR.brass,
				material = Enum.Material.Metal,
				shape = Enum.PartType.Cylinder,
			})
			build(m, o, {
				size = Vector3.new(0.9, 0.5, 0.9),
				cframe = at(x - 0.1, y + 1.3, z + i * 2.2),
				color = COLOR.brass,
				material = Enum.Material.Metal,
				shape = Enum.PartType.Ball,
			})
		end
	end
	local led = build(m, o, {
		name = "TrophyLED",
		size = Vector3.new(0.4, 0.1, 7),
		cframe = at(x - 0.6, 4.1, z),
		color = COLOR.lampWarm,
		material = Enum.Material.Neon,
		transparency = 0.2,
	})
	pointLight(led, COLOR.lampWarm, 12, 1.2)
end

-- Fanion et écusson du club (mur gauche / mur du fond), éclairés.
local function buildClubMarks(m: Model, o: CFrame): (BasePart, TextLabel)
	local pennant = build(m, o, {
		name = "Pennant",
		size = Vector3.new(0.1, 2.4, 5),
		cframe = at(-12.85, 10.4, -5),
		color = COLOR.turfBlue,
		material = Enum.Material.Fabric,
	})
	local clubLabel = surfaceText(
		pennant,
		Enum.NormalId.Right,
		"UNDERDOG FC",
		WorldStyle.Font.title,
		WorldStyle.Color.white
	)

	-- Écusson encadré, au mur droit près de la caméra.
	local crest = build(m, o, {
		name = "Crest",
		size = Vector3.new(0.12, 2.6, 2.2),
		cframe = at(12.85, 8.4, -6),
		color = COLOR.turfBlue,
		material = Enum.Material.SmoothPlastic,
	})
	surfaceText(crest, Enum.NormalId.Left, "◆", WorldStyle.Font.title, WorldStyle.Color.white)
	local spot = build(m, o, {
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = at(12.6, 11.5, -6),
		color = COLOR.lampWarm,
		transparency = 1,
	})
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 40
	light.Range = 12
	light.Brightness = 1.5
	light.Color = COLOR.lampWarm
	light.Parent = spot

	return pennant, clubLabel
end

-- ─── Stade vu par la baie (nuit, projecteurs allumés) ──────────────────────

local GROUND_Y = 0
local PITCH_Z = 78
local PITCH_L, PITCH_W = 105, 68

local function buildStadium(m: Model, o: CFrame)
	build(m, o, {
		name = "Ground",
		size = Vector3.new(420, 1, 340),
		cframe = at(0, GROUND_Y - 0.5, PITCH_Z),
		color = COLOR.concrete,
		material = Enum.Material.Concrete,
	})
	local stripes = 10
	for i = 0, stripes - 1 do
		local width = PITCH_L / stripes
		build(m, o, {
			size = Vector3.new(width, 0.2, PITCH_W),
			cframe = at(-PITCH_L / 2 + width * (i + 0.5), GROUND_Y + 0.1, PITCH_Z),
			color = if i % 2 == 0 then COLOR.grass else COLOR.grassLight,
			material = Enum.Material.Grass,
		})
	end
	-- Halo chaud au-dessus de la pelouse : la baie doit montrer un stade vivant, pas du noir.
	for _, x in { -36, 0, 36 } do
		local glow = build(m, o, {
			size = Vector3.new(0.2, 0.2, 0.2),
			cframe = at(x, GROUND_Y + 18, PITCH_Z),
			color = COLOR.lampStadium,
			transparency = 1,
		})
		pointLight(glow, COLOR.lampStadium, 60, 2.5)
	end
	for _, z in { -PITCH_W / 2, PITCH_W / 2 } do
		build(m, o, {
			size = Vector3.new(PITCH_L, 0.25, 0.4),
			cframe = at(0, GROUND_Y + 0.15, PITCH_Z + z),
			color = COLOR.line,
		})
	end
	build(m, o, {
		size = Vector3.new(0.4, 0.25, PITCH_W),
		cframe = at(0, GROUND_Y + 0.15, PITCH_Z),
		color = COLOR.line,
	})
	-- Tribunes sombres, liserées de lumière à chaque rang.
	for tier = 0, 5 do
		build(m, o, {
			size = Vector3.new(PITCH_L + 30, 3, 5),
			cframe = at(0, GROUND_Y + 1.5 + tier * 3, PITCH_Z + PITCH_W / 2 + 8 + tier * 5),
			color = if tier % 2 == 0 then COLOR.ink else COLOR.panel,
		})
		build(m, o, {
			size = Vector3.new(PITCH_L + 30, 0.25, 0.3),
			cframe = at(0, GROUND_Y + 2.9 + tier * 3, PITCH_Z + PITCH_W / 2 + 8 + tier * 5 - 2.4),
			color = COLOR.lampStadium,
			material = Enum.Material.Neon,
			transparency = 0.35,
		})
	end
	-- Liseré lumineux au sommet de la tribune (visible depuis la loge).
	build(m, o, {
		size = Vector3.new(PITCH_L + 30, 0.4, 0.4),
		cframe = at(0, GROUND_Y + 19, PITCH_Z + PITCH_W / 2 + 8),
		color = COLOR.lampStadium,
		material = Enum.Material.Neon,
		transparency = 0.2,
	})
	-- Lueur d'horizon (ville/stade au loin) pour ne pas laisser un ciel noir dans la baie.
	build(m, o, {
		name = "SkyGlow",
		size = Vector3.new(420, 70, 1),
		cframe = at(0, GROUND_Y + 22, PITCH_Z + 170),
		color = Color3.fromRGB(255, 206, 160),
		material = Enum.Material.Neon,
		transparency = 0.7,
	})
	-- Quatre tours de projecteurs Neon.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local x, z = sx * (PITCH_L / 2 + 22), PITCH_Z + sz * (PITCH_W / 2 + 14)
			build(m, o, {
				size = Vector3.new(1.2, 42, 1.2),
				cframe = at(x, GROUND_Y + 21, z),
				color = COLOR.metal,
				material = Enum.Material.Metal,
			})
			local head = build(m, o, {
				size = Vector3.new(7, 3.5, 1),
				cframe = CFrame.lookAt(Vector3.new(x, GROUND_Y + 43, z), Vector3.new(0, GROUND_Y, PITCH_Z)),
				color = COLOR.lampStadium,
				material = Enum.Material.Neon,
			})
			local flood = Instance.new("SpotLight")
			flood.Face = Enum.NormalId.Front
			flood.Angle = 60
			flood.Range = 60
			flood.Brightness = 3
			flood.Color = COLOR.lampStadium
			flood.Parent = head
		end
	end
end

-- ─── Assemblage ────────────────────────────────────────────────────────────

OfficeBuilder.CAMERA = CFrame.lookAt(Vector3.new(0, 6.2, -10.4), Vector3.new(0, 4.6, 4))
OfficeBuilder.FIELD_OF_VIEW = 55

-- ─── Bureau 3D Arène (ART-003, modèle Blender `ServerStorage.OfficeTemplate`) ─────────────────
-- Matières, échelle et ancrage sont réglés une fois dans le modèle à l'import ; le code ne pose que ce qui dépend
-- du joueur (plaque, écran du club, néons couleur d'école), le siège, le moniteur et les lumières.

-- Pièces teintées à la couleur de l'école : aucune dans le bureau v2 (pas de néon décoratif) ; le fanion porte la couleur.
local SCHOOL_NEON: { string } = {}

type TemplateParts = {
	seat: Seat,
	pennant: BasePart,
	nameplate: TextLabel,
	nameplateAccent: Frame,
	clubLabel: TextLabel,
	schoolNeons: { BasePart },
}

local function findPart(model: Model, partName: string): BasePart?
	local found = model:FindFirstChild(partName, true)
	return if found and found:IsA("BasePart") then found else nil
end

local function buildFromTemplate(m: Model, o: CFrame): TemplateParts?
	local ServerStorage = game:GetService("ServerStorage")
	local template = ServerStorage:FindFirstChild("OfficeTemplate")
	if not (template and template:IsA("Model")) then
		return nil
	end
	local office = template:Clone()
	-- Pivot = `WorldPivot` du modèle (origine du sol, sans rotation), réglé à l'import ; pas le repère OfficeMarker_Origin,
	-- tourné par l'import FBX.
	office:PivotTo(o)
	for _, d in office:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			if string.find(d.Name, "^OfficeMarker_") then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
			end
		end
	end
	office.Name = "Decor"
	office.Parent = m

	local plate = findPart(office, "Office_Nameplate")
	local clubScreen = findPart(office, "Office_ClubScreen")
	local monitor = findPart(office, "Office_Monitor")
	local pennant = findPart(office, "Office_Pennant")
	if not (plate and clubScreen and monitor and pennant) then
		warn("[OfficeBuilder] OfficeTemplate incomplet (plaque, écran du club, moniteur ou fanion manquant)")
		office:Destroy()
		return nil
	end

	-- Les pièces importées regardent +Z (rotation de 180°) : face Back = côté caméra, Left = vers l'intérieur (+X).
	local nameplate, accent = arenaNameplate(plate, Enum.NormalId.Back, WorldStyle.Color.night)
	local clubLabel = surfaceText(
		clubScreen,
		Enum.NormalId.Left,
		"UNDERDOG FC",
		WorldStyle.Font.title,
		WorldStyle.Color.white
	)
	-- Moniteur sans texte (demande du créateur, 2026-11-30).

	local schoolNeons = {}
	for _, partName in SCHOOL_NEON do
		local neon = findPart(office, partName)
		if neon then
			table.insert(schoolNeons, neon)
		end
	end

	-- Siège du coach sur son repère (invisible : le fauteuil est dans le modèle).
	local seatMarker = findPart(office, "OfficeMarker_Seat")
	local seatPos = if seatMarker then seatMarker.Position else o:PointToWorldSpace(Vector3.new(0, 1.9, 3.4))
	local seat = Instance.new("Seat")
	seat.Name = "CoachSeat"
	seat.Anchored = true
	seat.CanCollide = false
	seat.Transparency = 1
	seat.Size = Vector3.new(2.6, 0.5, 2.6)
	seat.CFrame = CFrame.lookAt(seatPos, seatPos + o.LookVector)
	seat.Parent = m

	-- Lumières du bureau v2 (assets/blender/PROMPT_Studio_Bureau_v2.md § 3) : uniquement de vraies sources —
	-- spots du plafond, lampe de banquier, lampadaire, vitrine, lumière du stade par la baie. Aucune lumière cyan.
	local warm = Color3.fromRGB(255, 205, 140)
	local holder = build(m, o, {
		name = "OfficeLights",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = at(0, 13.7, 0),
		color = WorldStyle.Color.white,
		transparency = 1,
	})
	holder.CanCollide = false
	holder.CanQuery = false
	for _, x in { -9.75, -3.25, 3.25, 9.75 } do
		for _, z in { -8.25, -2.75, 2.75, 8.25 } do
			local attachment = Instance.new("Attachment")
			attachment.Name = "CeilingSpot"
			attachment.WorldCFrame = o * CFrame.new(x, 13.7, z) * CFrame.Angles(-math.pi / 2, 0, 0) -- vers le bas
			attachment.Parent = holder
			local spot = Instance.new("SpotLight")
			spot.Face = Enum.NormalId.Front
			spot.Color = Color3.fromRGB(255, 220, 180)
			local central = math.abs(x) < 4 and math.abs(z) < 4
			-- Spots centraux plus forts : le plateau en noyer reste brun (retour de Claude Desktop).
			spot.Brightness = if central then 2 else 1.2
			spot.Range = if central then 18 else 16
			spot.Angle = 100
			spot.Shadows = central -- ombres sur les 4 spots centraux seulement
			spot.Parent = attachment
		end
	end
	local function pointAt(position: Vector3, color: Color3, range: number, brightness: number)
		local attachment = Instance.new("Attachment")
		attachment.WorldPosition = o:PointToWorldSpace(position)
		attachment.Parent = holder
		local light = Instance.new("PointLight")
		light.Color = color
		light.Range = range
		light.Brightness = brightness
		light.Shadows = false
		light.Parent = attachment
	end
	pointAt(Vector3.new(3.9, 4.8, 0.9), warm, 8, 1.5) -- lampe de banquier
	pointAt(Vector3.new(6.8, 7.0, 7.4), warm, 12, 1.2) -- lampadaire
	local led = findPart(office, "Office_TrophyLED_Neon")
	if led then
		local glow = Instance.new("SurfaceLight")
		glow.Face = Enum.NormalId.Bottom -- la bande est en haut de la vitrine : éclaire les trophées vers le bas
		glow.Range = 8
		glow.Brightness = 1.2
		glow.Color = Color3.fromRGB(255, 225, 180)
		glow.Parent = led
	end
	-- Le bureau est dans le collège (ART-005 § 5) : la baie montre la vraie carte des Tilleuls, en plein jour.
	-- Plus de vue peinte du stade ni de lumière de crépuscule.
	local stadiumView = findPart(office, "Office_StadiumView")
	if stadiumView then
		stadiumView:Destroy()
	end

	return {
		seat = seat,
		pennant = pennant,
		nameplate = nameplate,
		nameplateAccent = accent,
		clubLabel = clubLabel,
		schoolNeons = schoolNeons,
	}
end

function OfficeBuilder.build(origin: CFrame, name: string): Office
	local model = Instance.new("Model")
	model.Name = name
	local office: Office
	local fromTemplate = buildFromTemplate(model, origin)
	if fromTemplate then
		office = {
			model = model,
			seat = fromTemplate.seat,
			pennant = fromTemplate.pennant,
			nameplate = fromTemplate.nameplate,
			nameplateAccent = fromTemplate.nameplateAccent,
			clubLabel = fromTemplate.clubLabel,
			schoolNeons = fromTemplate.schoolNeons,
		}
	else
		-- Repli : ancien décor construit par code (le spawn ne doit jamais casser).
		warn("[OfficeBuilder] ServerStorage.OfficeTemplate absent : décor de repli")
		buildRoom(model, origin)
		local seat, nameplate, nameplateAccent = buildFurniture(model, origin)
		local pennant, clubLabel = buildClubMarks(model, origin)
		buildTacticsTable(model, origin)
		buildTrophies(model, origin)
		office = {
			model = model,
			seat = seat,
			pennant = pennant,
			nameplate = nameplate,
			nameplateAccent = nameplateAccent,
			clubLabel = clubLabel,
			schoolNeons = {},
		}
		-- Maquette de stade codée : seulement en repli (le bureau v2 montre une vue peinte sur Office_StadiumView ;
		-- PERF-001 clos).
		buildStadium(model, origin)
	end
	model:SetAttribute("CameraCFrame", origin * OfficeBuilder.CAMERA)
	model:SetAttribute("FieldOfView", OfficeBuilder.FIELD_OF_VIEW)
	return office
end

return OfficeBuilder
