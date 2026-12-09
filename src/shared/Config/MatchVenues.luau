--!strict
-- Terrains de match 3D (un par lieu, sauf le lobby). Données relevées dans la place (pièces de lignes et buts) :
-- centre de la pelouse au sol, axe d'attaque de l'équipe à domicile, demi-longueur (jusqu'à la ligne de but) et
-- demi-largeur, en studs. Statique pour ne pas dépendre du streaming côté client.
-- Le 4v4 se joue sur une zone réduite au centre (`QUICK_SCALE`) avec des buts copiés des vrais (`goals`).

export type Venue = {
	id: string,
	location: string, -- attribut « Location » du joueur où se trouve ce terrain
	root: string, -- chemin du modèle dans Workspace (« Maps/NationalStadium »)
	center: Vector3,
	axis: Vector3, -- direction d'attaque de l'équipe à domicile (horizontale, unitaire)
	halfLength: number,
	halfWidth: number,
	-- Pièces du but défendu par chaque camp (chemins relatifs à `root`), copiées pour les mini-buts du 4v4.
	goals: { home: { string }, away: { string } }?,
	lighting: string?, -- attribut « MatchZone » (ZoneLighting) pendant le match : "Stadium", "Nova" ou l'id d'un stade de VenueLights
	-- Objets posés sur la pelouse (ateliers d'entraînement…), masqués localement pendant le match (chemins depuis
	-- Workspace).
	hide: { string }?,
	-- Stades de match seuls (pas un lieu de la carte) : point d'arrivée du coach, téléporté pour le match.
	spawn: Vector3?,
	-- Terrain 4v4 dédié (Design, assets/blender/courts) : aire jouée = halfLength × halfWidth tels quels (pas de
	-- QUICK_SCALE), mini-buts intégrés au modèle (pas de `goals`). Jamais choisi par `forLocation`.
	court: boolean?,
}

local MatchVenues = {}

-- NationalStadium : décor qui gêne le jeu, retiré pendant le match (revue visuelle 2026-12-06, noms donnés par Design) :
-- trophée holographique au rond central, tunnel des bancs qui mord presque sur la ligne de touche.
local NATIONAL_HIDE =
	{ "Maps/NationalStadium/Geometry/Tunnel_Benches", "Maps/NationalStadium/Geometry/Tunnel_Benches__Neon" }
for _, piece in { "Cup", "Beam", "Emitter", "Star", "HandleL", "HandleR", "Ring0", "Ring1", "Ring2" } do
	table.insert(NATIONAL_HIDE, "Maps/NationalStadium/Geometry/Holo_Trophy_" .. piece)
end
for index = 0, 10 do
	table.insert(NATIONAL_HIDE, ("Maps/NationalStadium/Geometry/Holo_Trophy_Orb%02d"):format(index))
end

-- 4v4 : zone de jeu = moitié de la longueur, 62 % de la largeur ; mini-buts à 80 % de la taille.
MatchVenues.QUICK_SCALE = { length = 0.5, width = 0.62, goal = 0.8 }

MatchVenues.LIST = {
	NationalStadium = {
		id = "NationalStadium",
		location = "Stadium",
		root = "Maps/NationalStadium",
		center = Vector3.new(12000, 300.1, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = { home = { "Geometry/Goal_W" }, away = { "Geometry/Goal_E" } },
		hide = NATIONAL_HIDE,
		lighting = "Stadium",
	},
	InvasionNova = {
		id = "InvasionNova",
		location = "Nova",
		root = "Maps/InvasionNova",
		center = Vector3.new(20000, 300, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = {
			home = { "Nova_NovaGoal_-1_0", "Nova_NovaGoal_-1_-1" },
			away = { "Nova_NovaGoal_0_0", "Nova_NovaGoal_0_-1" },
		},
		lighting = "Nova",
	},
	Tilleuls = {
		id = "Tilleuls",
		location = "College",
		root = "Tilleuls",
		center = Vector3.new(-12.99, 54.13, 834.77),
		axis = Vector3.new(1, 0, 0),
		halfLength = 178.8,
		halfWidth = 114.5,
		goals = { home = { "Goal_Gate" }, away = { "Goal_School" } },
		hide = {
			"Tilleuls/Tilleuls_Training_Props",
			"Tilleuls/IntroFX",
			"TrainingNPCs_Client",
			"TrainingZones_Client",
		},
	},
	EliteAcademy = {
		id = "EliteAcademy",
		location = "Academy",
		root = "Maps/EliteAcademy",
		center = Vector3.new(0, 300.25, -4735.75),
		axis = Vector3.new(0, 0, 1),
		halfLength = 195,
		halfWidth = 127,
	},
	-- Port de Port-Gris (Design, assets/blender/stade_*/ ; asset importé à l'échelle 3,571, même pelouse que le Grand Stade).
	PortGris = {
		id = "PortGris",
		location = "Match_PortGris", -- stade de match seul : jamais l'attribut « Location » d'un lieu de la carte
		root = "Maps/PortGris",
		center = Vector3.new(28000, 300.111, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = { home = { "Goal_W" }, away = { "Goal_E" } },
		lighting = "PortGris",
		spawn = Vector3.new(28000, 304, 185.9),
	},
	-- Ranch Tornado (Design, assets/blender/stade_*/ ; asset importé à l'échelle 3,571, même pelouse que le Grand Stade).
	RanchTornado = {
		id = "RanchTornado",
		location = "Match_RanchTornado", -- stade de match seul : jamais l'attribut « Location » d'un lieu de la carte
		root = "Maps/RanchTornado",
		center = Vector3.new(36000, 300.111, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = { home = { "Goal_W" }, away = { "Goal_E" } },
		lighting = "RanchTornado",
		spawn = Vector3.new(36000, 304, 185.9),
	},
	-- Ville Néon (Design, assets/blender/stade_*/ ; asset importé à l'échelle 3,571, même pelouse que le Grand Stade).
	VilleNeon = {
		id = "VilleNeon",
		location = "Match_VilleNeon", -- stade de match seul : jamais l'attribut « Location » d'un lieu de la carte
		root = "Maps/VilleNeon",
		center = Vector3.new(44000, 300.111, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = { home = { "Goal_W" }, away = { "Goal_E" } },
		lighting = "VilleNeon",
		spawn = Vector3.new(44000, 304, 185.9),
	},
	-- Brumenoire (Design, assets/blender/stade_*/ ; asset importé à l'échelle 3,571, même pelouse que le Grand Stade).
	Brumenoire = {
		id = "Brumenoire",
		location = "Match_Brumenoire", -- stade de match seul : jamais l'attribut « Location » d'un lieu de la carte
		root = "Maps/Brumenoire",
		center = Vector3.new(52000, 300.111, 0),
		axis = Vector3.new(-1, 0, 0),
		halfLength = 187.7,
		halfWidth = 121.6,
		goals = { home = { "Goal_W" }, away = { "Goal_E" } },
		lighting = "Brumenoire",
		spawn = Vector3.new(52000, 304, 185.9),
	},
} :: { [string]: Venue }

-- Terrains 4v4 (modèles posés dans Workspace.Courts, livraison LIVRAISON_COURTS.md). Repère de Design : origine =
-- Court_Center, aire de 140 × 75 studs (× CourtScale pour le Collège, 0,92). Les modèles sont posés avec une rotation
-- de 180° par rapport au JSON (préau, tribune et bancs côté +Z du monde) : l'axe domicile (+X du JSON) devient −X.
local COURT_AXIS = Vector3.new(-1, 0, 0)
local COURT_HALF_LENGTH, COURT_HALF_WIDTH = 70, 37.5
local COURTS: { Venue } = {
	{
		id = "Court_College",
		location = "Court_College",
		root = "Courts/Court_College",
		center = Vector3.new(-166, 56.3, 620), -- modèle relevé de 2 studs dans la place (le terrain Roblox est à 56)
		axis = COURT_AXIS,
		halfLength = COURT_HALF_LENGTH * 0.92,
		halfWidth = COURT_HALF_WIDTH * 0.92,
		court = true,
	},
	{
		id = "Court_Academy", -- pas de 4v4 à l'Académie pour l'instant (terrain posé, sans capitaines)
		location = "Court_Academy",
		root = "Courts/Court_Academy",
		center = Vector3.new(-142.9, 300.25, -4403.9),
		axis = COURT_AXIS,
		halfLength = COURT_HALF_LENGTH,
		halfWidth = COURT_HALF_WIDTH,
		court = true,
	},
	{
		id = "Court_Stadium",
		location = "Court_Stadium",
		root = "Courts/Court_Stadium",
		center = Vector3.new(12000, 300.2, -546.4),
		axis = COURT_AXIS,
		halfLength = COURT_HALF_LENGTH,
		halfWidth = COURT_HALF_WIDTH,
		lighting = "Stadium",
		court = true,
	},
	{
		id = "Court_Nova",
		location = "Court_Nova",
		root = "Courts/Court_Nova",
		center = Vector3.new(20000, 300.1, 382.1),
		axis = COURT_AXIS,
		halfLength = COURT_HALF_LENGTH,
		halfWidth = COURT_HALF_WIDTH,
		lighting = "Nova",
		court = true,
	},
}
for _, court in COURTS do
	MatchVenues.LIST[court.id] = court
end

-- Terrain 4v4 de chaque lieu (attribut « Location » du joueur).
MatchVenues.COURT_FOR = {
	College = "Court_College",
	Academy = "Court_Academy",
	Stadium = "Court_Stadium",
	Nova = "Court_Nova",
} :: { [string]: string }

function MatchVenues.courtForLocation(location: unknown): Venue?
	local id = if type(location) == "string" then MatchVenues.COURT_FOR[location] else nil
	return if id then MatchVenues.LIST[id] else nil
end

-- Terrain du lieu, ou nil (lobby, bureau…).
function MatchVenues.forLocation(location: unknown): Venue?
	for _, venue in MatchVenues.LIST do
		if venue.location == location then
			return venue
		end
	end
	return nil
end

return MatchVenues
