--!strict
-- Recrutement par packs (Config/RecruitPacks) : tout est décidé ici, le client n'envoie que « pack + nombre ».
-- • Paiement en Notoriété (★), ou en Robux par un produit du pack (ProcessReceipt, MonetizationService).
-- • Garantie par pack comptée et sauvegardée (data.packPity) ; ×5 avec une recrue de rareté minimale garantie.
-- • Le joueur doit être au pôle Invocation du hub (distance revalidée) ; packs verrouillés par palier / date.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Notoriety = require(Config:WaitForChild("Notoriety"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local RarityRoll = require(Shared:WaitForChild("Util"):WaitForChild("RarityRoll"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local LiveService = require(script.Parent.LiveService)
local SquadService = require(script.Parent.SquadService)
local Analytics = require(script.Parent.Analytics)
local StationCheck = require(script.Parent.StationCheck)

local COOLDOWN = 1.0
local STATION_MARGIN = 12 -- studs au-delà de la zone du pôle (latence, déplacement)

type Rarity = Rarities.Rarity

local rng = Random.new()
local lastAt: { [Player]: number } = {}
-- Pool de chaque pack (Config/RecruitPacks.pool = ids de PlayerCatalog) résolu une fois au démarrage.
local packPools: { [string]: { PlayerCatalog.PlayerDef } } = {}

-- Chaque pack doit pouvoir tirer chacune de ses raretés.
for _, pack in RecruitPacks.LIST do
	local defs: { PlayerCatalog.PlayerDef } = {}
	for _, playerId in pack.pool do
		local def = PlayerCatalog.get(playerId)
		assert(def, ("Pack %s : joueur inconnu %s"):format(pack.id, playerId))
		table.insert(defs, def)
	end
	packPools[pack.id] = defs
	if not pack.soon then
		RarityRoll.validatePool(defs, function(def)
			return def.rarity
		end, pack.rates, "Pack " .. pack.id)
	end
end

local RecruitService = {}

local function newOwned(playerId: string): PlayerData.OwnedPlayer
	return {
		uid = HttpService:GenerateGUID(false),
		playerId = playerId,
		level = 1,
		xp = 0,
		trained = {},
		techniqueUses = {},
		recruitedAt = os.time(),
	}
end

local function rosterCapacity(_player: Player): number
	-- TODO : +100 si le gamepass « roster_space » est possédé (id à créer).
	return Monetization.BASE_ROSTER_SIZE
end

local function grantStarters(data: PlayerData.Data)
	if data.starterGranted then
		return
	end
	for _, def in PlayerCatalog.LIST do
		if def.starter then
			table.insert(data.roster, newOwned(def.id))
		end
	end
	data.starterGranted = true
end

local function tierRank(id: string): number
	for i, tier in Notoriety.TIERS do
		if tier.id == id then
			return i
		end
	end
	return math.huge
end

local function tierUnlocked(data: PlayerData.Data, pack: RecruitPacks.Pack): boolean
	if not pack.requiredTier then
		return true
	end
	local current = Notoriety.getTier(data.notorietyLifetime)
	return tierRank(current.id) >= tierRank(pack.requiredTier)
end

-- Le joueur est-il au pôle Invocation ? (le serveur revalide toujours la distance)
local function atInvocation(player: Player): boolean
	return StationCheck.at(player, "invocation", STATION_MARGIN)
end

-- Tire `count` recrues du pack et les ajoute à l'effectif (garanties comprises).
local function pull(data: PlayerData.Data, pack: RecruitPacks.Pack, count: number): { any }
	local counter = data.packPity[pack.id] or 0
	local rarities: { Rarity } = {}
	for _ = 1, count do
		local rarity, nextCounter = RarityRoll.roll(pack.rates :: any, rng, counter, pack.pity)
		counter = nextCounter
		table.insert(rarities, rarity)
	end
	-- ×5 : au moins une recrue de la rareté garantie, sinon la dernière est retirée au-dessus du seuil.
	if count > 1 then
		local met = false
		for _, rarity in rarities do
			if RarityRoll.isAtLeast(rarity, pack.multiGuarantee) then
				met = true
			end
		end
		if not met then
			local upgraded = RarityRoll.rollAtLeast(pack.rates :: any, rng, pack.multiGuarantee)
			rarities[#rarities] = upgraded
			if RarityRoll.isAtLeast(upgraded, pack.pity.minRarity) then
				counter = 0
			end
		end
	end
	data.packPity[pack.id] = counter

	local results = {}
	for _, rarity in rarities do
		local def = RarityRoll.pickItem(packPools[pack.id], function(d)
			return d.rarity
		end, rarity, rng)
		-- « NOUVEAU » au récapitulatif : aucun exemplaire de ce joueur dans l'effectif avant ce tirage.
		local isNew = true
		for _, existing in data.roster do
			if existing.playerId == def.id then
				isNew = false
				break
			end
		end
		local owned = newOwned(def.id)
		table.insert(data.roster, owned)
		table.insert(
			results,
			{ uid = owned.uid, playerId = def.id, rarity = def.rarity, isNew = isNew, level = owned.level }
		)
	end
	return results
end

local function validate(
	player: Player,
	packId: unknown,
	count: unknown
): (RecruitPacks.Pack?, number, string?)
	local pack = RecruitPacks.get(packId)
	if not pack or (count ~= 1 and count ~= RecruitPacks.MULTI_COUNT) then
		return nil, 0, "invalid"
	end
	local amount = count :: number
	local data = PlayerData.get(player)
	if not data then
		return nil, 0, "not_loaded"
	end
	if not RecruitPacks.isOpen(pack, os.time()) then
		return nil, 0, "pack_closed"
	end
	if not tierUnlocked(data, pack) then
		return nil, 0, "pack_locked"
	end
	if not atInvocation(player) then
		return nil, 0, "not_at_station"
	end
	if #data.roster + amount > rosterCapacity(player) then
		return nil, 0, "roster_full"
	end
	return pack, amount, nil
end

-- Achat Robux validé (MonetizationService) : accorde le tirage sans coût, envoie les recrues au client.
-- SHOP-001 : packs ×10 (produits sans équivalent « robux » dans Config/RecruitPacks).
local TEN_PRODUCTS: { [string]: { packId: string, amount: number } } = {
	recruit_10 = { packId = "tilleuls", amount = 10 },
	recruit_elite_10 = { packId = "elite", amount = 10 },
	recruit_tournoi_10 = { packId = "tournoi", amount = 10 },
}

function RecruitService.grantPurchase(player: Player, productKey: string): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end
	local ten = TEN_PRODUCTS[productKey]
	if ten then
		local pack = RecruitPacks.get(ten.packId)
		if
			not pack
			or pack.soon
			or not RecruitPacks.isOpen(pack, os.time())
			or not tierUnlocked(data, pack)
		then
			return false
		end
		if #data.roster + ten.amount > rosterCapacity(player) then
			return false
		end
		local results = pull(data, pack, ten.amount)
		LiveService.addProgress(player, "recruit", ten.amount)
		SquadService.refresh(data)
		CoachService.push(player)
		Remotes.RecruitGranted:FireClient(player, { packId = pack.id, results = results })
		return true
	end
	for _, pack in RecruitPacks.LIST do
		for kind, key in pack.robux do
			if key == productKey then
				-- Mêmes garde-fous que l'achat en Notoriété (jamais de tirage payant hors règles).
				if not RecruitPacks.isOpen(pack, os.time()) or not tierUnlocked(data, pack) then
					return false
				end
				local amount = if kind == "multi" then RecruitPacks.MULTI_COUNT else 1
				if #data.roster + amount > rosterCapacity(player) then
					return false
				end
				local results = pull(data, pack, amount)
				LiveService.addProgress(player, "recruit", amount)
				SquadService.refresh(data)
				CoachService.push(player)
				Remotes.RecruitGranted:FireClient(player, { packId = pack.id, results = results })
				return true
			end
		end
	end
	return false
end

-- SHOP-001 : pack de démarrage (3 dossiers du pack de base + Prestige + boissons), accordé par ProcessReceipt.
function RecruitService.grantStarterPack(player: Player): boolean
	local data = PlayerData.get(player)
	if not data then
		return false
	end
	-- Idempotent : offre unique. Déjà acheté = rien n'est accordé (renvoie false ; MonetizationService clôt le reçu et
	-- compense en Prestige).
	if data.starterBought then
		return false
	end
	local pack = RecruitPacks.LIST[1]
	if not pack or pack.soon then
		return false
	end
	local amount = Monetization.STARTER.draws
	if #data.roster + amount > rosterCapacity(player) then
		return false
	end
	local results = pull(data, pack, amount)
	data.starterBought = true -- offre unique : plus proposée à l’achat
	LiveService.addProgress(player, "recruit", amount)
	data.prestige += Monetization.STARTER.prestige
	for itemId, count in Monetization.STARTER.items do
		data.inventory[itemId] = (data.inventory[itemId] or 0) + count
	end
	SquadService.refresh(data)
	CoachService.push(player)
	Remotes.RecruitGranted:FireClient(player, { packId = pack.id, results = results })
	return true
end

function RecruitService.start()
	PlayerData.onLoaded(function(_player, data)
		grantStarters(data)
	end)

	Remotes.GetRoster.OnServerInvoke = function(player: Player)
		local data = PlayerData.get(player)
		if not data then
			return nil
		end
		local list = {}
		for _, owned in data.roster do
			table.insert(list, {
				uid = owned.uid,
				playerId = owned.playerId,
				level = owned.level,
				trained = table.clone(owned.trained),
				title = owned.title,
				titleLevel = owned.titleLevel,
			})
		end
		return list
	end

	Remotes.Recruit.OnServerInvoke = function(player: Player, packId: unknown, count: unknown)
		local now = os.clock()
		if now - (lastAt[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastAt[player] = now

		local pack, amount, err = validate(player, packId, count)
		if not pack then
			return { ok = false, error = err }
		end
		local data = PlayerData.get(player) :: PlayerData.Data
		local cost = if amount == 1 then pack.cost.single else pack.cost.multi
		if data.notoriety < cost then
			return { ok = false, error = "no_notoriety" }
		end
		data.notoriety -= cost
		Analytics.currencySpent(
			player,
			"Notoriety",
			cost,
			data.notoriety,
			("Recruit_%s_x%d"):format(pack.id, amount)
		)
		local results = pull(data, pack, amount)
		LiveService.addProgress(player, "recruit", amount)
		SquadService.refresh(data) -- les recrues comblent les places vides des compositions
		CoachService.push(player)
		return { ok = true, packId = pack.id, results = results }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return RecruitService
