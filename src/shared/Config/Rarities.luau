--!strict
-- Raretés (joueurs, écoles, noms de famille, équipements).
-- Les taux sont affichés en jeu (obligation Roblox pour les objets aléatoires payants).
-- Les taux par pack de recrutement sont dans Config/RecruitPacks ; « standardRate » reste le dossier de base.

export type Rarity = "Common" | "Rare" | "Epic" | "Legendary" | "Mythic" | "Secret"

export type RarityInfo = {
	displayName: string,
	color: Color3,
	-- Taux (%) du dossier de recrutement standard ; 0 = non disponible par tirage standard.
	standardRate: number,
	-- Multiplicateur de croissance des stats par niveau.
	growth: number,
	-- Ancien plafond de points d'entraînement (retiré par GD-001 : les stats ne viennent plus que du niveau).
	trainingCap: number,
	-- Niveau maximum d'un joueur de cette rareté (docs/design/PROGRESSION.md § 1.1).
	maxLevel: number,
}

local Rarities = {}

Rarities.ORDER = { "Common", "Rare", "Epic", "Legendary", "Mythic", "Secret" } :: { Rarity }

Rarities.INFO = {
	Common = {
		displayName = "Commun",
		color = Color3.fromHex("6B6B6B"), -- encres de tampon (docs/design/ART_DIRECTION.md)
		standardRate = 70,
		growth = 1.0,
		trainingCap = 40,
		maxLevel = 30,
	},
	Rare = {
		displayName = "Rare",
		color = Color3.fromHex("1F5FBF"),
		standardRate = 22,
		growth = 1.12,
		trainingCap = 60,
		maxLevel = 40,
	},
	Epic = {
		displayName = "Épique",
		color = Color3.fromHex("6A3FA0"),
		standardRate = 6.5,
		growth = 1.25,
		trainingCap = 80,
		maxLevel = 55,
	},
	Legendary = {
		displayName = "Légendaire",
		color = Color3.fromHex("C98A00"),
		standardRate = 1.5,
		growth = 1.4,
		trainingCap = 100,
		maxLevel = 70,
	},
	Mythic = {
		displayName = "Mythique",
		color = Color3.fromHex("C8312B"),
		standardRate = 0, -- obtenu uniquement par événements / recrutement ciblé
		growth = 1.6,
		trainingCap = 130,
		maxLevel = 85,
	},
	-- 6e rareté : uniquement dans le pack du Tournoi (Config/RecruitPacks). Or sur noir.
	Secret = {
		displayName = "Secret",
		color = Color3.fromHex("FFC72C"),
		standardRate = 0,
		growth = 1.8,
		trainingCap = 160,
		maxLevel = 99,
	},
} :: { [Rarity]: RarityInfo }

-- Tire une rareté dans le dossier standard. À appeler uniquement côté serveur.
function Rarities.rollStandard(rng: Random): Rarity
	local roll = rng:NextNumber(0, 100)
	local cumulative = 0
	for _, rarity in Rarities.ORDER do
		cumulative += Rarities.INFO[rarity].standardRate
		if roll < cumulative then
			return rarity
		end
	end
	return "Common"
end

return Rarities
