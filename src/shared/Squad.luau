--!strict
-- Effectif et compositions : stats d'un joueur possédé, nettoyage et remplissage d'une composition.
-- Une composition est un tableau de taille fixe d'identifiants (`uid`) ; "" = place vide
-- (pas de trou dans le tableau : contrainte de sauvegarde).

local Config = script.Parent.Config
local PlayerCatalog = require(Config.PlayerCatalog)
local PlayerStats = require(Config.PlayerStats)
local CharacterStats = require(Config.CharacterStats)
local MatchFormats = require(Config.MatchFormats)
local Titles = require(Config.Titles)
local Progression = require(script.Parent.Progression)
local Recruitment = require(script.Parent.Recruitment)

export type Owned = {
	uid: string,
	playerId: string,
	level: number,
	trained: { [string]: number }?,
	title: string?, -- titre équipé (Config/Titles)
	titleLevel: number?,
}

local Squad = {}

Squad.EMPTY = ""

function Squad.statsOf(owned: Owned): PlayerStats.StatBlock?
	local def = PlayerCatalog.get(owned.playerId)
	if not def then
		return nil
	end
	-- DATA-002 : niveau jusqu'à 75 % du plafond du personnage, puis points d'entraînement, bornés par ce plafond.
	local entry = CharacterStats.get(def.id)
	local stats = Progression.computeStats(
		def.base,
		def.role,
		def.rarity,
		owned.level,
		owned.trained,
		nil,
		entry and entry.cap
	)
	-- Titre équipé (DEV-004) : + % sur ses stats, arrondi à l'entier.
	local bonus = if owned.title then Titles.bonusOf(owned.title, owned.titleLevel) else nil
	if bonus then
		for stat, percent in bonus.stats do
			local value = (stats :: any)[stat]
			if type(value) == "number" then
				(stats :: any)[stat] = math.floor(value * (1 + percent) + 0.5)
			end
		end
	end
	return stats
end

function Squad.overallOf(owned: Owned): number
	local def = PlayerCatalog.get(owned.playerId)
	local stats = Squad.statsOf(owned)
	if not def or not stats then
		return 0
	end
	return Recruitment.overall(stats, def.role)
end

-- uid → personnage (baseId) pour tout l'effectif : sert à interdire deux versions du même personnage
-- dans une composition (règle provisoire du créateur, 2026-12-08 ; voir [MSG-025-DATA]).
function Squad.baseMap(roster: { Owned }): { [string]: string }
	local map = {}
	for _, owned in roster do
		map[owned.uid] = PlayerCatalog.baseIdOf(owned.playerId)
	end
	return map
end

-- Remet une composition au bon format : bonne taille, uniquement des joueurs possédés, sans doublon
-- (ni deux versions du même personnage si `baseOf` est fourni).
function Squad.sanitize(
	slots: unknown,
	size: number,
	ownedUids: { [string]: boolean },
	baseOf: { [string]: string }?
): { string }
	local result = table.create(size, Squad.EMPTY)
	if type(slots) ~= "table" then
		return result
	end
	local seen: { [string]: boolean } = {}
	local seenBase: { [string]: boolean } = {}
	for i = 1, size do
		local uid = (slots :: { any })[i]
		if type(uid) == "string" and ownedUids[uid] and not seen[uid] then
			local base = if baseOf then baseOf[uid] else nil
			if not base or not seenBase[base] then
				result[i] = uid
				seen[uid] = true
				if base then
					seenBase[base] = true
				end
			end
		end
	end
	return result
end

-- Valide une composition envoyée par le client (refuse au lieu de corriger).
-- Retourne `false, "duplicate_version"` si deux versions du même personnage sont alignées (`baseOf` fourni).
function Squad.isValid(
	slots: unknown,
	size: number,
	ownedUids: { [string]: boolean },
	baseOf: { [string]: string }?
): (boolean, string?)
	if type(slots) ~= "table" then
		return false
	end
	local list = slots :: { [any]: any }
	local count = 0
	for _ in list do
		count += 1
	end
	if count ~= size then
		return false
	end
	local seen: { [string]: boolean } = {}
	local seenBase: { [string]: boolean } = {}
	for i = 1, size do
		local uid = list[i]
		if type(uid) ~= "string" then
			return false
		end
		if uid ~= Squad.EMPTY then
			if not ownedUids[uid] or seen[uid] then
				return false
			end
			seen[uid] = true
			local base = if baseOf then baseOf[uid] else nil
			if base then
				if seenBase[base] then
					return false, "duplicate_version"
				end
				seenBase[base] = true
			end
		end
	end
	return true
end

-- Remplit les places vides avec les meilleurs joueurs pas encore alignés.
-- La place du gardien prend en priorité le meilleur gardien disponible.
-- Jamais deux versions du même personnage (baseId) dans la composition.
function Squad.fillEmpty(slots: { string }, roster: { Owned }): boolean
	local used: { [string]: boolean } = {}
	local usedBase: { [string]: boolean } = {}
	local baseOf = Squad.baseMap(roster)
	local function baseKey(uid: string): string
		return baseOf[uid] or uid
	end
	for _, uid in slots do
		if uid ~= Squad.EMPTY then
			used[uid] = true
			usedBase[baseKey(uid)] = true
		end
	end

	local candidates = {}
	for _, owned in roster do
		if not used[owned.uid] and not usedBase[baseKey(owned.uid)] and PlayerCatalog.get(owned.playerId) then
			table.insert(candidates, owned)
		end
	end
	table.sort(candidates, function(a, b)
		return Squad.overallOf(a) > Squad.overallOf(b)
	end)

	local changed = false
	local function take(predicate: (Owned) -> boolean): string?
		for index, owned in candidates do
			if predicate(owned) and not usedBase[baseKey(owned.uid)] then
				table.remove(candidates, index)
				usedBase[baseKey(owned.uid)] = true
				return owned.uid
			end
		end
		return nil
	end

	local keeper = MatchFormats.KEEPER_SLOT
	if slots[keeper] == Squad.EMPTY then
		local uid = take(function(owned)
			local def = PlayerCatalog.get(owned.playerId)
			return def ~= nil and def.role == "GK"
		end)
		if uid then
			slots[keeper] = uid
			changed = true
		end
	end
	for i, uid in slots do
		if uid == Squad.EMPTY and i ~= keeper then
			local picked = take(function(owned)
				local def = PlayerCatalog.get(owned.playerId)
				return def ~= nil and def.role ~= "GK"
			end) or take(function()
				return true
			end)
			if picked then
				slots[i] = picked
				changed = true
			end
		end
	end
	-- Aucun gardien dans l'effectif : quelqu'un garde quand même les buts.
	if slots[keeper] == Squad.EMPTY then
		local uid = take(function()
			return true
		end)
		if uid then
			slots[keeper] = uid
			changed = true
		end
	end
	return changed
end

return Squad
