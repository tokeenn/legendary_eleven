--!strict
-- Équipement : 4 emplacements par joueur, bonus de stats selon la rareté.

local Rarities = require(script.Parent.Rarities)
local PlayerStats = require(script.Parent.PlayerStats)

export type Slot = "boots" | "gloves" | "shinguards" | "bracelet"

export type Equipment = {
	id: string,
	displayName: string,
	slot: Slot,
	rarity: Rarities.Rarity,
	stats: { [PlayerStats.StatId]: number },
}

local Equipment = {}

Equipment.SLOTS = { "boots", "gloves", "shinguards", "bracelet" } :: { Slot }

Equipment.SLOT_NAME = {
	boots = "Crampons",
	gloves = "Gants",
	shinguards = "Protège-tibias",
	bracelet = "Bracelet",
} :: { [Slot]: string }

-- Bonus de base par rareté, appliqué aux stats principales de l'emplacement.
Equipment.RARITY_BONUS = {
	Common = 3,
	Rare = 6,
	Epic = 10,
	Legendary = 15,
	Mythic = 22,
	Secret = 30,
} :: { [Rarities.Rarity]: number }

-- Stats boostées par emplacement.
Equipment.SLOT_STATS = {
	boots = { "kick", "speed" },
	gloves = { "guard", "body" },
	shinguards = { "body", "stamina" },
	bracelet = { "control", "guts" },
} :: { [Slot]: { PlayerStats.StatId } }

-- Génère un équipement standard d'un emplacement et d'une rareté donnés.
function Equipment.make(slot: Slot, rarity: Rarities.Rarity): Equipment
	local bonus = Equipment.RARITY_BONUS[rarity]
	local stats: { [PlayerStats.StatId]: number } = {}
	for _, stat in Equipment.SLOT_STATS[slot] do
		stats[stat] = bonus
	end
	return {
		id = ("%s_%s"):format(slot, string.lower(rarity)),
		displayName = ("%s %s"):format(Equipment.SLOT_NAME[slot], Rarities.INFO[rarity].displayName),
		slot = slot,
		rarity = rarity,
		stats = stats,
	}
end

return Equipment
