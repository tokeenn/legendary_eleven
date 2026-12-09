--!strict
-- Quêtes d'histoire et de la semaine (Config/Quests, source : Data), PNJ interactifs (Config/Npcs, NpcDialogues),
-- invocations offertes. Le serveur fait autorité : l'avancement ne vient jamais du client, qui n'envoie que des
-- intentions (TalkToNpc, ClaimQuest, TrackQuest). Les quêtes du jour restent gérées par LiveService (Config/Live,
-- dérivées de Config/Quests) ; ce service les expose avec les autres dans GetQuests et traite leur réclamation.
--
-- Progression (PlayerData.questLog) : par quête active, `obj` = objectif courant (les objectifs se font dans
-- l'ordre) et `n` = compteur de cet objectif. Objectifs d'état (niveau d'équipe, équipe battue, nœud de route gagné,
-- lieu) : remplis dès que l'état est vrai ; objectifs d'événement (parler, gagner, recruter, entraîner) : comptés.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Quests = require(Config:WaitForChild("Quests"))
local Npcs = require(Config:WaitForChild("Npcs"))
local NpcDialogues = require(Config:WaitForChild("NpcDialogues"))
local Routes = require(Config:WaitForChild("Routes"))
local Tutorial = require(Config:WaitForChild("Tutorial"))
local TrainingDrills = require(Config:WaitForChild("TrainingDrills"))
local ChapterTutos = require(Config:WaitForChild("ChapterTutos"))
local RecruitPacks = require(Config:WaitForChild("RecruitPacks"))
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)
local LiveService = require(script.Parent.LiveService)
local RouteService = require(script.Parent.RouteService)
local RateLimit = require(script.Parent.RateLimit)
local TeamLevel = require(script.Parent.TeamLevel)
local Analytics = require(script.Parent.Analytics)

local QuestService = {}

type Quest = Quests.Quest
type Objective = Quests.Objective
type Ctx = { player: Player, data: PlayerData.Data, level: number }
type Note = { reason: string, id: string }

local TALK_COOLDOWN = 0.4 -- s entre deux TalkToNpc

-- Invocation offerte au niveau 5 d'équipe : le prix d'un ×5 du pack de base (RecruitPacks, 225).
local LEVEL5_TEAM_LEVEL = 5

local lastTalk: { [Player]: number } = {}
local locationWatch: { [Player]: RBXScriptConnection } = {}

-- ─── Contexte et conditions ────────────────────────────────────────────────

local function makeCtx(player: Player, data: PlayerData.Data): Ctx
	return { player = player, data = data, level = TeamLevel.of(data) }
end

