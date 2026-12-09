--!strict
-- TRAIN-001 : ateliers d'entraînement du collège des Tilleuls (serveur autoritaire).
-- • Le client envoie seulement (drillId, sessionId, uid) ; le serveur vérifie le lieu (« College »), la proximité
--   de l'atelier, l'appartenance du joueur, le plafond de niveau et les créneaux disponibles.
-- • Chaque séance est horodatée (`endsAt`, os.time) : elle continue hors ligne. L'XP est accordée à la fin,
--   par la boucle serveur si le joueur est connecté, sinon à son prochain chargement.
-- • La montée de stat (`trained[stat]`) n'est PAS appliquée ici : elle attend le feu vert du créateur.
-- • Créneaux : Training.BASE_SLOTS + 2 (gamepass) + 1 (VIP). Les gamepasses à l'id 0 (pas encore créés) = non possédés.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local CharacterStats = require(Config:WaitForChild("CharacterStats"))
local Monetization = require(Config:WaitForChild("Monetization"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Rarities = require(Config:WaitForChild("Rarities"))
local Training = require(Config:WaitForChild("Training"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))
local Coach = require(Shared:WaitForChild("Coach"))
local Progression = require(Shared:WaitForChild("Progression"))
local Squad = require(Shared:WaitForChild("Squad"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local LiveService = require(script.Parent.LiveService)
local QuestService = require(script.Parent.QuestService)

local TrainingService = {}

local START_COOLDOWN = 0.5 -- s entre deux lancements (anti-rejeu)
local PROXIMITY_MARGIN = 10 -- studs de tolérance autour de la zone de l'atelier
local PASS_CACHE_SECONDS = 60
local LOOP_SECONDS = 2
local OFFLINE_REPORT_DELAY = 5 -- s avant d'annoncer une séance terminée hors ligne (le temps que le client s'ouvre)

type PassSet = {
	express_training: boolean,
	training_slots: boolean,
	vip: boolean,
	xp2: boolean,
}

local lastStart: { [Player]: number } = {}
local lastDrillStart: { [Player]: number } = {}
-- Mini-jeu en cours par joueur : le départ est horodaté par le serveur (un seul rendu de score par départ).
local drillRuns: { [Player]: { drillId: string, startedAt: number } } = {}
local passCache: { [Player]: { fetchedAt: number, set: PassSet } } = {}

local function findOwned(data: PlayerData.Data, uid: string): PlayerData.OwnedPlayer?
	for _, owned in data.roster do
		if owned.uid == uid then
			return owned
		end
	end
	return nil
end

-- Possession d'un gamepass (l'id 0 = produit pas encore créé sur le Creator Hub → non possédé).
local function ownsPass(player: Player, key: string): boolean
	local pass = Monetization.PASS_BY_KEY[key]
	if not pass or pass.id == 0 then
		return false
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.id)
	end)
	return ok and owns == true
end

local function passesOf(player: Player): PassSet
	local cached = passCache[player]
	if cached and os.clock() - cached.fetchedAt < PASS_CACHE_SECONDS then
		return cached.set
	end
	local set: PassSet = {
		express_training = ownsPass(player, "express_training"),
		training_slots = ownsPass(player, "training_slots"),
		vip = ownsPass(player, "vip"),
		xp2 = ownsPass(player, "xp2"),
	}
	passCache[player] = { fetchedAt = os.clock(), set = set }
	player:SetAttribute("TrainingSlots", TrainingService.slotsFor(set))
	return set
end

function TrainingService.slotsFor(passes: PassSet): number
	return Training.BASE_SLOTS + (if passes.training_slots then 2 else 0) + (if passes.vip then 1 else 0)
end

local function modifiers(data: PlayerData.Data, passes: PassSet)
	local coach = Coach.compute(data.schoolId, data.surnameId)
	return {
		facilityLevel = coach.facilityLevel,
		coachTraining = coach.stats.training,
		coachTimeMultiplier = coach.trainingTimeMultiplier,
		passTimeMultiplier = if passes.express_training then Monetization.EXPRESS_TRAINING_MULTIPLIER else 1,
		xpMultiplier = if passes.xp2 then Monetization.XP_PASS_MULTIPLIER else 1,
	}
end

-- Le joueur est-il au collège, à portée de l'atelier ? (le client ne fait qu'une demande)
local function nearDrill(player: Player, drill: TrainingDrills.Drill): boolean
	if player:GetAttribute("Location") ~= "College" then
		return false
	end
	local cframe = TrainingDrills.worldCFrame(drill)
	local character = player.Character
	local found = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local root: BasePart? = if found and found:IsA("BasePart") then found :: BasePart else nil
	if not cframe or not root then
		return false
	end
	local offset = root.Position - cframe.Position
	return Vector3.new(offset.X, 0, offset.Z).Magnitude <= drill.zoneRadius + PROXIMITY_MARGIN
