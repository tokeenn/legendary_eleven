--!strict
-- Dossiers de recrutement : tirage serveur, débit du Prestige, ajout à l'effectif.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Monetization = require(Config:WaitForChild("Monetization"))
local Recruitment = require(Shared:WaitForChild("Recruitment"))
local RarityRoll = require(Shared:WaitForChild("Util"):WaitForChild("RarityRoll"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local SquadService = require(script.Parent.SquadService)
local Analytics = require(script.Parent.Analytics)

local COOLDOWN = 1.0

local rng = Random.new()
local lastAt: { [Player]: number } = {}
local recruitable = PlayerCatalog.recruitable()

RarityRoll.validatePool(
	recruitable,
	function(def)
		return def.rarity
	end,
	(function()
		local rates = {}
		for _, rarity in Rarities.ORDER do
			rates[rarity] = Rarities.INFO[rarity].standardRate
		end
		return rates
	end)(),
	"Recrutement"
)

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

local function pullOne(data: PlayerData.Data)
	local maxRarity = Recruitment.maxRarityFor(data.notorietyLifetime)
	local rates = Recruitment.effectiveRates(maxRarity)
	local rarity, counter = RarityRoll.roll(rates, rng, data.recruitPity, Recruitment.pityFor(maxRarity))
	data.recruitPity = counter
	local def = RarityRoll.pickItem(recruitable, function(d)
		return d.rarity
	end, rarity, rng)
	local owned = newOwned(def.id)
	table.insert(data.roster, owned)
	return { uid = owned.uid, playerId = def.id, rarity = def.rarity }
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
			})
		end
		return list
	end

	Remotes.Recruit.OnServerInvoke = function(player: Player, count: unknown)
		if count ~= 1 and count ~= Recruitment.MULTI_COUNT then
			return { ok = false, error = "invalid" }
		end
		local amount = count :: number

		local now = os.clock()
		if now - (lastAt[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastAt[player] = now

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end

		local cost = if amount == 1 then Recruitment.COST_SINGLE else Recruitment.COST_MULTI
		if data.prestige < cost then
			return { ok = false, error = "no_prestige" }
		end
		if #data.roster + amount > rosterCapacity(player) then
			return { ok = false, error = "roster_full" }
		end

		data.prestige -= cost
		Analytics.currencySpent(player, "Prestige", cost, data.prestige, ("Recruit_x%d"):format(amount))
		local results = {}
		for _ = 1, amount do
			table.insert(results, pullOne(data))
		end
		SquadService.refresh(data) -- les recrues comblent les places vides des compositions

		CoachService.push(player)
		return { ok = true, results = results }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastAt[player] = nil
	end)
end

return RecruitService
