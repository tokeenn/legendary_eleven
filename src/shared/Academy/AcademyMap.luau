--!strict
-- Académie d'élite (carte Blender importée) : recalage du repère de l'export sur la carte,
-- conversion des lumières Blender en lumières Roblox, couleurs des matières lumineuses et ambiance.
-- Source : assets/blender/elite (build_elite_indoor.py, anim_entry.py) → AcademyData (généré).

local AcademyData = require(script.Parent.AcademyData)

local AcademyMap = {}

AcademyMap.MAP_NAME = "EliteAcademy" -- Workspace.Maps.EliteAcademy
AcademyMap.LIGHTS_FOLDER = "Lights"
AcademyMap.MAX_RANGE = 60 -- portée maximale d'une lumière Roblox (studs)
AcademyMap.ENERGY_PER_BRIGHTNESS = 9000 -- projecteurs : Brightness ≈ énergie Blender / 9000 (ART-005 : ×0,6 pour les flaques de lumière)
AcademyMap.MAX_BRIGHTNESS = 66
AcademyMap.SPOT_OVERSHOOT = 35 -- un projecteur porte 35 studs au-delà du premier obstacle touché
AcademyMap.POINT_HEIGHT = 30 -- lumières d'ambiance : hauteur au-dessus de la surface éclairée
AcademyMap.FLOOD_ANGLE = 40 -- projecteurs larges (rampes, lavages) au-delà de cet angle (degrés)
AcademyMap.FLOOD_WIDEN = 2 -- élargissement de leur cône (compense la portée limitée)

-- Matières lumineuses (suffixe des pièces importées) → rendu Roblox.
export type Glow = { material: Enum.Material, color: Color3, transparency: number?, reflectance: number? }
AcademyMap.GLOW_PARTS = {
	-- Blanc froid désaturé (ART-005 : plus de cyan, référence validée = elite/renders/neutral_ArrivalStart.png).
	Neon = { material = Enum.Material.Neon, color = Color3.fromRGB(185, 205, 215) },
	NeonRed = { material = Enum.Material.Neon, color = Color3.fromRGB(255, 20, 15) },
	Warm = { material = Enum.Material.Neon, color = Color3.fromRGB(255, 235, 184) },
	Glow = { material = Enum.Material.Neon, color = Color3.fromRGB(255, 209, 89) },
	Glass = { material = Enum.Material.Glass, color = Color3.fromRGB(54, 99, 149), transparency = 0.5 },
	-- Sol central de l'allée = verre sombre qui laisse voir Avenue_Reflet dessous (effet glace, ART-005).
	Floor = {
		material = Enum.Material.Glass,
		color = Color3.fromRGB(10, 13, 22),
		transparency = 0.6,
		reflectance = 0.1,
	},
} :: { [string]: Glow }

-- Faisceaux visibles (rayons) pour ces groupes de projecteurs.
AcademyMap.BEAM_PREFIXES = { "Beam_", "Cross_", "Search_", "Cit_Spire", "Cit_Fan" }

-- Ambiance « clair-obscur royal » : nuit, néons et projecteurs (couleurs neutres).
-- Ambiante plus haute que dans Blender : Roblox n'a ni rebonds de lumière ni brume volumétrique.
AcademyMap.LIGHTING = {
	ClockTime = 0,
	Brightness = 0,
	Ambient = Color3.fromRGB(84, 92, 108), -- ART-005 : clair-obscur froid (murs moins lilas), le relief vient des lumières locales
	OutdoorAmbient = Color3.fromRGB(60, 64, 76),
	EnvironmentDiffuseScale = 0.5,
	EnvironmentSpecularScale = 1,
	ExposureCompensation = 0.2,
	ColorShift_Top = Color3.new(0, 0, 0),
	ColorShift_Bottom = Color3.new(0, 0, 0),
}
AcademyMap.ATMOSPHERE = {
	Density = 0.3,
	Haze = 1.2,
	Color = Color3.fromRGB(135, 135, 140), -- brume neutre (ART-005, était bleu-gris)
	Decay = Color3.fromRGB(24, 24, 27),
	Glare = 0,
	Offset = 0,
}
AcademyMap.BLOOM = { Intensity = 0.3, Size = 30, Threshold = 0.9 } -- ART-005 : liserés proches sans éblouissement

-- ─── Recalage ───────────────────────────────────────────────────────────────

export type Calibration = { offset: Vector3, yaw: CFrame, scale: number }