local function weekNumber(): number
	-- Semaine UTC commençant le lundi (le jour 0 de l'époque est un jeudi).
	return (os.time() // 86400 + 3) // 7
end

local function dailyResetAt(): number
	return (os.time() // 86400 + 1) * 86400
end

local function weeklyResetAt(): number
	return ((weekNumber() + 1) * 7 - 3) * 86400
end

-- Condition d'une quête : tutorial:done · quest:<id> (terminée) · claimed:<id> (récompense réclamée) · story:<équipe> ·
-- level:<n>.
local function conditionMet(ctx: Ctx, condition: string): boolean
	local kind, rest = string.match(condition, "^(%a+):(.+)$")
	if kind == "tutorial" then
		return ctx.data.tutorialStep >= #Tutorial.STEPS
	elseif kind == "quest" then
		return ctx.data.questLog.done[rest :: string] == true
	elseif kind == "claimed" then
		return ctx.data.questLog.claimed[rest :: string] == true
	elseif kind == "story" then
		return ctx.data.storyBeaten[rest :: string] == true
	elseif kind == "level" then
		return ctx.level >= (tonumber(rest) or math.huge)
	end
	return false
end

local function unlockMet(ctx: Ctx, quest: { unlock: { string } }): boolean
	for _, condition in quest.unlock do
		if not conditionMet(ctx, condition) then
			return false
		end
	end
	return true
end

local function conditionText(condition: string): string
	local kind, rest = string.match(condition, "^(%a+):(.+)$")
	if kind == "tutorial" then
		return "Termine le tutoriel"
	elseif kind == "quest" or kind == "claimed" then
		local quest = Quests.get(rest :: string)
		if quest and quest.kind == "story" then
			return `Chapitre {quest.chapter} : {quest.title}`
		end
		return Routes.conditionText(condition)
	end
	return Routes.conditionText(condition)
end

local function firstUnmet(ctx: Ctx, quest: { unlock: { string } }): string?
	for _, condition in quest.unlock do
		if not conditionMet(ctx, condition) then
			return conditionText(condition)
		end
	end
	return nil
end

-- ─── Objectifs ──────────────────────────────────────────────────────────────

-- Objectif d'état : true / false selon l'état du jeu ; nil = objectif d'événement (compteur).
local function stateMet(ctx: Ctx, objective: Objective): boolean?
	local data = ctx.data
	if objective.type == "level" then
		return ctx.level >= objective.count
	elseif objective.type == "goto" then
		local location = string.match(objective.target, "^location:(.+)$")
		return location ~= nil and ctx.player:GetAttribute("Location") == location
	elseif objective.type == "drill_score" then
		-- Atelier d'entraînement : meilleur score du mini-jeu (validé par le serveur) au moins égal au score cible.
		local drill = TrainingDrills.get(objective.target)
		return drill ~= nil and (data.drillBest[drill.id] or 0) >= drill.targetScore
	elseif objective.type == "win" then
		local team = string.match(objective.target, "^story:(.+)$")
		if team then
			return data.storyBeaten[team] == true
		end
		local routeId, nodeId = string.match(objective.target, "^route:([%w_]+):([%w_]+)$")
		if routeId and nodeId and nodeId ~= "any" then
			local progress = data.routes[routeId]
			return progress ~= nil and progress.won[nodeId] ~= nil
		end
	end
	return nil
end

-- Avance l'objectif courant tant qu'il est rempli. Renvoie true si quelque chose a changé.
local function advance(ctx: Ctx, quest: Quest, entry: { obj: number, n: number }): boolean
	local changed = false
	while entry.obj <= #quest.objectives do
		local objective = quest.objectives[entry.obj]
		local met = stateMet(ctx, objective)
		if met == true or (met == nil and entry.n >= objective.count) then
			entry.obj += 1
			entry.n = 0
			changed = true
		else
			break
		end
	end
	return changed
end

local function activeStoryQuest(data: PlayerData.Data): (Quest?, { obj: number, n: number }?)
	for _, quest in Quests.list("story") do
		local entry = data.questLog.active[quest.id]
		if entry and not data.questLog.done[quest.id] then
			return quest, entry
		end
	end
	return nil, nil
end

-- ─── Mise à jour de l'état (déblocage, avancement, quête suivie) ───────────────────────────────

local function resetWeek(data: PlayerData.Data): boolean
	local log = data.questLog
	local week = weekNumber()
	if log.week == week then
		return false
	end
	log.week = week
	for _, quest in Quests.list("weekly") do
		log.active[quest.id] = nil
		log.done[quest.id] = nil
		log.claimed[quest.id] = nil
	end
	return true
end

local function isClaimedOrLockedDaily(ctx: Ctx, quest: Quest): boolean
	LiveService.ensureDaily(ctx.data)
	return ctx.data.quests.claimed[quest.id] == true or not unlockMet(ctx, quest)
end

-- Quête valide pour le suivi : débloquée et pas encore réclamée.
local function trackable(ctx: Ctx, id: string): boolean
	local quest = Quests.get(id)
	if not quest then
		return false
	end
	local log = ctx.data.questLog
	if quest.kind == "daily" then
		return not isClaimedOrLockedDaily(ctx, quest)
	end
	return not log.claimed[id] and (log.active[id] ~= nil or log.done[id] == true)
end

local function chooseTracked(ctx: Ctx): boolean
	local log = ctx.data.questLog
	if log.tracked ~= "" and trackable(ctx, log.tracked) then
		return false
	end
	local choice = ""
	local quest = activeStoryQuest(ctx.data)
	if quest then
		choice = quest.id
	else
		for _, candidate in Quests.list("story") do
			if log.done[candidate.id] and not log.claimed[candidate.id] then
				choice = candidate.id
				break
			end
		end
	end
	if choice == log.tracked then
		return false
	end
	log.tracked = choice
	return true
end

-- ─── Cadeaux d'invocation (contradiction 7 : 225 Notoriété à l'étape du tuto, puis au niveau 5 d'équipe) ──────────────

local function giveGift(ctx: Ctx, key: "tutorial" | "level5", amount: number)
	local log = ctx.data.questLog
	if log.gifts[key] or amount <= 0 then
		return
	end
	log.gifts[key] = true -- drapeau posé avant le versement : jamais deux fois
	LiveService.grant(ctx.player, ctx.data, { notoriety = amount })
	Analytics.currencyEarned(ctx.player, "Notoriety", amount, ctx.data.notoriety, "InvocationGift_" .. key)
end

local function level5Gift(): number
	local pack = RecruitPacks.LIST[1]
	return if pack then pack.cost.multi else 225
end

-- Active les quêtes débloquées, fait avancer les objectifs d'état, termine ce qui est fini. Répète tant que cela
-- débloque une autre quête. Renvoie les changements à notifier au client.
local function ensure(ctx: Ctx): { Note }
	local data = ctx.data
	local log = data.questLog
	local notes: { Note } = {}
	if ctx.level >= LEVEL5_TEAM_LEVEL then
		giveGift(ctx, "level5", level5Gift()) -- 2e invocation ×5 offerte, une seule fois
	end
	if resetWeek(data) then
		table.insert(notes, { reason = "reset", id = "" })
	end
	local again = true
	local guard = 0
	while again and guard < 64 do
		again = false
		guard += 1
		for _, quest in Quests.LIST do
			if quest.kind ~= "daily" and not log.done[quest.id] then
				local entry = log.active[quest.id]
				if not entry and unlockMet(ctx, quest) then
					entry = { obj = 1, n = 0 }
					log.active[quest.id] = entry
					table.insert(notes, { reason = "started", id = quest.id })
					again = true
				end
				if entry then
					if advance(ctx, quest, entry) and entry.obj <= #quest.objectives then
						table.insert(notes, { reason = "objective", id = quest.id })
					end
					if entry.obj > #quest.objectives then
						log.done[quest.id] = true
						log.active[quest.id] = nil
						table.insert(notes, { reason = "completed", id = quest.id })
						again = true
					end
				end
			end
		end
	end
	if chooseTracked(ctx) then
		table.insert(notes, { reason = "tracked", id = log.tracked })
	end
	-- Déblocages lus par le client (les ateliers sont cachés avant la demi-finale ; le serveur les refuse aussi).
	ctx.player:SetAttribute("AteliersOpen", TrainingDrills.ateliersOpen(log.done))
	ctx.player:SetAttribute("TrainingAuto", TrainingDrills.autoOpen(log.claimed))
	return notes
end

-- ─── Forme publique (ce que le client reçoit) ─────────────────────────────────────

local function copyRewards(rewards: Quests.Rewards): { [string]: any }
	local copy: { [string]: any } = {}
	for key, value in rewards :: any do
		copy[key] = if type(value) == "table" then table.clone(value) else value
	end
	return copy
end

-- Où la flèche d'une cible doit mener (PNJ, lieu, station). nil = pas de repère.
local function targetInfo(target: string): { [string]: any }?
	local npcId = string.match(target, "^npc:(.+)$")
	if npcId then
		local npc = Npcs.get(npcId)
		return {
			kind = "npc",
			id = npcId,
			location = if npc then npc.location else nil,
			position = if npc then npc.position else nil,
		}
	end
	local location = string.match(target, "^location:(.+)$")
	if location then
		return { kind = "location", id = location, location = location }
	end
	local field = string.match(target, "^field4v4:(.+)$")
	if field then
		return { kind = "field", id = "field4v4", location = if field == "any" then nil else field }
	end
	if string.sub(target, 1, 6) == "story:" then
		return { kind = "station", id = "match" }
	end
	local routeId = string.match(target, "^route:([%w_]+)")
	if routeId then
		local id = if routeId == "college"
			then "routes_college"
			elseif Npcs.BY_ID.routes_stade.position then "routes_stade"
			else "routes_lobby"
		local npc = Npcs.BY_ID[id]
		return { kind = "npc", id = id, location = npc.location, position = npc.position }
	end
	return nil
end

local function objectiveTarget(objective: Objective): { [string]: any }?
	if objective.type == "recruit" then
		return { kind = "station", id = "invocation" }
	elseif objective.type == "train" then
		return { kind = "station", id = "training" }
	elseif objective.type == "drill_score" then
		return { kind = "location", id = "College", location = "College" } -- les ateliers sont sur la pelouse du Collège
	end
	return targetInfo(objective.target)
end

local function objectiveProgress(
	ctx: Ctx,
	objective: Objective,
	entry: { obj: number, n: number }?,
	index: number
): (number, boolean)
	if entry == nil then
		return objective.count, true -- terminée ou réclamée
	end
	if index < entry.obj then
		return objective.count, true
	end
	if objective.type == "level" then
		return math.min(objective.count, ctx.level), false
	elseif objective.type == "drill_score" then
		-- Les 7 ateliers se font dans l'ordre voulu par le joueur : chacun s'affiche rempli dès que son score est atteint.
		local met = stateMet(ctx, objective) == true
		return if met then objective.count else 0, met
	end
	return if index == entry.obj then math.min(objective.count, entry.n) else 0, false
end

local function publicQuest(ctx: Ctx, quest: Quest): { [string]: any }
	local data = ctx.data
	local log = data.questLog
	local state: string
	local lock: string? = nil
	local entry: { obj: number, n: number }? = nil
	local dailyProgress = 0
	if quest.kind == "daily" then
		LiveService.ensureDaily(data)
		dailyProgress = data.quests.progress[quest.id] or 0
		local target = quest.objectives[1].count
		state = if not unlockMet(ctx, quest)
			then "locked"
			elseif data.quests.claimed[quest.id] then "claimed"
			elseif dailyProgress >= target then "done"
			else "active"
	else
		entry = log.active[quest.id]
		state = if log.claimed[quest.id]
			then "claimed"
			elseif log.done[quest.id] then "done"
			elseif entry then "active"
			else "locked"
	end
	if state == "locked" then
		lock = firstUnmet(ctx, quest)
		-- Quête verrouillée : seulement de quoi afficher la carte et la condition (pas de spoil du texte).
		return {
			id = quest.id,
			kind = quest.kind,
			chapter = quest.chapter,
			title = quest.title,
			summary = quest.summary,
			state = state,
			lock = lock,
			objectives = {},
			current = 0,
			rewards = {},
			tracked = false,
		}
	end
	local objectives = {}
	for index, objective in quest.objectives do
		local progress, done
		if quest.kind == "daily" then
			progress, done = math.min(objective.count, dailyProgress), dailyProgress >= objective.count
		else
			progress, done =
				objectiveProgress(ctx, objective, if state == "active" then entry else nil, index)
		end
		table.insert(objectives, {
			type = objective.type,
			target = objective.target,
			count = objective.count,
			hint = objective.hint,
			progress = progress,
			done = done,
		})
	end
	local current = #quest.objectives + 1
	if state == "active" then
		current = if entry then entry.obj else 1
	end
	return {
		id = quest.id,
		kind = quest.kind,
		chapter = quest.chapter,
		title = quest.title,
		summary = quest.summary,
		text = quest.text,
		state = state,
		objectives = objectives,
		current = current,
		rewards = copyRewards(quest.rewards),
		tracked = log.tracked == quest.id,
	}
end

-- Nombre de récompenses à réclamer, par genre.
local function claimableCounts(ctx: Ctx): { total: number, story: number, daily: number, weekly: number }
	local counts = { total = 0, story = 0, daily = 0, weekly = 0 }
	for _, quest in Quests.LIST do
		local ready = false
		if quest.kind == "daily" then
			LiveService.ensureDaily(ctx.data)
			ready = unlockMet(ctx, quest)
				and not ctx.data.quests.claimed[quest.id]
				and (ctx.data.quests.progress[quest.id] or 0) >= quest.objectives[1].count
		else
			ready = ctx.data.questLog.done[quest.id] == true and not ctx.data.questLog.claimed[quest.id]
		end
		if ready then
			counts.total += 1
			(counts :: any)[quest.kind] += 1
		end
	end
	return counts
end

-- Quête suivie : de quoi remplir la carte de suivi (intitulé, consigne, objectif courant, repère de la flèche).
local function publicTracked(ctx: Ctx): { [string]: any }?
	local log = ctx.data.questLog
	local quest = if log.tracked ~= "" then Quests.get(log.tracked) else nil
	if not quest or not trackable(ctx, quest.id) then
		return nil
	end
	local view = publicQuest(ctx, quest)
	local objective = view.objectives[view.current]
	local result: { [string]: any } = {
		id = quest.id,
		kind = quest.kind,
		title = quest.title,
		summary = quest.summary,
		state = view.state,
		current = view.current,
		total = #quest.objectives,
	}
	if view.state == "done" or objective == nil then
		-- Quête terminée : va la rendre à la manager (daily : réclamer depuis le tableau).
		result.state = "done"
		result.hint = "Collège des Tilleuls — la manager"
		result.target = if quest.kind == "story" then targetInfo("npc:manager") else nil
	else
		result.objective = objective
		result.hint = objective.hint
		local raw = quest.objectives[view.current]
		result.target = objectiveTarget(raw)
	end
	return result
end

-- Tutos des chapitres clés (Config/ChapterTutos) : déclenchés quand leur quête démarre ou se termine, une seule fois
-- par joueur (PlayerData.chapterTutos), puis revus dans « Revoir les explications » de Lina.
local function fireChapterTutos(ctx: Ctx, questId: string, on: string)
	local shown = ctx.data.chapterTutos
	for _, tuto in ChapterTutos.forTrigger(questId, on) do
		if not shown[tuto.id] then
			shown[tuto.id] = true
			Remotes.ChapterTuto:FireClient(ctx.player, tuto.id)
		end
	end
end

local function notify(ctx: Ctx, notes: { Note })
	if #notes == 0 then
		return
	end
	for _, note in notes do
		if note.reason == "started" then
			fireChapterTutos(ctx, note.id, "started")
		elseif note.reason == "completed" then
			fireChapterTutos(ctx, note.id, "done")
		end
	end
	local seen: { [string]: boolean } = {}
	local claimable = claimableCounts(ctx)
	local tracked = publicTracked(ctx)
	for _, note in notes do
		local key = note.reason .. ":" .. note.id
		if not seen[key] then
			seen[key] = true
			local quest = if note.id ~= "" then Quests.get(note.id) else nil
			Remotes.QuestUpdate:FireClient(ctx.player, {
				reason = note.reason,
				id = note.id,
				quest = if quest then publicQuest(ctx, quest) else nil,
				tracked = tracked,
				claimable = claimable,
			})
		end
	end
end

-- ─── Point d'entrée de la mise à jour ─────────────────────────────────────

function QuestService.refresh(player: Player)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local ctx = makeCtx(player, data)
	notify(ctx, ensure(ctx))
end

-- Compte un événement pour toutes les quêtes actives dont l'objectif courant correspond.
-- `match` renvoie la quantité à ajouter (0 = cet objectif n'est pas concerné).
local function applyEvent(player: Player, match: (Objective) -> number)
	local data = PlayerData.get(player)
	if not data then
		return
	end
	local ctx = makeCtx(player, data)
	local notes = ensure(ctx) -- quêtes débloquées par ce qui vient de se passer
	for _, quest in Quests.LIST do
		local entry = data.questLog.active[quest.id]
		if quest.kind ~= "daily" and entry and entry.obj <= #quest.objectives then
			local add = match(quest.objectives[entry.obj])
			if add > 0 then
				entry.n += add
				table.insert(notes, { reason = "progress", id = quest.id })
			end
		end
	end
	for _, note in ensure(ctx) do
		table.insert(notes, note)
	end
	notify(ctx, notes)
end

function QuestService.onTalk(player: Player, npcId: string)
	applyEvent(player, function(objective)
		return if objective.type == "talk" and objective.target == "npc:" .. npcId then objective.count else 0
	end)
end

function QuestService.onRecruit(player: Player, amount: number)
	applyEvent(player, function(objective)
		return if objective.type == "recruit" then amount else 0
	end)
end

function QuestService.onTrain(player: Player, amount: number)
	applyEvent(player, function(objective)
		return if objective.type == "train" then amount else 0
	end)
end

export type MatchInfo = {
	outcome: string, -- "win" | "draw" | "loss"
	training: boolean,
	story: string?, -- équipe de l'histoire (match d'histoire seulement, pas un nœud de route)
	routeId: string?,
	routeNode: string?,
	grade: string?, -- note S / A / B / C d'une victoire de route
	fieldLocation: string?, -- lieu du capitaine défié (4v4 de terrain)
}

-- Fin d'un match (MatchService.finish) : « win » compte les victoires qui correspondent à la cible.
function QuestService.onMatch(player: Player, info: MatchInfo)
	if info.training then
		QuestService.refresh(player) -- l'XP d'un match d'entraînement peut faire monter le niveau d'équipe
		return
	end
	applyEvent(player, function(objective)
		if objective.type ~= "win" or info.outcome ~= "win" then
			return 0
		end
		local target = objective.target
		if target == "any" then
			return 1
		end
		local field = string.match(target, "^field4v4:(.+)$")
		if field then
			return if info.fieldLocation ~= nil and (field == "any" or field == info.fieldLocation)
				then 1
				else 0
		end
		local team = string.match(target, "^story:(.+)$")
		if team then
			return if info.routeId == nil and info.story == team then 1 else 0
		end
		local routeId, nodeId, grade = string.match(target, "^route:([%w_]+):?([%w_]*):?([%w_]*)$")
		if routeId and info.routeId then
			local okRoute = routeId == "any" or routeId == info.routeId
			local okNode = nodeId == "" or nodeId == "any" or nodeId == info.routeNode
			local okGrade = grade == "" or grade == info.grade
			return if okRoute and okNode and okGrade then 1 else 0
		end
		return 0
	end)
end

-- ─── Réclamer ───────────────────────────────────────────────────────────────

local function giveXp(data: PlayerData.Data, amount: number)
	if amount <= 0 then
		return
	end
	local starters: { [string]: boolean } = {}
	for _, format in { "quick", "full" } do
		for _, uid in (data.lineups :: any)[format] do
			if type(uid) == "string" and uid ~= "" then
				starters[uid] = true
			end
		end
	end
	for _, owned in data.roster do
		if starters[owned.uid] then
			local def = PlayerCatalog.get(owned.playerId)
			local cap = if def then Progression.maxLevel(def.rarity) else nil
			owned.level, owned.xp = Progression.addXP(owned.level, owned.xp, amount, cap)
		end
	end
end

-- Réclame une quête (sans cooldown : appelé après contrôle par claim). Renvoie la réponse.
local function claimOne(ctx: Ctx, quest: Quest, skipCooldown: boolean): { [string]: any }
	local data = ctx.data
	if quest.kind == "daily" then
		if not unlockMet(ctx, quest) then
			return { ok = false, error = "locked" }
		end
		local result = LiveService.claimDaily(ctx.player, quest.id, skipCooldown)
		if result.ok then
			result.id = quest.id
		end
		return result
	end
	local log = data.questLog
	if log.claimed[quest.id] then
		return { ok = false, error = "claimed" }
	end
	if not log.done[quest.id] then
		return { ok = false, error = "incomplete" }
	end
	log.claimed[quest.id] = true
	local rewards = quest.rewards
	LiveService.grant(ctx.player, data, rewards)
	giveXp(data, rewards.xp or 0)
	if (rewards.prestige or 0) > 0 then
		Analytics.currencyEarned(
			ctx.player,
			"Prestige",
			rewards.prestige or 0,
			data.prestige,
			"Quest_" .. quest.id
		)
	end
	if (rewards.notoriety or 0) > 0 then
		Analytics.currencyEarned(
			ctx.player,
			"Notoriety",
			rewards.notoriety or 0,
			data.notoriety,
			"Quest_" .. quest.id
		)
	end
	return {
		ok = true,
		id = quest.id,
		reward = copyRewards(rewards),
		unlocks = rewards.unlocks,
		cinematic = rewards.cinematic,
	}
end

local function claim(player: Player, questId: unknown): { [string]: any }
	if type(questId) ~= "string" then
		return { ok = false, error = "invalid" }
	end
	local data = PlayerData.get(player)
	if not data then
		return { ok = false, error = "not_loaded" }
	end
	if not LiveService.allowed(player) then
		return { ok = false, error = "cooldown" }
	end
	local ctx = makeCtx(player, data)
	notify(ctx, ensure(ctx))
	local response: { [string]: any }
	if questId == "all" then
		local claimed: { string } = {}
		local totals: { [string]: number } = { prestige = 0, notoriety = 0, xp = 0 }
		for _, quest in Quests.LIST do
			local result = claimOne(ctx, quest, true)
			if result.ok then
				table.insert(claimed, quest.id)
				local reward = result.reward :: { [string]: any }
				for key in totals do
					totals[key] += (reward[key] :: number?) or 0
				end
			end
		end
		if #claimed == 0 then
			return { ok = false, error = "nothing" }
		end
		response = { ok = true, claimed = claimed, reward = totals }
	else
		local quest = Quests.get(questId)
		if not quest then
			return { ok = false, error = "invalid" }
		end
		response = claimOne(ctx, quest, true)
		if not response.ok then
			return response
		end
	end
	-- Une quête réclamée libère la suivante et le suivi.
	local notes = ensure(ctx)
	if response.id then
		table.insert(notes, { reason = "claimed", id = response.id })
	else
		table.insert(notes, { reason = "claimed", id = "" })
	end
	notify(ctx, notes)
	response.claimable = claimableCounts(ctx)
	return response
end

-- ─── Dialogues ────────────────────────────────────────────────────────────

-- État des routes visibles pour un PNJ : branches terminées, coffres prêts, branche en cours.
local function routesInfo(player: Player, npc: Npcs.Npc)
	local context = RouteService.context(player)
	local info = {
		visible = false,
		chestReady = false,
		endChestReady = false,
		inProgress = false,
		allDone = true,
		anyOpen = false,
		currentRoute = nil :: string?,
		currentBranch = nil :: number?,
		stadeVisible = false,
	}
	if not context then
		return info
	end
	local bestWon = -1
	for _, route in Routes.LIST do
		local visible = Routes.conditionsMet(route.visible, context)
		if route.id == "grand_stade" and visible then
			info.stadeVisible = true
		end
		local progress = if visible and (npc.routeId == nil or npc.routeId == route.id)
			then RouteService.progress(player, route.id)
			else nil
		if progress then
			info.visible = true
			local states = Routes.states(route, progress, context)
			local wonCount = 0
			local firstIncomplete: number? = nil
			for _, branch in route.branches do
				if Routes.branchOpen(branch, context) then
					info.anyOpen = true
					local complete = true
					for _, item in branch.items do
						if item.kind == "match" then
							if states[item.id] == "done" then
								wonCount += 1
							else
								complete = false
							end
						elseif states[item.id] == "ready" then
							info.chestReady = true
						end
					end
					if states[branch.endChest.id] == "ready" then
						info.endChestReady = true
					end
					if not complete or not progress.claimed[branch.endChest.id] then
						info.allDone = false
					end
					if not complete and firstIncomplete == nil then
						firstIncomplete = branch.index
					end
				end
			end
			-- Branche en cours : la première branche ouverte non terminée de la route la plus avancée.
			if firstIncomplete and wonCount > bestWon then
				bestWon = wonCount
				info.currentRoute = route.id
				info.currentBranch = firstIncomplete
				info.inProgress = true
			end
		end
	end
	return info
end

local function buildDialog(player: Player, ctx: Ctx, npc: Npcs.Npc, wasSeen: boolean): { [string]: any }?
	local data = ctx.data
	local log = data.questLog
	local counts = claimableCounts(ctx)
	local states: { [string]: boolean } = {}
	local flags: { [string]: boolean } = { claimable = counts.total > 0 }
	local questTitle: string? = nil
	local extra: { [string]: any } = {}
	if npc.dialogue == "manager" then
		local quest, entry = activeStoryQuest(data)
		questTitle = if quest then quest.title else nil
		states.premiere_visite = not wasSeen
		states.quete_a_rendre = counts.total > 0
		local objective = if quest and entry then quest.objectives[entry.obj] else nil
		states.niveau_requis = objective ~= nil
			and objective.type == "level"
			and not (stateMet(ctx, objective) == true)
		states.quete_en_cours = quest ~= nil
		states.apres_revanche = log.claimed.p1_c6_revanche == true
		local topics = {}
		for _, topic in NpcDialogues.TOPICS do
			if topic.requires == nil or conditionMet(ctx, topic.requires) then
				table.insert(topics, { id = topic.id, title = topic.title, lines = table.clone(topic.lines) })
			end
		end
		-- Tutos des chapitres clés déjà montrés (ou dont la quête est atteinte) : à revoir.
		for _, tuto in ChapterTutos.LIST do
			local trigger = tuto.trigger
			local reached = data.chapterTutos[tuto.id] == true
				or (trigger ~= nil and (log.done[trigger.quest] == true or log.active[trigger.quest] ~= nil))
			if not tuto.pending and reached then
				table.insert(
					topics,
					{ id = "tuto_" .. tuto.id, title = tuto.title, lines = table.clone(tuto.lines) }
				)
			end
		end
		extra.topics = topics
	else
		local info = routesInfo(player, npc)
		flags.branch_in_progress = info.inProgress
		states.verrouille = not info.visible
		states.premiere_visite = info.visible and not wasSeen
		states.nouvelle_route = info.visible
			and npc.routeId ~= "college"
			and info.stadeVisible
			and not log.seen["route:grand_stade"]
		states.branche_terminee = info.endChestReady
		states.coffre_dispo = info.chestReady
		states.tout_fini = info.anyOpen and info.allDone
		extra.currentRoute = info.currentRoute
		extra.currentBranch = info.currentBranch
		extra.routeId = npc.routeId
		if info.stadeVisible and npc.routeId ~= "college" then
			log.seen["route:grand_stade"] = true
		end
	end
	local resolved = NpcDialogues.resolve(npc.dialogue, {
		states = states,
		flags = flags,
		coachName = data.firstName or "coach",
		questTitle = questTitle,
		claimable = counts.total,
		level = ctx.level,
	})
	if not resolved then
		return nil
	end
	local dialog: { [string]: any } = {
		npcId = npc.id,
		name = resolved.name,
		role = resolved.role,
		state = resolved.state,
		lines = resolved.lines,
		choices = resolved.choices,
		claimable = counts.total,
	}
	for key, value in extra do
		dialog[key] = value
	end
	return dialog
end

local function talk(player: Player, npcId: unknown): { [string]: any }
	local now = os.clock()
	if now - (lastTalk[player] or 0) < TALK_COOLDOWN then
		return { ok = false, error = "cooldown" }
	end
	lastTalk[player] = now
	local npc = Npcs.get(npcId)
	local data = PlayerData.get(player)
	if not npc or not data then
		return { ok = false, error = if data then "invalid" else "not_loaded" }
	end
	-- Distance et lieu revalidés par le serveur (l'admin en test peut parler de loin).
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local near = root ~= nil
		and root:IsA("BasePart")
		and Npcs.near(npc, player:GetAttribute("Location"), (root :: BasePart).Position)
	if not near and player:GetAttribute("AdminBypass") ~= true then
		return { ok = false, error = "too_far" }
	end
	local wasSeen = data.questLog.seen[npc.id] == true
	QuestService.onTalk(player, npc.id) -- fait avancer la quête « talk » si c'est l'objectif courant
	local ctx = makeCtx(player, data)
	local dialog = buildDialog(player, ctx, npc, wasSeen)
	data.questLog.seen[npc.id] = true
	if not dialog then
		return { ok = false, error = "invalid" }
	end
	return { ok = true, dialog = dialog }
end

-- ─── État complet (GetQuests) ───────────────────────────────────────────────

local function snapshot(player: Player): { [string]: any }
	local data = PlayerData.get(player)
	if not data then
		return { ok = false, error = "not_loaded" }
	end
	local ctx = makeCtx(player, data)
	notify(ctx, ensure(ctx))
	local quests = {}
	for _, quest in Quests.LIST do
		table.insert(quests, publicQuest(ctx, quest))
	end
	return {
		ok = true,
		quests = quests,
		tracked = publicTracked(ctx),
		claimable = claimableCounts(ctx),
		level = ctx.level,
		day = data.quests.day,
		dailyResetAt = dailyResetAt(),
		weeklyResetAt = weeklyResetAt(),
		manager = { id = "manager", location = "College", position = Npcs.BY_ID.manager.position },
	}
end

local function track(player: Player, questId: unknown): { [string]: any }
	if not RateLimit.allowed(player, "TrackQuest", 0.25) then
		return { ok = false, error = "cooldown" }
	end
	if type(questId) ~= "string" then
		return { ok = false, error = "invalid" }
	end
	local data = PlayerData.get(player)
	if not data then
		return { ok = false, error = "not_loaded" }
	end
	local ctx = makeCtx(player, data)
	notify(ctx, ensure(ctx))
	if questId ~= "" and not trackable(ctx, questId) then
		return { ok = false, error = "invalid" }
	end
	data.questLog.tracked = questId
	local tracked = publicTracked(ctx)
	Remotes.QuestUpdate:FireClient(player, {
		reason = "tracked",
		id = questId,
		tracked = tracked,
		claimable = claimableCounts(ctx),
	})
	return { ok = true, tracked = tracked }
end

function QuestService.start()
	Remotes.GetQuests.OnServerInvoke = function(player: Player)
		if not RateLimit.allowed(player, "GetQuests", 0.25) then
			return { ok = false, error = "cooldown" }
		end
		return snapshot(player)
	end
	Remotes.ClaimQuest.OnServerInvoke = claim
	Remotes.TrackQuest.OnServerInvoke = track
	Remotes.TalkToNpc.OnServerInvoke = talk

	-- « recruit » et « train » arrivent par LiveService.addProgress (déjà branché dans RecruitService et
	-- TrainingService) : un seul point d'appel pour les quêtes du jour et d'histoire.
	LiveService.onProgress(function(player, kind, amount)
		if kind == "recruit" then
			QuestService.onRecruit(player, amount)
		elseif kind == "train" then
			QuestService.onTrain(player, amount)
		end
	end)

	-- Fin d'une étape du tutoriel : cadeau d'invocation (une fois) puis déblocage des quêtes (tutorial:done).
	CoachService.onTutorialStep(function(player, data, completed)
		local step = Tutorial.get(completed)
		if step and step.id == Tutorial.GIFT_STEP and step.reward and step.reward.notoriety then
			giveGift(makeCtx(player, data), "tutorial", step.reward.notoriety)
		end
		QuestService.refresh(player)
	end)

	-- Objectif « goto » : le lieu du joueur est surveillé (attribut « Location »).
	PlayerData.onLoaded(function(player, _data)
		local previous = locationWatch[player]
		if previous then
			previous:Disconnect()
		end
		locationWatch[player] = player:GetAttributeChangedSignal("Location"):Connect(function()
			QuestService.refresh(player)
		end)
		QuestService.refresh(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		lastTalk[player] = nil
		local watch = locationWatch[player]
		if watch then
			watch:Disconnect()
			locationWatch[player] = nil
		end
	end)
end

return QuestService
