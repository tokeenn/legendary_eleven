--!strict
-- Construit le bureau du coach (hub) et le stade visible par la fenêtre.
-- Décor générique de club de lycée : bureau, PC, trophées, tableau tactique, fenêtre sur le stade.
-- Repère local : sol du bureau en y = 0 ; le coach est assis derrière le bureau, face à la caméra (-Z) ;
-- la fenêtre est derrière lui (+Z) et donne sur le stade, en contrebas.
-- Provisoire : pourra être remplacé par un modèle construit dans Studio (mêmes attributs).

local OfficeBuilder = {}

local hex = Color3.fromHex

-- Couleurs du décor (monde 3D, pas l'interface) : bois, crème, encre, gazon.
local COLOR = {
	floor = hex("8B5A2B"),
	wall = hex("E9DFC4"),
	wainscot = hex("5A3720"),
	ceiling = hex("D8CFB6"),
	desk = hex("6B4226"),
	deskTop = hex("4E2F1B"),
	chair = hex("2A2A2A"),
	metal = hex("3A3F47"),
	screen = hex("14213D"),
	kraft = hex("E2C27A"),
	paper = hex("F2EAD3"),
	gold = hex("C98A00"),
	board = hex("F5F5F0"),
	glass = hex("BFD9F2"),
	grass = hex("2E8B3E"),
	grassLight = hex("379A47"),
	line = hex("FFFFFF"),
	concrete = hex("9A9A94"),
	ink = hex("1B2440"),
	lamp = hex("FFF1C9"),
}

export type Office = {
	model: Model,
	seat: Seat,
	pennant: BasePart,
	nameplate: TextLabel,
	clubLabel: TextLabel,
}

type PartProps = {
	size: Vector3,
	cframe: CFrame, -- local, relatif à l'origine
	color: Color3,
	material: Enum.Material?,
	transparency: number?,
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
	p.Parent = model
	return p
end

local function at(x: number, y: number, z: number): CFrame
	return CFrame.new(x, y, z)
end

-- Texte affiché sur une face de pièce (écran, plaque, tableau).
local function surfaceText(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	font: Enum.Font,
	textColor: Color3,
	background: Color3?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.3
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if background then 0 else 1
	label.BackgroundColor3 = background or Color3.new()
	label.Font = font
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

-- ─── Pièce ─────────────────────────────────────────────────────────────────

local ROOM_W, ROOM_D, ROOM_H = 22, 20, 13 -- x ∈ [-11, 11], z ∈ [-10, 10]
local WINDOW_X, WINDOW_Y0, WINDOW_Y1 = 8.5, 2, 11

local function buildRoom(m: Model, o: CFrame)
	local halfW, halfD = ROOM_W / 2, ROOM_D / 2
	local floor = build(m, o, {
		name = "Floor",
		size = Vector3.new(ROOM_W, 1, ROOM_D),
		cframe = at(0, -0.5, 0),
		color = COLOR.floor,
		material = Enum.Material.WoodPlanks,
	})
	floor.CanCollide = true -- le personnage ne doit jamais traverser le sol (sortie du fauteuil)
	build(m, o, {
		name = "Ceiling",
		size = Vector3.new(ROOM_W, 1, ROOM_D),
		cframe = at(0, ROOM_H + 0.5, 0),
		color = COLOR.ceiling,
	})
	-- Murs latéraux et mur côté caméra
	for _, side in { -1, 1 } do
		build(m, o, {
			size = Vector3.new(1, ROOM_H, ROOM_D),
			cframe = at(side * (halfW + 0.5), ROOM_H / 2, 0),
			color = COLOR.wall,
		})
		build(m, o, {
			size = Vector3.new(0.2, 3, ROOM_D),
			cframe = at(side * (halfW - 0.1), 1.5, 0),
			color = COLOR.wainscot,
			material = Enum.Material.Wood,
		})
	end
	build(m, o, {
		size = Vector3.new(ROOM_W, ROOM_H, 1),
		cframe = at(0, ROOM_H / 2, -(halfD + 0.5)),
		color = COLOR.wall,
	})

	-- Mur de la fenêtre (derrière le coach), percé d'une grande baie
	local wallZ = halfD + 0.5
	build(m, o, {
		size = Vector3.new(ROOM_W, WINDOW_Y0, 1),
		cframe = at(0, WINDOW_Y0 / 2, wallZ),
		color = COLOR.wainscot,
		material = Enum.Material.Wood,
	})
	build(m, o, {
		size = Vector3.new(ROOM_W, ROOM_H - WINDOW_Y1, 1),
		cframe = at(0, (ROOM_H + WINDOW_Y1) / 2, wallZ),
		color = COLOR.wall,
	})
	local sideWidth = halfW - WINDOW_X
	for _, side in { -1, 1 } do
		build(m, o, {
			size = Vector3.new(sideWidth, WINDOW_Y1 - WINDOW_Y0, 1),
			cframe = at(side * (WINDOW_X + sideWidth / 2), (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ),
			color = COLOR.wall,
		})
	end
	build(m, o, {
		name = "Glass",
		size = Vector3.new(WINDOW_X * 2, WINDOW_Y1 - WINDOW_Y0, 0.1),
		cframe = at(0, (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ),
		color = COLOR.glass,
		material = Enum.Material.Glass,
		transparency = 0.85,
	})
	-- Montants et traverse de la fenêtre
	for _, x in { -WINDOW_X, -WINDOW_X / 3, WINDOW_X / 3, WINDOW_X } do
		build(m, o, {
			size = Vector3.new(0.4, WINDOW_Y1 - WINDOW_Y0, 0.5),
			cframe = at(x, (WINDOW_Y0 + WINDOW_Y1) / 2, wallZ - 0.4),
			color = COLOR.wainscot,
			material = Enum.Material.Wood,
		})
	end
	for _, y in { WINDOW_Y0, WINDOW_Y1 } do
		build(m, o, {
			size = Vector3.new(WINDOW_X * 2 + 0.4, 0.4, 0.6),
			cframe = at(0, y, wallZ - 0.4),
			color = COLOR.wainscot,
			material = Enum.Material.Wood,
		})
	end

	-- Plafonnier
	local lamp = build(m, o, {
		size = Vector3.new(4, 0.3, 1.4),
		cframe = at(0, ROOM_H - 0.15, -2),
		color = COLOR.lamp,
	})
	local light = Instance.new("PointLight")
	light.Range = 28
	light.Brightness = 1.4
	light.Color = COLOR.lamp
	light.Parent = lamp
end

-- ─── Mobilier ──────────────────────────────────────────────────────────────

local function buildFurniture(m: Model, o: CFrame): (Seat, TextLabel)
	-- Bureau
	build(m, o, {
		name = "DeskTop",
		size = Vector3.new(10, 0.4, 4),
		cframe = at(0, 3.2, 0),
		color = COLOR.deskTop,
		material = Enum.Material.Wood,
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

	-- Plaque « COACH … » sur le devant du bureau
	local plate = build(m, o, {
		name = "Nameplate",
		size = Vector3.new(3.6, 0.7, 0.1),
		cframe = at(0, 2.6, -1.9),
		color = COLOR.gold,
		material = Enum.Material.Metal,
	})
	local nameplate = surfaceText(plate, Enum.NormalId.Front, "COACH", Enum.Font.Oswald, COLOR.ink)

	-- PC : écran tourné vers la caméra en biais
	local monitorPos = Vector3.new(-2.8, 4.9, 0.4)
	local monitorCFrame = CFrame.lookAt(monitorPos, Vector3.new(-7, monitorPos.Y, -6))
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
	surfaceText(
		screen,
		Enum.NormalId.Front,
		"RECRUTEMENT\nDOSSIERS EN COURS",
		Enum.Font.SpecialElite,
		COLOR.kraft
	)
	build(m, o, {
		size = Vector3.new(0.3, 1.2, 0.3),
		cframe = at(-2.8, 3.9, 0.6),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})
	build(m, o, {
		size = Vector3.new(1.4, 0.1, 0.5),
		cframe = at(-2.2, 3.45, -0.8) * CFrame.Angles(0, math.rad(20), 0),
		color = COLOR.metal,
	})

	-- Dossiers kraft, tasse, lampe de bureau
	for i = 0, 2 do
		build(m, o, {
			size = Vector3.new(1.6, 0.12, 2.1),
			cframe = at(1.4, 3.46 + i * 0.12, -0.3) * CFrame.Angles(0, math.rad(-8 + i * 7), 0),
			color = if i == 1 then COLOR.paper else COLOR.kraft,
		})
	end
	build(m, o, {
		size = Vector3.new(0.5, 0.6, 0.5),
		cframe = at(2.9, 3.7, -0.6),
		color = COLOR.paper,
		shape = Enum.PartType.Cylinder,
	}).CFrame = o
		* at(2.9, 3.7, -0.6)
		* CFrame.Angles(0, 0, math.rad(90))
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
	local deskLight = Instance.new("SpotLight")
	deskLight.Face = Enum.NormalId.Bottom
	deskLight.Angle = 70
	deskLight.Range = 10
	deskLight.Brightness = 2
	deskLight.Color = COLOR.lamp
	deskLight.Parent = lampHead

	-- Fauteuil du coach (face à la caméra)
	local seat = Instance.new("Seat")
	seat.Name = "CoachSeat"
	seat.Anchored = true
	seat.CanCollide = false
	seat.Size = Vector3.new(2.6, 0.5, 2.6)
	seat.CFrame = o * CFrame.lookAt(Vector3.new(0, 1.9, 3.4), Vector3.new(0, 1.9, -10))
	seat.Color = COLOR.chair
	seat.Material = Enum.Material.Fabric
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.Parent = m
	build(m, o, {
		size = Vector3.new(2.8, 3.6, 0.5),
		cframe = at(0, 3.8, 4.8) * CFrame.Angles(math.rad(-8), 0, 0),
		color = COLOR.chair,
		material = Enum.Material.Fabric,
	})
	build(m, o, {
		size = Vector3.new(0.4, 1.6, 0.4),
		cframe = at(0, 0.8, 3.4),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})

	-- Étagère à trophées (mur droit)
	build(m, o, {
		size = Vector3.new(1.2, 0.3, 7),
		cframe = at(10.4, 6.5, 2),
		color = COLOR.desk,
		material = Enum.Material.Wood,
	})
	for i, height in { 1.6, 2.2, 1.3 } do
		local z = 2 + (i - 2) * 2.2
		build(m, o, {
			size = Vector3.new(0.8, height, 0.8),
			cframe = at(10.4, 6.65 + height / 2, z),
			color = COLOR.gold,
			material = Enum.Material.Metal,
		})
		build(m, o, {
			size = Vector3.new(1.2, 0.5, 1.2),
			cframe = at(10.4, 6.9 + height, z),
			color = COLOR.gold,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Ball,
		})
	end

	-- Tableau tactique (mur gauche)
	local board = build(m, o, {
		name = "TacticsBoard",
		size = Vector3.new(0.2, 4.4, 7),
		cframe = at(-10.85, 6.6, 1.5),
		color = COLOR.board,
	})
	surfaceText(
		board,
		Enum.NormalId.Right,
		"TACTIQUE DU JOUR\nO   O   O\n  X   X\nO   O",
		Enum.Font.PatrickHand,
		COLOR.ink
	)
	build(m, o, {
		size = Vector3.new(0.3, 4.8, 7.4),
		cframe = at(-10.95, 6.6, 1.5),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})

	return seat, nameplate
end

-- Fanion aux couleurs de l'école (mur gauche, côté fenêtre).
local function buildPennant(m: Model, o: CFrame): (BasePart, TextLabel)
	local pennant = build(m, o, {
		name = "Pennant",
		size = Vector3.new(0.1, 2.4, 5),
		cframe = at(-10.9, 10.4, -5),
		color = hex("1E4FA3"),
		material = Enum.Material.Fabric,
	})
	local label = surfaceText(pennant, Enum.NormalId.Right, "UNDERDOG FC", Enum.Font.Oswald, COLOR.paper)
	return pennant, label
end

-- ─── Stade (vu par la fenêtre) ─────────────────────────────────────────────

local GROUND_Y = -4
local PITCH_Z = 70
local PITCH_L, PITCH_W = 105, 68 -- longueur sur x, largeur sur z

local function buildStadium(m: Model, o: CFrame)
	build(m, o, {
		name = "Ground",
		size = Vector3.new(420, 1, 340),
		cframe = at(0, GROUND_Y - 0.5, PITCH_Z),
		color = COLOR.concrete,
		material = Enum.Material.Concrete,
	})
	-- Pelouse rayée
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
	-- Lignes : contour, ligne médiane, surfaces de réparation
	local function line(sx: number, sz: number, x: number, z: number)
		build(m, o, {
			size = Vector3.new(sx, 0.25, sz),
			cframe = at(x, GROUND_Y + 0.15, PITCH_Z + z),
			color = COLOR.line,
		})
	end
	line(PITCH_L, 0.4, 0, -PITCH_W / 2)
	line(PITCH_L, 0.4, 0, PITCH_W / 2)
	line(0.4, PITCH_W, -PITCH_L / 2, 0)
	line(0.4, PITCH_W, PITCH_L / 2, 0)
	line(0.4, PITCH_W, 0, 0)
	for _, side in { -1, 1 } do
		line(0.4, 40, side * (PITCH_L / 2 - 16.5), 0)
		line(16.5, 0.4, side * (PITCH_L / 2 - 8.25), -20)
		line(16.5, 0.4, side * (PITCH_L / 2 - 8.25), 20)
		-- But
		build(m, o, {
			size = Vector3.new(0.4, 2.6, 7.3),
			cframe = at(side * (PITCH_L / 2 + 0.2), GROUND_Y + 1.3, PITCH_Z),
			color = COLOR.line,
			transparency = 0.2,
		})
	end
	-- Rond central (anneau approché par des segments)
	for i = 0, 15 do
		local angle = i / 16 * math.pi * 2
		build(m, o, {
			size = Vector3.new(3.6, 0.25, 0.4),
			cframe = at(math.cos(angle) * 9.15, GROUND_Y + 0.15, PITCH_Z + math.sin(angle) * 9.15)
				* CFrame.Angles(0, -angle + math.pi / 2, 0),
			color = COLOR.line,
		})
	end

	-- Tribune d'en face : gradins en escalier + toit
	local standZ = PITCH_Z + PITCH_W / 2 + 8
	for tier = 0, 5 do
		build(m, o, {
			size = Vector3.new(PITCH_L + 30, 3, 5),
			cframe = at(0, GROUND_Y + 1.5 + tier * 3, standZ + tier * 5),
			color = if tier % 2 == 0 then hex("1E4FA3") else COLOR.ink,
		})
	end
	build(m, o, {
		size = Vector3.new(PITCH_L + 34, 1, 34),
		cframe = at(0, GROUND_Y + 24, standZ + 12) * CFrame.Angles(math.rad(-6), 0, 0),
		color = COLOR.metal,
		material = Enum.Material.Metal,
	})
	-- Tribunes latérales
	for _, side in { -1, 1 } do
		for tier = 0, 3 do
			build(m, o, {
				size = Vector3.new(5, 3, PITCH_W + 10),
				cframe = at(side * (PITCH_L / 2 + 10 + tier * 5), GROUND_Y + 1.5 + tier * 3, PITCH_Z),
				color = if tier % 2 == 0 then COLOR.ink else hex("1E4FA3"),
			})
		end
	end
	-- Pylônes d'éclairage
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
				color = COLOR.lamp,
			})
			local flood = Instance.new("SpotLight")
			flood.Face = Enum.NormalId.Front
			flood.Angle = 60
			flood.Range = 60
			flood.Brightness = 3
			flood.Color = COLOR.lamp
			flood.Parent = head
		end
	end
end

-- ─── Assemblage ────────────────────────────────────────────────────────────

-- Position de la caméra (repère local) : en face du coach, à hauteur des yeux.
OfficeBuilder.CAMERA = CFrame.lookAt(Vector3.new(0, 5.8, -10.2), Vector3.new(0, 4.8, 4))
OfficeBuilder.FIELD_OF_VIEW = 55

function OfficeBuilder.build(origin: CFrame, name: string): Office
	local model = Instance.new("Model")
	model.Name = name
	buildRoom(model, origin)
	local seat, nameplate = buildFurniture(model, origin)
	local pennant, clubLabel = buildPennant(model, origin)
	buildStadium(model, origin)
	model:SetAttribute("CameraCFrame", origin * OfficeBuilder.CAMERA)
	model:SetAttribute("FieldOfView", OfficeBuilder.FIELD_OF_VIEW)
	return {
		model = model,
		seat = seat,
		pennant = pennant,
		nameplate = nameplate,
		clubLabel = clubLabel,
	}
end

return OfficeBuilder
