--!strict
-- FIELD-001 : adversaires 4v4 à défier sur chaque terrain (sauf le lobby). On parle au capitaine posé au bord de la
-- pelouse ; le match 4v4 se joue sur place (Config/MatchVenues). La difficulté monte de terrain en terrain.
-- `position` = pied du capitaine (au sol), `facing` = direction du regard. Le serveur revalide la distance.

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

local NORTH, EAST = Vector3.new(0, 0, 1), Vector3.new(1, 0, 0)

FieldOpponents.LIST = {
	-- Collège des Tilleuls : bord sud de la pelouse.
	op(
		"til_1",
		"College",
		"Théo Pavillon",
		"Club du Préau",
		3,
		0.8,
		"7FB3D5",
		"1B2A41",
		Vector3.new(-60, 54.1, 712),
		NORTH
	),
	op(
		"til_2",
		"College",
		"Inès Carillon",
		"Les Cartables",
		5,
		0.88,
		"F4D03F",
		"2C3E50",
		Vector3.new(0, 54.1, 712),
		NORTH
	),
	op(
		"til_3",
		"College",
		"Malo Grillage",
		"Équipe du Gymnase",
		7,
		0.95,
		"E67E22",
		"1C1C1C",
		Vector3.new(60, 54.1, 712),
		NORTH
	),
	-- Académie d'élite : bord ouest (pelouse dans l'axe nord-sud).
	op(
		"aca_1",
		"Academy",
		"Sora Vitrail",
		"Section Cristal",
		9,
		0.95,
		"A9CCE3",
		"17202A",
		Vector3.new(-140, 300.3, -4800),
		EAST
	),
	op(
		"aca_2",
		"Academy",
		"Nils Prisme",
		"Promo Néon",
		11,
		1.0,
		"8E44AD",
		"0B0B1A",
		Vector3.new(-140, 300.3, -4735),
		EAST
	),
	op(
		"aca_3",
		"Academy",
		"Elya Faisceau",
		"Classe Supérieure",
		13,
		1.05,
		"1ABC9C",
		"0E2A2A",
		Vector3.new(-140, 300.3, -4670),
		EAST
	),
	-- Grand Stade national : bord sud.
	op(
		"sta_1",
		"Stadium",
		"Yanis Tribune",
		"Les Ultras",
		15,
		1.05,
		"C0392B",
		"1A1A1A",
		Vector3.new(11940, 300.1, -135),
		NORTH
	),
	op(
		"sta_2",
		"Stadium",
		"Lou Projecteur",
		"Lumière Nord",
		18,
		1.1,
		"F5F5F5",
		"1F3A93",
		Vector3.new(12000, 300.1, -135),
		NORTH
	),
	op(
		"sta_3",
		"Stadium",
		"Rémi Trophée",
		"Coupe d'Argent",
		21,
		1.15,
		"BDC3C7",
		"2E2E2E",
		Vector3.new(12060, 300.1, -135),
		NORTH
	),
	-- Stade Invasion Nova : bord sud.
	op(
		"nov_1",
		"Nova",
		"Kael Orbite",
		"Satellites",
		24,
		1.15,
		"5DADE2",
		"0A0F2C",
		Vector3.new(19940, 300, -135),
		NORTH
	),
	op(
		"nov_2",
		"Nova",
		"Vega Comète",
		"Pluie d'Étoiles",
		27,
		1.2,
		"F1C40F",
		"141414",
		Vector3.new(20000, 300, -135),
		NORTH
	),
	op(
		"nov_3",
		"Nova",
		"Zéphyr Nova",
		"Supernova",
		30,
		1.25,
		"E74C3C",
		"0D0D0D",
		Vector3.new(20060, 300, -135),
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
