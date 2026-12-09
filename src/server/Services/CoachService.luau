--!strict
-- Identité du coach : tirage de l'école et du nom de famille.
-- Tout tirage se fait ici ; le client envoie seulement « je veux tirer » / « je garde ».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Rarities = require(Config:WaitForChild("Rarities"))
local Schools = require(Config:WaitForChild("Schools"))
local Surnames = require(Config:WaitForChild("Surnames"))
local RarityRoll = require(Shared:WaitForChild("Util"):WaitForChild("RarityRoll"))
local CoachName = require(Shared:WaitForChild("CoachName"))
local ClubName = require(Shared:WaitForChild("ClubName"))
local Crests = require(Config:WaitForChild("Crests"))
local ClubNames = require(Config:WaitForChild("ClubNames"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local StoryMatch = require(Config:WaitForChild("StoryMatch"))
local Navigation = require(Config:WaitForChild("Navigation"))
local Training = require(Config:WaitForChild("Training"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local OfficeService = require(script.Parent.OfficeService)
local Analytics = require(script.Parent.Analytics)

type IdentityKind = PlayerData.IdentityKind

local ROLL_COOLDOWN = 0.4
local NAME_COOLDOWN = 2 -- le filtre de texte Roblox est limité en débit
local CLUB_COOLDOWN = 1

type Pool = {
	rates: RarityRoll.RateTable,
	pity: RarityRoll.PityRule,
	roll: (rarity: Rarities.Rarity, rng: Random) -> string, -- renvoie un id
}

local POOLS: { [IdentityKind]: Pool } = {
	school = {
		rates = Schools.RATES,
		pity = Schools.PITY,
		roll = function(rarity, rng)
			return RarityRoll.pickItem(Schools.ROLLABLE, function(s)
				return s.rarity
			end, rarity, rng).id
		end,
	},
	surname = {
		rates = Surnames.RATES,
		pity = Surnames.PITY,
		roll = function(rarity, rng)
			return RarityRoll.pickItem(Surnames.LIST, function(s)
				return s.rarity
			end, rarity, rng).id
		end,
	},
}

RarityRoll.validatePool(Schools.ROLLABLE, function(s)
	return s.rarity
end, Schools.RATES, "Écoles")
RarityRoll.validatePool(Surnames.LIST, function(s)
	return s.rarity
end, Surnames.RATES, "Noms de famille")

local rng = Random.new()
local lastRollAt: { [Player]: number } = {}
local lastNameAt: { [Player]: number } = {}
local lastClubAt: { [Player]: number } = {}

local CoachService = {}

-- Écouteurs de fin d'étape du tutoriel (QuestService : cadeau d'invocation, déblocage des quêtes).
local tutorialListeners: { (Player, PlayerData.Data, number) -> () } = {}

function CoachService.onTutorialStep(listener: (Player, PlayerData.Data, number) -> ())
	table.insert(tutorialListeners, listener)
end

local function isKind(value: unknown): boolean
	return value == "school" or value == "surname"
end

-- Le tirage d'école se débloque en battant une équipe précise de l'histoire.
local function schoolRerollUnlocked(data: PlayerData.Data): boolean
	return data.storyBeaten[Schools.REROLL_UNLOCK_TEAM] == true
end

-- Copie des données envoyée au client (lecture seule : il ne peut rien modifier côté serveur).
local function snapshot(player: Player, data: PlayerData.Data)
	local nextStory = StoryMatch.nextTeam(data.storyBeaten)
	return {
		firstName = data.firstName,
		clubName = data.clubName,
		crestId = data.crestId,
		schoolId = data.schoolId,
		surnameId = data.surnameId,
		schoolRerollUnlocked = schoolRerollUnlocked(data),
		spins = table.clone(data.spins),
		pity = table.clone(data.pity),
		pending = table.clone(data.pending),
		notoriety = data.notoriety,
		notorietyLifetime = data.notorietyLifetime,
		prestige = data.prestige,
		rosterCount = #data.roster,
		starterSeen = data.starterSeen,
		starterBought = data.starterBought,
		-- LIVE-001 : données lues par l'UI (calendrier, quêtes, groupe).
		loginStreak = data.loginStreak,
		lastDailyDay = data.lastDailyDay,
		today = os.time() // 86400,
		quests = {
			day = data.quests.day,
			progress = table.clone(data.quests.progress),
			claimed = table.clone(data.quests.claimed),
		},
		groupRewardClaimed = data.groupRewardClaimed,
		tutorialStep = data.tutorialStep,
		-- Intro seulement pour un nouveau joueur, une seule fois (les coachs déjà nommés ne la voient jamais).
		-- Test en Studio : attribut « DevForceIntro » coché sur Workspace = intro à chaque Play.
		showIntro = (not data.introSeen and data.firstName == nil)
			or (RunService:IsStudio() and workspace:GetAttribute("DevForceIntro") == true),
		lineups = {
			quick = table.clone(data.lineups.quick),
			full = table.clone(data.lineups.full),
		},
		formations = table.clone(data.formations),
		kit = data.kit,
		-- Histoire (STORY-001) : équipes battues et prochaine équipe à affronter.
		storyBeaten = table.clone(data.storyBeaten),
		-- Carte de navigation : lieux débloqués par l'histoire / les quêtes (id d'épingle -> true).
		navUnlocked = Navigation.unlockedFor(data.storyBeaten, data.questLog.done, data.questLog.active),
		nextStoryTeam = if nextStory then nextStory.id else nil,
		recruitPity = data.recruitPity,
		packPity = table.clone(data.packPity),
		inventory = table.clone(data.inventory),
		insignes = data.insignes,
		titles = table.clone(data.titles),
		titlePity = data.titlePity,
		-- TRAIN-001 : séances d'atelier en cours + créneaux (gamepass/VIP lus par TrainingService).
		training = (function()
			local list: { PlayerData.TrainingSession } = {}
			for _, session in data.training do
				table.insert(list, {
					uid = session.uid,
					drillId = session.drillId,
					sessionId = session.sessionId,
					endsAt = session.endsAt,
					duration = session.duration,
					xp = session.xp,
					statPoints = session.statPoints or 0,
				})
			end
			return list
		end)(),
		trainingSlots = player:GetAttribute("TrainingSlots") or Training.BASE_SLOTS,
	}
end

local function push(player: Player, data: PlayerData.Data)
	Remotes.ProfileUpdated:FireClient(player, snapshot(player, data))
	OfficeService.refresh(player) -- plaque et fanion du bureau
end

-- Utilisé par les autres services après une modification des données.
function CoachService.push(player: Player)
	local data = PlayerData.get(player)
	if data then
		push(player, data)
	end
end

local function rollFor(data: PlayerData.Data, kind: IdentityKind): (string, Rarities.Rarity)
	local pool = POOLS[kind]
	local rarity, counter = RarityRoll.roll(pool.rates, rng, data.pity[kind], pool.pity)
	data.pity[kind] = counter
	return pool.roll(rarity, rng), rarity
end

-- Premier passage : école de départ + nom de famille tiré gratuitement (sans consommer de tirage).
local function ensureIdentity(player: Player, data: PlayerData.Data)
	if data.firstName == nil then
		Analytics.newPlayerJoined(player)
	end
	-- Un tirage en attente qui n'existe plus dans la config bloquerait ce type de tirage.
	if data.pending.school and Schools.get(data.pending.school) == nil then
		data.pending.school = nil
	end
	if data.pending.surname and Surnames.get(data.pending.surname) == nil then
		data.pending.surname = nil
	end
	if data.schoolId == nil or Schools.get(data.schoolId) == nil then
		data.schoolId = Schools.STARTER_ID
	end
	if data.surnameId == nil or Surnames.get(data.surnameId) == nil then
		data.surnameId = (rollFor(data, "surname"))
	end
	push(player, data)
end

function CoachService.start()
	PlayerData.onLoaded(ensureIdentity)

	Remotes.GetProfile.OnServerInvoke = function(player: Player)
		local data = PlayerData.get(player)
		return if data then snapshot(player, data) else nil
	end

	Remotes.RollIdentity.OnServerInvoke = function(player: Player, kind: unknown)
		if not isKind(kind) then
			return { ok = false, error = "invalid" }
		end
		local identityKind = kind :: IdentityKind

		local now = os.clock()
		if now - (lastRollAt[player] or 0) < ROLL_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastRollAt[player] = now

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if identityKind == "school" and not schoolRerollUnlocked(data) then
			return { ok = false, error = "locked" }
		end
		if data.pending[identityKind] ~= nil then
			return { ok = false, error = "pending" }
		end
		if data.spins[identityKind] <= 0 then
			return { ok = false, error = "no_spins" }
		end

		data.spins[identityKind] -= 1
		local id, rarity = rollFor(data, identityKind)
		data.pending[identityKind] = id
		push(player, data)

		return { ok = true, id = id, rarity = rarity }
	end

	Remotes.DecideRoll.OnServerInvoke = function(player: Player, kind: unknown, keep: unknown)
		if not isKind(kind) or type(keep) ~= "boolean" then
			return { ok = false, error = "invalid" }
		end
		local identityKind = kind :: IdentityKind

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local pendingId = data.pending[identityKind]
		if pendingId == nil then
			return { ok = false, error = "nothing_pending" }
		end

		if keep then
			if identityKind == "school" then
				data.schoolId = pendingId
			else
				data.surnameId = pendingId
			end
		end
		data.pending[identityKind] = nil
		push(player, data)

		return { ok = true }
	end

	-- Tutoriel : le client signale la fin de l'étape en cours ; le serveur revérifie les étapes à effet ou prouvables
	-- (cadeau de Notoriété via QuestService.onTutorialStep, terrain, recrutement, match gagné) avant d'avancer.
	-- L'intro a été vue (ou passée) : on ne la rejoue plus. Aucun effet sur l'économie.
	-- Test en Studio : attribut « DevTutorialStep » (nombre) sur le joueur = place le tutoriel à cette étape.
	if RunService:IsStudio() then
		PlayerData.onLoaded(function(player, data)
			player:GetAttributeChangedSignal("DevTutorialStep"):Connect(function()
				local step = player:GetAttribute("DevTutorialStep")
				if type(step) == "number" then
					data.tutorialStep = math.clamp(math.floor(step), 0, #Tutorial.STEPS)
					push(player, data)
				end
			end)
		end)
	end

	Remotes.IntroSeen.OnServerEvent:Connect(function(player: Player)
		local data = PlayerData.get(player)
		if data and not data.introSeen then
			data.introSeen = true
		end
	end)

	Remotes.AdvanceTutorial.OnServerInvoke = function(player: Player, completed: unknown)
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if type(completed) ~= "number" or completed ~= data.tutorialStep then
			return { ok = false, error = "invalid" }
		end
		if data.firstName == nil or data.tutorialStep >= #Tutorial.STEPS then
			return { ok = false, error = "invalid" }
		end
		-- Le client ne peut pas enchaîner les étapes à vide : celles qui ont un effet (cadeau) ou dont l'état serveur
		-- prouve la condition (terrain atteint, recrutement, match gagné) sont revérifiées. Les étapes purement
		-- d'interface (fiche du coach, effectif ouvert, « suivant ») ne sont pas prouvables côté serveur.
		local step = Tutorial.get(data.tutorialStep + 1)
		if step then
			local location = player:GetAttribute("Location")
			local met = true
			if step.id == Tutorial.GIFT_STEP then
				met = step.place == nil or location == step.place
			elseif step.advance == "fieldReached" then
				met = location ~= nil and location ~= "Office"
			elseif step.advance == "lobbyReached" then
				met = location == "Field" -- Place des Légendes (lobby)
			elseif step.advance == "recruited" then
				met = #data.roster > 1
			elseif step.advance == "matchWon" then
				met = data.firstWinDay ~= 0 -- une victoire hors entraînement a été enregistrée par MatchService
			end
			if not met then
				return { ok = false, error = "not_ready" }
			end
		end
		data.tutorialStep += 1
		Analytics.tutorialStepCompleted(player, data.tutorialStep)
		for _, listener in tutorialListeners do
			listener(player, data, data.tutorialStep)
		end
		push(player, data)
		return { ok = true }
	end

	-- Prénom du coach : choisi une seule fois, validé puis filtré par Roblox.
	Remotes.SetFirstName.OnServerInvoke = function(player: Player, raw: unknown)
		if type(raw) ~= "string" or #raw > 64 then
			return { ok = false, error = "invalid" }
		end

		local now = os.clock()
		if now - (lastNameAt[player] or 0) < NAME_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastNameAt[player] = now

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if data.firstName ~= nil then
			return { ok = false, error = "name_locked" }
		end

		local name, reason = CoachName.normalize(raw)
		if name == nil then
			return { ok = false, error = reason or "invalid" }
		end
		local validName = name :: string

		local filterOk, filtered = pcall(function()
			local result =
				TextService:FilterStringAsync(validName, player.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not filterOk then
			return { ok = false, error = "filter_unavailable" }
		end
		if filtered ~= validName then
			return { ok = false, error = "name_filtered" }
		end

		-- Revérifie après l'attente du filtre (deux requêtes envoyées en même temps).
		if data.firstName ~= nil then
			return { ok = false, error = "name_locked" }
		end
		data.firstName = validName
		Analytics.coachNamed(player)
		push(player, data)
		return { ok = true, firstName = validName }
	end

	-- Nom + écusson du club : une seule fois hors Studio (ONBOARD-001). Même filtre Roblox que le prénom.
	Remotes.SetClubIdentity.OnServerInvoke = function(player: Player, rawName: unknown, rawCrest: unknown)
		if type(rawName) ~= "string" or type(rawCrest) ~= "string" then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastClubAt[player] or 0) < CLUB_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastClubAt[player] = now

		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		if data.clubName ~= nil and not RunService:IsStudio() then
			return { ok = false, error = "club_locked" }
		end
		local crest = Crests.get(rawCrest)
		if not crest then
			return { ok = false, error = "crest_invalid" }
		end
		local name, reason = ClubName.normalize(rawName)
		if name == nil then
			return { ok = false, error = reason or "invalid" }
		end
		local validName = name :: string

		local filterOk, filtered = pcall(function()
			local result =
				TextService:FilterStringAsync(validName, player.UserId, Enum.TextFilterContext.PublicChat)
			return result:GetNonChatStringForBroadcastAsync()
		end)
		if not filterOk then
			return { ok = false, error = "filter_unavailable" }
		end
		if filtered ~= validName then
			return { ok = false, error = "name_filtered" }
		end

		-- Revérifie après l'attente du filtre (deux requêtes envoyées en même temps).
		if data.clubName ~= nil and not RunService:IsStudio() then
			return { ok = false, error = "club_locked" }
		end
		data.clubName = validName
		data.crestId = crest.id
		push(player, data)
		return { ok = true, clubName = validName, crestId = crest.id }
	end

	-- Suggestion de nom de club (bouton « Suggérer ») : tirage côté serveur, jamais deux fois le nom actuel.
	Remotes.SuggestClubName.OnServerInvoke = function(player: Player): string
		local data = PlayerData.get(player)
		return ClubNames.getRandom(if data then data.clubName else nil)
	end

	Players.PlayerRemoving:Connect(function(player)
		lastRollAt[player] = nil
		lastNameAt[player] = nil
		lastClubAt[player] = nil
	end)
end

return CoachService
