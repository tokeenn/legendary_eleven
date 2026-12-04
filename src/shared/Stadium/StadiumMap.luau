--!strict
-- Grand Stade National (carte Blender importée, Workspace.Maps.NationalStadium).
-- Conversion Blender → monde : l'importeur Roblox place (x, y, z) Blender en (−x, z, y) ; la carte est ensuite
-- mise à l'échelle (attribut « Scale ») et posée sur l'attribut « Origin » (centre du terrain).

local StadiumData = require(script.Parent.StadiumData)

local StadiumMap = {}

StadiumMap.MAP_NAME = "NationalStadium"
StadiumMap.CROWD_FOLDER = "Crowd"
StadiumMap.LIGHTS_FOLDER = "Lights"
StadiumMap.FX_FOLDER = "FX"

-- Projecteurs du toit (build_stade.py) : tous visent le terrain.
StadiumMap.FLOOD = { brightness = 6, range = 60, angle = 48, color = Color3.fromRGB(255, 245, 220) }

-- Public : couleurs dominantes et animation.
-- Textures (importées) : attributs « CrowdTexture » et « ConfettiTexture » de la carte.
StadiumMap.FAN_TEMPLATES = "StadiumFans" -- ServerStorage : les 24 modèles de supporters
StadiumMap.PANEL_HEIGHT = 1.25 -- m : supporter assis
StadiumMap.WAVE_PERIOD = 20 -- s : la ola fait le tour du stade
StadiumMap.WAVE_HEIGHT = 0.9 -- studs
StadiumMap.JUMP_HEIGHT = 0.3 -- studs

-- ART-005 : crépuscule, projecteurs comme source principale (ciel plus bas, ambiance bleutée).
-- Créateur (2026-12-02) : tout le terrain éclairé de façon égale (plus de tache au centre) → ambiance relevée et neutre.
StadiumMap.LIGHTING = {
	ClockTime = 19.6,
	Brightness = 2.6,
	Ambient = Color3.fromRGB(120, 125, 140),
	OutdoorAmbient = Color3.fromRGB(165, 168, 180),
	EnvironmentDiffuseScale = 0.6,
	EnvironmentSpecularScale = 0.6,
	ExposureCompensation = 0,
	ColorShift_Top = Color3.fromRGB(255, 226, 190),
	ColorShift_Bottom = Color3.new(0, 0, 0),
}
StadiumMap.ATMOSPHERE = {
	Density = 0.25,
	Haze = 1,
	Color = Color3.fromRGB(230, 205, 180),
	Decay = Color3.fromRGB(120, 150, 200),
	Glare = 0.3,
	Offset = 0,
}
StadiumMap.BLOOM = { Intensity = 0.5, Size = 24, Threshold = 0.95 }

-- `name` : carte à chercher (défaut NationalStadium). Invasion Nova utilise la même conversion
-- (attributs Origin / Scale posés à l'import).
function StadiumMap.find(name: string?): Model?
	local maps = workspace:FindFirstChild("Maps")
	local map = if maps then maps:FindFirstChild(name or StadiumMap.MAP_NAME) else nil
	return if map and map:IsA("Model") then map else nil
end

export type Frame = { origin: Vector3, scale: number }

function StadiumMap.frame(map: Model): Frame?
	local origin = map:GetAttribute("Origin")
	local scale = map:GetAttribute("Scale")
	if typeof(origin) ~= "Vector3" or type(scale) ~= "number" then
		return nil
	end
	return { origin = origin, scale = scale }
end

-- Position Blender (mètres) → monde.
function StadiumMap.toWorld(frame: Frame, p: Vector3): Vector3
	return frame.origin + Vector3.new(-p.X, p.Z, p.Y) * frame.scale
end

-- Direction Blender → monde (unitaire).
function StadiumMap.direction(d: Vector3): Vector3
	return Vector3.new(-d.X, d.Z, d.Y).Unit
end

-- Orientation (rad, autour de Z dans Blender) → rotation autour de Y dans le monde.
function StadiumMap.yaw(rz: number): CFrame
	return CFrame.Angles(0, -rz, 0)
end

-- Apparition sur l'esplanade sud (repère PlayerSpawn), face au stade.
function StadiumMap.spawnCFrame(): CFrame?
	local map = StadiumMap.find()
	local frame = if map then StadiumMap.frame(map) else nil
	if not frame then
		return nil
	end
	local position = StadiumMap.toWorld(frame, StadiumData.MARKERS.PlayerSpawn) + Vector3.new(0, 4, 0)
	local center = frame.origin
	return CFrame.lookAt(position, Vector3.new(center.X, position.Y, center.Z))
end

-- Bus de retour : copie du bus d'équipe garée derrière le joueur à l'arrivée (voir AcademyMap).
StadiumMap.BUS_TRAVEL_BACK = 9 -- studs

function StadiumMap.busTravelCFrame(): CFrame?
	local spawn = StadiumMap.spawnCFrame()
	if not spawn then
		return nil
	end
	return spawn * CFrame.new(0, 0, StadiumMap.BUS_TRAVEL_BACK)
end

return StadiumMap
