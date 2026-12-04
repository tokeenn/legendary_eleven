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
	lighting: string?, -- attribut « MatchZone » (ZoneLighting) pendant le match
	-- Objets posés sur la pelouse (ateliers d'entraînement…), masqués localement pendant le match (chemins depuis
	-- Workspace).
	hide: { string }?,
}

local MatchVenues = {}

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
} :: { [string]: Venue }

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
