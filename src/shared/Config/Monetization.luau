--!strict
-- Gamepasses et produits Robux. Les ids sont à remplir après création sur le Creator Hub (0 = non créé).
-- Prix alignés sur les jeux de simulateur/collection les plus rentables.

export type Gamepass = {
	key: string,
	id: number,
	displayName: string,
	description: string,
	price: number, -- Robux
}

export type Product = {
	key: string,
	id: number,
	displayName: string,
	description: string,
	price: number, -- Robux
	paidRandom: boolean, -- tirage aléatoire payant → désactivé si ArePaidRandomItemsRestricted
}

local Monetization = {}

Monetization.GAMEPASSES = {
	{
		key = "xp2",
		id = 0,
		displayName = "XP ×2",
		description = "Double l'XP des entraînements et des matchs, pour toujours.",
		price = 399,
	},
	{
		key = "express_training",
		id = 0,
		displayName = "Entraînement Express",
		description = "Entraînements 50 % plus courts.",
		price = 299,
	},
	{
		key = "training_slots",
		id = 0,
		displayName = "+2 Créneaux d'entraînement",
		description = "Entraîne 2 joueurs de plus en même temps.",
		price = 249,
	},
	{
		key = "prestige2",
		id = 0,
		displayName = "Prestige ×2",
		description = "Double le Prestige gagné.",
		price = 349,
	},
	{
		key = "vip",
		id = 0,
		displayName = "VIP",
		description = "Notoriété +10 %, +1 créneau d'entraînement, +1 objet par match, 3 tirages gratuits par jour.",
		price = 499,
	},
	{
		key = "roster_space",
		id = 0,
		displayName = "+100 Places d'effectif",
		description = "Passe l'effectif de 100 à 200 joueurs.",
		price = 149,
	},
	{
		key = "scout_luck",
		id = 0,
		displayName = "Flair du Recruteur",
		description = "Chance ×1,5 sur les recrues Épique et plus.",
		price = 449,
	},
} :: { Gamepass }

Monetization.PRODUCTS = {
	{
		key = "xp2_30m",
		id = 0,
		displayName = "XP ×2 (30 min)",
		description = "Cumulable avec le gamepass.",
		price = 49,
		paidRandom = false,
	},
	{
		key = "xp3_30m",
		id = 0,
		displayName = "XP ×3 (30 min)",
		description = "Cumulable avec le gamepass.",
		price = 99,
		paidRandom = false,
	},
	{
		key = "finish_training",
		id = 0,
		displayName = "Terminer un entraînement",
		description = "Termine instantanément une séance.",
		price = 19,
		paidRandom = false,
	},
	{
		key = "finish_all_training",
		id = 0,
		displayName = "Terminer tous les entraînements",
		description = "Termine toutes les séances en cours.",
		price = 59,
		paidRandom = false,
	},
	{
		key = "notoriety2_1h",
		id = 0,
		displayName = "Notoriété ×2 (1 h)",
		description = "Double la notoriété gagnée.",
		price = 79,
		paidRandom = false,
	},
	{
		key = "isotonic_pack",
		id = 0,
		displayName = "Pack 5 Boissons Isotoniques",
		description = "5 × +40 MP.",
		price = 29,
		paidRandom = false,
	},
	{
		key = "bento_pack",
		id = 0,
		displayName = "Pack 3 Bentos du Capitaine",
		description = "3 × récupération totale.",
		price = 49,
		paidRandom = false,
	},
	{
		key = "recruit_1",
		id = 0,
		displayName = "Dossier de recrutement",
		description = "1 recrue.",
		price = 39,
		paidRandom = true,
	},
	{
		key = "recruit_5",
		id = 0,
		displayName = "Dossiers de recrutement ×5",
		description = "5 recrues.",
		price = 179,
		paidRandom = true,
	},
	-- Packs Académie d'élite et Tournoi (Config/RecruitPacks) : prix à valider avec le créateur.
	{
		key = "recruit_elite_1",
		id = 0,
		displayName = "Académie d'élite ×1",
		description = "1 recrue de l'Académie d'élite.",
		price = 79,
		paidRandom = true,
	},
	{
		key = "recruit_elite_5",
		id = 0,
		displayName = "Académie d'élite ×5",
		description = "5 recrues de l'Académie d'élite.",
		price = 359,
		paidRandom = true,
	},
	{
		key = "recruit_tournoi_1",
		id = 0,
		displayName = "Tournoi national ×1",
		description = "1 recrue du pack du Tournoi.",
		price = 99,
		paidRandom = true,
	},
	{
		key = "recruit_tournoi_5",
		id = 0,
		displayName = "Tournoi national ×5",
		description = "5 recrues du pack du Tournoi.",
		price = 449,
		paidRandom = true,
	},
	{
		key = "school_spins_5",
		id = 0,
		displayName = "5 Tirages d'école",
		description = "",
		price = 49,
		paidRandom = true,
	},
	{
		key = "school_spins_25",
		id = 0,
		displayName = "25 Tirages d'école",
		description = "",
		price = 199,
		paidRandom = true,
	},
	{
		key = "surname_spins_5",
		id = 0,
		displayName = "5 Tirages de nom",
		description = "",
		price = 49,
		paidRandom = true,
	},
	{
		key = "surname_spins_25",
		id = 0,
		displayName = "25 Tirages de nom",
		description = "",
		price = 199,
		paidRandom = true,
	},
} :: { Product }

-- Durées et multiplicateurs des boosts.
Monetization.XP_PASS_MULTIPLIER = 2
Monetization.EXPRESS_TRAINING_MULTIPLIER = 0.5
Monetization.PRESTIGE_PASS_MULTIPLIER = 2
Monetization.VIP_NOTORIETY_MULTIPLIER = 1.1
Monetization.SCOUT_LUCK_MULTIPLIER = 1.5
Monetization.BASE_ROSTER_SIZE = 100

export type ActiveBoosts = { xpMultiplier: number?, notorietyMultiplier: number? } -- boosts temporaires en cours

-- Multiplicateur d'XP total : gamepass × boost temporaire (les deux se cumulent).
function Monetization.xpMultiplier(ownedPasses: { [string]: boolean }, boosts: ActiveBoosts): number
	local pass = if ownedPasses.xp2 then Monetization.XP_PASS_MULTIPLIER else 1
	return pass * (boosts.xpMultiplier or 1)
end

function Monetization.trainingTimeMultiplier(ownedPasses: { [string]: boolean }): number
	return if ownedPasses.express_training then Monetization.EXPRESS_TRAINING_MULTIPLIER else 1
end

function Monetization.notorietyMultiplier(ownedPasses: { [string]: boolean }, boosts: ActiveBoosts): number
	local vip = if ownedPasses.vip then Monetization.VIP_NOTORIETY_MULTIPLIER else 1
	return vip * (boosts.notorietyMultiplier or 1)
end

Monetization.PASS_BY_KEY = {} :: { [string]: Gamepass }
for _, pass in Monetization.GAMEPASSES do
	Monetization.PASS_BY_KEY[pass.key] = pass
end
Monetization.PRODUCT_BY_KEY = {} :: { [string]: Product }
for _, product in Monetization.PRODUCTS do
	Monetization.PRODUCT_BY_KEY[product.key] = product
end

return Monetization