function AcademyMap.find(): Model?
	local maps = workspace:FindFirstChild("Maps")
	local map = if maps then maps:FindFirstChild(AcademyMap.MAP_NAME) else nil
	return if map and map:IsA("Model") then map else nil
end

local function marker(map: Instance, name: string): BasePart?
	local found = map:FindFirstChild(name, true)
	return if found and found:IsA("BasePart") then found else nil
end

-- Repère de l'export (mètres) → monde, à partir de deux repères de la carte importée.
function AcademyMap.calibrate(map: Instance): Calibration?
	local a, b = marker(map, "ArrivalStart"), marker(map, "PitchView")
	local qa, qb = AcademyData.MARKERS.ArrivalStart, AcademyData.MARKERS.PitchView
	if not a or not b or not qa or not qb then
		return nil
	end
	local dq, dr = qb - qa, b.Position - a.Position
	if dq.Magnitude < 1e-3 or dr.Magnitude < 1e-3 then
		return nil
	end
	local scale = dr.Magnitude / dq.Magnitude
	local yaw = CFrame.Angles(0, math.atan2(dr.X, dr.Z) - math.atan2(dq.X, dq.Z), 0)
	return { offset = a.Position - yaw:VectorToWorldSpace(qa * scale), yaw = yaw, scale = scale }
end

function AcademyMap.point(cal: Calibration, p: Vector3): Vector3
	return cal.offset + cal.yaw:VectorToWorldSpace(p * cal.scale)
end

function AcademyMap.direction(cal: Calibration, d: Vector3): Vector3
	return cal.yaw:VectorToWorldSpace(d).Unit
end

-- Caméra d'un échantillon de l'intro (et son champ de vision).
function AcademyMap.camera(cal: Calibration, row: { number }): (CFrame, number)
	local rotation =
		CFrame.new(0, 0, 0, row[4], row[5], row[6], row[7], row[8], row[9], row[10], row[11], row[12])
	local position = AcademyMap.point(cal, Vector3.new(row[1], row[2], row[3]))
	return CFrame.new(position) * (cal.yaw * rotation), row[13]
end

-- Point d'apparition du joueur dans l'Académie (repère PlayerSpawn), face à la halle.
function AcademyMap.spawnCFrame(): CFrame?
	local map = AcademyMap.find()
	local cal = if map then AcademyMap.calibrate(map) else nil
	local spawn = AcademyData.MARKERS.PlayerSpawn
	if not cal or not spawn then
		return nil
	end
	local position = AcademyMap.point(cal, spawn) + Vector3.new(0, 4, 0)
	local forward = AcademyMap.direction(cal, Vector3.new(0, 0, -1)) -- vers la halle (−Z de l'export)
	return CFrame.lookAt(position, position + forward)
end

-- Bus de retour : une copie du bus d'équipe est garée derrière le joueur à l'arrivée.
-- Le repère de montée est posé à `BUS_TRAVEL_BACK` studs derrière l'apparition : hors de la zone au
-- débarquement, il faut faire quelques pas vers le bus pour rouvrir le menu.
AcademyMap.BUS_TRAVEL_BACK = 9 -- studs

function AcademyMap.busTravelCFrame(): CFrame?
	local spawn = AcademyMap.spawnCFrame()
	if not spawn then
		return nil
	end
	return spawn * CFrame.new(0, 0, AcademyMap.BUS_TRAVEL_BACK)
end

-- Projecteur Blender → luminosité Roblox.
function AcademyMap.brightness(light: AcademyData.Light): number
	if light.kind == "Point" then
		return math.clamp(light.energy / 250, 0.2, 3)
	elseif light.kind == "Area" then
		return 1.5
	end
	return math.clamp(light.energy / AcademyMap.ENERGY_PER_BRIGHTNESS, 0.2, AcademyMap.MAX_BRIGHTNESS)
end

function AcademyMap.hasBeam(name: string): boolean
	for _, prefix in AcademyMap.BEAM_PREFIXES do
		if string.sub(name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Allumage « clac » (anim_entry.py) : 0 → pic en 0,12 s, 85 % à 0,37 s, 100 % à 0,58 s.
function AcademyMap.envelope(sinceOn: number, peak: number): number
	if sinceOn < 0 then
		return 0
	elseif sinceOn < 0.12 then
		return peak * sinceOn / 0.12
	elseif sinceOn < 0.37 then
		return peak + (0.85 - peak) * (sinceOn - 0.12) / 0.25
	elseif sinceOn < 0.58 then
		return 0.85 + 0.15 * (sinceOn - 0.37) / 0.21
	end
	return 1
end

return AcademyMap