end

-- Termine les séances échues ; renvoie le rapport de chacune (pour l'annonce client).
local function completeDue(_player: Player, data: PlayerData.Data, now: number): { { [string]: any } }
	local reports: { { [string]: any } } = {}
	for index = #data.training, 1, -1 do
		local session = data.training[index]
		if now >= session.endsAt then
			table.remove(data.training, index)
			local owned = findOwned(data, session.uid)
			local def = if owned then PlayerCatalog.get(owned.playerId) else nil
			if owned and def then
				local cap = Progression.maxLevel(def.rarity)
				owned.level, owned.xp = Progression.addXP(owned.level, owned.xp, session.xp, cap)
				-- DATA-002 : crédite la stat travaillée, dans la limite du plafond du personnage et des points
				-- d'entraînement de la rareté. `trained` est conservé (plus de migration vers Étincelles).
				local statGain = 0
				local drill = TrainingDrills.get(session.drillId)
				if drill then
					local trained = owned.trained
					if not trained then
						trained = {}
						owned.trained = trained
					end
					local points = math.max(0, math.floor(tonumber(session.statPoints) or 0))
					if points > 0 then
						local used = 0
						for _, value in trained do
							if type(value) == "number" then
								used += value
							end
						end
						local remaining = math.max(0, Rarities.INFO[def.rarity].trainingCap - used)
						local gain = math.min(points, remaining)
						local entry = CharacterStats.get(def.id)
						if entry and entry.cap and entry.cap[drill.stat] then
							local stats = Squad.statsOf(owned)
							local current = if stats then stats[drill.stat] else 0
							gain = math.min(gain, math.max(0, entry.cap[drill.stat] - current))
						end
						if gain > 0 then
							trained[drill.stat] = (trained[drill.stat] or 0) + gain
							statGain = gain
						end
					end
				end
				table.insert(reports, {
					uid = session.uid,
					drillId = session.drillId,
					sessionId = session.sessionId,
					xp = session.xp,
					level = owned.level,
					maxLevel = cap,
					name = def.displayName,
					stat = if drill then drill.stat else nil,
					statGain = statGain,
				})
			end
		end
	end
	return reports
end

local function announce(player: Player, reports: { { [string]: any } })
	for _, report in reports do
		Remotes.TrainingDone:FireClient(player, report)
	end
end

function TrainingService.start()
	PlayerData.onLoaded(function(player, data)
		local passes = passesOf(player)
		local reports = completeDue(player, data, os.time())
		-- Le premier profil (CoachService) est envoyé avant nous : on renvoie l'état à jour
		-- (créneaux, séances terminées hors ligne).
		CoachService.push(player)
		if #reports > 0 then
			task.delay(OFFLINE_REPORT_DELAY, function()
				if player.Parent == Players then
					announce(player, reports)
				end
			end)
		end
		local slots = TrainingService.slotsFor(passes)
		if #data.training > slots then
			-- Profil modifié à la main / gamepass perdu : on ne supprime rien, on refuse seulement les nouveaux
			-- lancements tant que le joueur n'a pas libéré un créneau.
			warn(("[Training] %s a %d séances pour %d créneaux"):format(player.Name, #data.training, slots))
		end
	end)

	Remotes.StartTraining.OnServerInvoke = function(
		player: Player,
		drillId: unknown,
		sessionId: unknown,
		uid: unknown
	)
		if type(drillId) ~= "string" or type(sessionId) ~= "string" or type(uid) ~= "string" then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastStart[player] or 0) < START_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastStart[player] = now

		local drill = TrainingDrills.get(drillId)
		local session = Training.BY_ID[sessionId]
		local data = PlayerData.get(player)
		if not drill or not session or not data then
			return { ok = false, error = "invalid" }
		end
		-- Ateliers cachés avant la demi-finale ; entraînement automatique ouvert par la quête des ateliers.
		if
			not TrainingDrills.ateliersOpen(data.questLog.done)
			or not TrainingDrills.autoOpen(data.questLog.claimed)
		then
			return { ok = false, error = "locked" }
		end
		if not nearDrill(player, drill) then
			return { ok = false, error = "not_at_drill" }
		end

		local owned = findOwned(data, uid)
		local def = if owned then PlayerCatalog.get(owned.playerId) else nil
		if not owned or not def then
			return { ok = false, error = "invalid" }
		end
		if owned.level >= Progression.maxLevel(def.rarity) then
			return { ok = false, error = "max_level" }
		end
		for _, active in data.training do
			if active.uid == uid then
				return { ok = false, error = "player_busy" }
			end
		end

		local passes = passesOf(player)
		local slots = TrainingService.slotsFor(passes)
		if #data.training >= slots then
			return { ok = false, error = "no_slot", slots = slots }
		end
		if data.prestige < session.pricePrestige then
			return { ok = false, error = "no_prestige", price = session.pricePrestige }
		end

		local duration, xp = Progression.trainingResult(session, modifiers(data, passes))
		data.prestige -= session.pricePrestige
		local record: PlayerData.TrainingSession = {
			uid = uid,
			drillId = drill.id,
			sessionId = session.id,
			endsAt = os.time() + duration,
			duration = duration,
			xp = xp,
			statPoints = session.statPoints,
		}
		table.insert(data.training, record)
		LiveService.addProgress(player, "train", 1) -- quêtes « entraîne » (du jour, d'histoire, de la semaine)
		CoachService.push(player)
		return { ok = true, session = record, slots = slots }
	end

	-- Mini-jeu d'un atelier (quête p1_c5b_ateliers). Départ : le serveur vérifie l'ouverture des ateliers et la
	-- proximité, puis horodate. Rendu : le client envoie seulement les instants de ses taps (s depuis son départ) ; le
	-- serveur contrôle le délai et la forme des données, recalcule le score (TrainingDrills.score) et garde le meilleur.
	Remotes.StartDrillGame.OnServerInvoke = function(player: Player, drillId: unknown)
		local drill = TrainingDrills.get(drillId)
		local data = PlayerData.get(player)
		if not drill or not data then
			return { ok = false, error = "invalid" }
		end
		local now = os.clock()
		if now - (lastDrillStart[player] or 0) < START_COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastDrillStart[player] = now
		if not TrainingDrills.ateliersOpen(data.questLog.done) then
			return { ok = false, error = "locked" }
		end
		if not nearDrill(player, drill) then
			return { ok = false, error = "not_at_drill" }
		end
		drillRuns[player] = { drillId = drill.id, startedAt = now }
		return { ok = true, duration = TrainingDrills.duration(drill) }
	end

	Remotes.SubmitDrillGame.OnServerInvoke = function(player: Player, drillId: unknown, taps: unknown)
		local drill = TrainingDrills.get(drillId)
		local data = PlayerData.get(player)
		local run = drillRuns[player]
		drillRuns[player] = nil -- un départ = un seul rendu
		if not drill or not data or type(taps) ~= "table" then
			return { ok = false, error = "invalid" }
		end
		if not run or run.drillId ~= drill.id then
			return { ok = false, error = "no_run" }
		end
		if not TrainingDrills.ateliersOpen(data.questLog.done) then
			return { ok = false, error = "locked" }
		end
		local game = TrainingDrills.GAME
		local duration = TrainingDrills.duration(drill)
		local elapsed = os.clock() - run.startedAt
		if elapsed < duration - 0.5 then
			return { ok = false, error = "too_early" } -- le mini-jeu dure `duration` : rendu impossible avant
		elseif elapsed > duration + game.submitSlack then
			return { ok = false, error = "expired" }
		end
		-- Forme des données : tableau dense de nombres finis, dans la durée du mini-jeu, en nombre limité.
		local list = taps :: { [unknown]: unknown }
		local clean: { number } = {}
		local count = 0
		for key, value in list do
			count += 1
			if
				type(key) ~= "number"
				or type(value) ~= "number"
				or value ~= value
				or value < 0
				or value > duration + 1
			then
				return { ok = false, error = "invalid" }
			end
			table.insert(clean, value)
		end
		if count ~= #list or count > #drill.rhythm + game.maxExtraTaps then
			return { ok = false, error = "invalid" }
		end
		local score = TrainingDrills.score(drill, clean)
		local previous = data.drillBest[drill.id] or 0
		local passed = score >= drill.targetScore
		if score > previous then
			data.drillBest[drill.id] = score
		end
		if passed then
			QuestService.refresh(player) -- objectif « drill_score » de la quête des ateliers
		end
		return {
			ok = true,
			score = score,
			max = TrainingDrills.maxScore(drill),
			target = drill.targetScore,
			best = math.max(previous, score),
			passed = passed,
		}
	end

	-- Boucle serveur : termine les séances des joueurs connectés (les autres attendent leur prochain chargement).
	task.spawn(function()
		while true do
			task.wait(LOOP_SECONDS)
			local now = os.time()
			for _, player in Players:GetPlayers() do
				local data = PlayerData.get(player)
				if data then
					local reports = completeDue(player, data, now)
					if #reports > 0 then
						CoachService.push(player)
						announce(player, reports)
					end
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastStart[player] = nil
		lastDrillStart[player] = nil
		drillRuns[player] = nil
		passCache[player] = nil
	end)
end

return TrainingService
