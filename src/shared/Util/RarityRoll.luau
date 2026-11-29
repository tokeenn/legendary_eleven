--!strict
-- Tirage pondéré par rareté, avec système de pitié (garantie après N tirages).
-- À utiliser uniquement côté serveur : le client ne tire jamais lui-même.

local Rarities = require(script.Parent.Parent.Config.Rarities)

type Rarity = Rarities.Rarity

export type RateTable = { [Rarity]: number } -- pourcentages, total = 100
export type PityRule = { threshold: number, minRarity: Rarity }

local RarityRoll = {}

local function rank(rarity: Rarity): number
	return table.find(Rarities.ORDER, rarity) :: number
end

function RarityRoll.isAtLeast(rarity: Rarity, minimum: Rarity): boolean
	return rank(rarity) >= rank(minimum)
end

function RarityRoll.validate(rates: RateTable, label: string)
	local total = 0
	for _, rarity in Rarities.ORDER do
		total += rates[rarity] or 0
	end
	assert(
		math.abs(total - 100) < 1e-6,
		("%s : les taux totalisent %.2f %% au lieu de 100 %%"):format(label, total)
	)
end

local function weightedPick(rates: RateTable, rng: Random, minimum: Rarity?): Rarity
	local total = 0
	for _, rarity in Rarities.ORDER do
		if minimum == nil or RarityRoll.isAtLeast(rarity, minimum) then
			total += rates[rarity] or 0
		end
	end

	local roll = rng:NextNumber(0, total)
	local cumulative = 0
	local last: Rarity = "Common"
	for _, rarity in Rarities.ORDER do
		if minimum == nil or RarityRoll.isAtLeast(rarity, minimum) then
			local rate = rates[rarity] or 0
			if rate > 0 then
				last = rarity
				cumulative += rate
				if roll < cumulative then
					return rarity
				end
			end
		end
	end
	return last
end

-- `rollsSincePity` = nombre de tirages consécutifs sans atteindre `pity.minRarity`.
-- Renvoie la rareté obtenue et la nouvelle valeur du compteur.
-- Sans garantie active (`pity` nil), le compteur ne bouge pas : les tirages faits avant
-- l'activation ne doivent pas déclencher une garantie immédiate plus tard.
function RarityRoll.roll(
	rates: RateTable,
	rng: Random,
	rollsSincePity: number,
	pity: PityRule?
): (Rarity, number)
	if pity == nil then
		return weightedPick(rates, rng, nil), rollsSincePity
	end

	local guaranteed = rollsSincePity + 1 >= pity.threshold
	local rarity = weightedPick(rates, rng, if guaranteed then pity.minRarity else nil)

	local counter = rollsSincePity + 1
	if RarityRoll.isAtLeast(rarity, pity.minRarity) then
		counter = 0
	end
	return rarity, counter
end

-- Tire une rareté d'au moins `minimum` (garantie d'un ×5), selon les mêmes taux relatifs.
function RarityRoll.rollAtLeast(rates: RateTable, rng: Random, minimum: Rarity): Rarity
	return weightedPick(rates, rng, minimum)
end

-- Choisit uniformément un élément de la rareté donnée.
function RarityRoll.pickItem<T>(items: { T }, getRarity: (T) -> Rarity, rarity: Rarity, rng: Random): T
	local candidates = {}
	for _, item in items do
		if getRarity(item) == rarity then
			table.insert(candidates, item)
		end
	end
	assert(#candidates > 0, "Aucun élément pour la rareté " .. rarity)
	return candidates[rng:NextInteger(1, #candidates)]
end

-- Vérifie que chaque rareté tirable possède au moins un élément.
function RarityRoll.validatePool<T>(items: { T }, getRarity: (T) -> Rarity, rates: RateTable, label: string)
	RarityRoll.validate(rates, label)
	for _, rarity in Rarities.ORDER do
		if (rates[rarity] or 0) > 0 then
			local found = false
			for _, item in items do
				if getRarity(item) == rarity then
					found = true
					break
				end
			end
			assert(found, ("%s : aucun élément pour la rareté %s"):format(label, rarity))
		end
	end
end

return RarityRoll
