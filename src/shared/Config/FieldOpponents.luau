--!strict
-- FIELD-001 : adversaires 4v4 à défier sur chaque terrain (sauf le lobby). On parle au capitaine posé au bord de la
-- pelouse ; le match 4v4 se joue sur place (Config/MatchVenues). Chaque terrain a sa zone de niveau (Tilleuls 1–5, Grand Stade 20–30, Nova 90–99).
-- `position` = pied du capitaine (au sol), `facing` = direction du regard. Le serveur revalide la distance.

local MatchVenues = require(script.Parent.MatchVenues)

export type Opponent = {
	id: string,
	location: string, -- attribut « Location » du joueur
	captain: string, -- nom du capitaine (étiquette)
	team: string, -- nom de l'équipe adverse
	level: number,
	strength: number, -- même échelle que QuickMatch.STRENGTH_* / StoryMatch.strength
	shirt: Color3,
	shorts: Color3,
	position: Vector3,
	facing: Vector3,
}

local FieldOpponents = {}

-- Distance max (studs) entre le coach et le capitaine pour lancer le défi.
FieldOpponents.RANGE = 16

local function op(
	id: string,
	location: string,
	captain: string,
	team: string,
	level: number,
	strength: number,
	shirt: string,
	shorts: string,
	position: Vector3,
	facing: Vector3
): Opponent
	return {
		id = id,
		location = location,
		captain = captain,
		team = team,
		level = level,
		strength = strength,
		shirt = Color3.fromHex(shirt),
		shorts = Color3.fromHex(shorts),
		position = position,
		facing = facing,
	}
end

-- Les capitaines sont posés aux repères « Captain_1..3 » (bord nord) des terrains 4v4 de Design
-- (assets/blender/courts/export/court_*.json), convertis en monde : modèles posés avec une rotation de 180° (x et z
-- du JSON inversés), origine = Court_Center (Config/MatchVenues, Court_*), CourtScale 0,92 au Collège.
-- Ils regardent l'aire de jeu (−Z du monde).
local NORTH = Vector3.new(0, 0, -1)
local CAPTAIN_X, CAPTAIN_Z = 28.57, -48.93 -- repères Captain_1..3 : x = −CAPTAIN_X, 0, +CAPTAIN_X (repère du JSON)
local function captainAt(courtId: string, number: number): Vector3
	local court = MatchVenues.LIST[courtId]
	local scale = court.halfLength / 70
	return court.center + Vector3.new(-(number - 2) * CAPTAIN_X * scale, 0, -CAPTAIN_Z * scale)
end

FieldOpponents.LIST = {
	-- Collège des Tilleuls : cour du préau (Court_College).
	op(
		"til_1",
		"College",
		"Théo Pavillon",
		"Club du Préau",
		1,
		0.78,
		"7FB3D5",
		"1B2A41",
		captainAt("Court_College", 1),
		NORTH
	),
	op(
		"til_2",
		"College",
		"Inès Carillon",
		"Les Cartables",
		3,
		0.85,
		"F4D03F",
		"2C3E50",
		captainAt("Court_College", 2) + Vector3.new(0, 0, -3), -- décalé : une structure du préau occupe x -172..-160 à z 665
		NORTH
	),
	op(
		"til_3",
		"College",
		"Malo Grillage",
		"Équipe du Gymnase",
		5,
		0.92,
		"E67E22",
		"1C1C1C",
		captainAt("Court_College", 3),
		NORTH
	),
	-- Académie d'élite : pas de 4v4 (créateur, 2026-12-07) ; on y joue la finale régionale.
	-- Grand Stade national : salle d'échauffement (Court_Stadium).
	op(
		"sta_1",
		"Stadium",
		"Yanis Tribune",
		"Les Ultras",
		20,
		1.1,
		"C0392B",
		"1A1A1A",
		captainAt("Court_Stadium", 1),
		NORTH
	),
	op(
		"sta_2",
		"Stadium",
		"Lou Projecteur",
		"Lumière Nord",
		25,
		1.17,
		"F5F5F5",
		"1F3A93",
		captainAt("Court_Stadium", 2),
		NORTH
	),
	op(
		"sta_3",
		"Stadium",
		"Rémi Trophée",
		"Coupe d'Argent",
		30,
		1.25,
		"BDC3C7",
		"2E2E2E",
		captainAt("Court_Stadium", 3),
		NORTH
	),
	-- Stade Invasion Nova : plateforme (Court_Nova).
	op(
		"nov_1",
		"Nova",
		"Kael Orbite",
		"Satellites",
		90,
		1.8,
		"5DADE2",
		"0A0F2C",
		captainAt("Court_Nova", 1),
		NORTH
	),
	op(
		"nov_2",
		"Nova",
		"Vega Comète",
		"Pluie d'Étoiles",
		95,
		1.85,
		"F1C40F",
		"141414",
		captainAt("Court_Nova", 2),
		NORTH
	),
	op(
		"nov_3",
		"Nova",
		"Zéphyr Nova",
		"Supernova",
		99,
		1.9,
		"E74C3C",
		"0D0D0D",
		captainAt("Court_Nova", 3),
		NORTH
	),
}

function FieldOpponents.get(id: unknown): Opponent?
	for _, o in FieldOpponents.LIST do
		if o.id == id then
			return o
		end
	end
	return nil
end

return FieldOpponents
