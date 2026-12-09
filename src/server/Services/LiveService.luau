--!strict
-- LIVE-001 (serveur) : récompense de connexion 7 jours, quêtes du jour, codes, bonus de groupe.
-- Tout est accordé ici (jamais par le client) ; les données vivent dans PlayerData et le profil client expose
-- l'état pour l'UI (loginStreak, lastDailyDay, quests, groupRewardClaimed). L'UI attend les maquettes Arène.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local DailyRewards = require(Config:WaitForChild("DailyRewards"))
local Codes = require(Config:WaitForChild("Codes"))
local Live = require(Config:WaitForChild("Live"))
local Items = require(Config:WaitForChild("Items"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)

local LiveService = {}

local progressListeners: { (Player, string, number) -> () } = {}

local COOLDOWN = 1 -- s entre deux actions de récompense (spam de remotes)
local lastAt: { [number]: number } = {}

local function today(): number
	return os.time() // 86400
end

-- Cooldown commun aux actions de récompense (partagé avec QuestService pour ClaimQuest).
local function allowed(player: Player): boolean
	local now = os.time()
	local last = lastAt[player.UserId] or 0
	if now < last + COOLDOWN then
		return false
	end
	lastAt[player.UserId] = now
	return true
end

-- Accorde une récompense commune (Config/DailyRewards.Reward) et pousse le profil.
local function grant(player: Player, data: PlayerData.Data, reward: DailyRewards.Reward): boolean
	local prestige = reward.prestige or 0
	local notoriety = reward.notoriety or 0
	if prestige > 0 then
		data.prestige += prestige
	end
	if notoriety > 0 then
		data.notoriety += notoriety
		data.notorietyLifetime += notoriety
	end
	if reward.items then
		for itemId, count in reward.items do
			if Items.get(itemId) and count > 0 then
				data.inventory[itemId] = (data.inventory[itemId] or 0) + count
			end
		end
	end
	if reward.spins and reward.spins > 0 then
		data.spins.school += reward.spins
		data.spins.surname += reward.spins
	end
	CoachService.push(player)
	return true
end

-- Quêtes du jour : remises à zéro au changement de jour UTC.
local function ensureQuests(data: PlayerData.Data)
	local day = today()
	if data.quests.day ~= day then
		data.quests.day = day
		data.quests.progress = {}
		data.quests.claimed = {}
	end
end

local function findQuest(id: string): Live.Quest?
	for _, quest in Live.QUESTS do
		if quest.id == id then
			return quest
		end
	end
	return nil
end

-- Appelé par les services qui font avancer une quête (ex. RecruitService pour « recrute 1 joueur »).
-- « win » / « play » : MatchService.finish (hors entraînement).
function LiveService.addProgress(player: Player, kind: string, amount: number)
	local data = PlayerData.get(player)
	if not data or amount <= 0 then
		return
	end
	ensureQuests(data)
	for _, quest in Live.QUESTS do
		if quest.kind == kind then
			local value = data.quests.progress[quest.id] or 0
			data.quests.progress[quest.id] = math.min(quest.target, value + amount)
		end
	end
	for _, listener in progressListeners do
		listener(player, kind, amount)
	end
end

-- Écoute les avancements (kind, quantité) : QuestService y branche « recruit » et « train » (quêtes d'histoire).
function LiveService.onProgress(listener: (Player, string, number) -> ())
	table.insert(progressListeners, listener)
end

-- Services partagés avec QuestService (quêtes d'histoire et de la semaine, même cooldown et même crédit).
LiveService.allowed = allowed
LiveService.grant = grant
LiveService.ensureDaily = ensureQuests

-- Récompense d'une quête du jour terminée, versée une seule fois. Renvoie la réponse du remote ClaimQuest.
function LiveService.claimDaily(player: Player, questId: string, skipCooldown: boolean?): { [string]: any }
	local data = PlayerData.get(player)
	if not data then
		return { ok = false, error = "not_loaded" }
	end
	ensureQuests(data)
	local quest = findQuest(questId)
	if not quest then
		return { ok = false, error = "invalid" }
	end
	local progress = data.quests.progress[quest.id] or 0
	if progress < quest.target then
		return { ok = false, error = "incomplete" }
	end
	if data.quests.claimed[quest.id] then
		return { ok = false, error = "claimed" }
	end
	if not skipCooldown and not allowed(player) then
		return { ok = false, error = "cooldown" }
	end
	data.quests.claimed[quest.id] = true
	grant(player, data, quest.reward)
	return { ok = true, reward = quest.reward }
end

function LiveService.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAt[player.UserId] = nil
	end)

	-- Récompense de connexion : série recalculée (jour consécutif ou remise à zéro).
	Remotes.ClaimDaily.OnServerInvoke = function(player: Player)
		if not allowed(player) then
			return { ok = false, error = "cooldown" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local day = today()
		if data.lastDailyDay == day then
			return { ok = false, error = "already" }
		end
		data.loginStreak = if data.lastDailyDay == day - 1
			then (data.loginStreak % DailyRewards.CYCLE) + 1
			else 1
		local reward = DailyRewards.DAYS[data.loginStreak]
		if not reward then
			return { ok = false, error = "invalid" }
		end
		data.lastDailyDay = day
		grant(player, data, reward)
		return { ok = true, day = data.loginStreak, reward = reward }
	end

	-- ClaimQuest (quêtes du jour, d'histoire et de la semaine) : géré par QuestService, qui appelle claimDaily.

	-- Codes : un code par joueur, comparaison insensible à la casse, date de fin facultative.
	Remotes.RedeemCode.OnServerInvoke = function(player: Player, raw: unknown)
		if type(raw) ~= "string" or #raw == 0 or #raw > 32 then
			return { ok = false, error = "invalid" }
		end
		if not allowed(player) then
			return { ok = false, error = "cooldown" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local entry = Codes.get(raw)
		if not entry then
			return { ok = false, error = "invalid" }
		end
		local key = string.upper(entry.code)
		if data.usedCodes[key] then
			return { ok = false, error = "used" }
		end
		if entry.expiresDay and today() > entry.expiresDay then
			return { ok = false, error = "expired" }
		end
		data.usedCodes[key] = true
		grant(player, data, entry.reward)
		return { ok = true, reward = entry.reward }
	end

	-- Bonus de groupe : une seule fois, si le joueur a rejoint le groupe du jeu (Config/Live.GROUP_ID).
	Remotes.ClaimGroupBonus.OnServerInvoke = function(player: Player)
		if not allowed(player) then
			return { ok = false, error = "cooldown" }
		end
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if Live.GROUP_ID <= 0 then
			return { ok = false, error = "unavailable" }
		end
		if data.groupRewardClaimed then
			return { ok = false, error = "claimed" }
		end
		local ok, inGroup = pcall(function()
			return player:IsInGroup(Live.GROUP_ID)
		end)
		if not ok or not inGroup then
			return { ok = false, error = "not_in_group" }
		end
		data.groupRewardClaimed = true
		grant(player, data, Live.GROUP_REWARD)
		return { ok = true }
	end
end

return LiveService
