--!strict
-- Routes de match 11v11 du palier 1 (Config/Routes). Le serveur fait autorité :
-- - GetRoutes() renvoie les états ; l'équipe d'un nœud verrouillé ou inconnu n'est jamais envoyée ;
-- - le lancement d'un match passe par StartMatch("route", "<route>:<nœud>") (MatchService revalide le nœud) ;
-- - ClaimRouteChest(route, coffre) tire le contenu côté serveur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Routes = require(Config:WaitForChild("Routes"))
local Teams = require(Config:WaitForChild("Teams"))
local Npcs = require(Config:WaitForChild("Npcs"))

local Remotes = require(script.Parent.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Analytics = require(script.Parent.Analytics)
local CoachService = require(script.Parent.CoachService)
local RateLimit = require(script.Parent.RateLimit)
local TeamLevel = require(script.Parent.TeamLevel)

local RouteService = {}

local rng = Random.new()

type Progress = Routes.Progress

-- Progression d'un coach sur une route (créée au besoin dans les données).
function RouteService.progress(player: Player, routeId: string): Progress?
	local data = PlayerData.get(player)
	if not data or not Routes.get(routeId) then
		return nil
	end
	local progress = data.routes[routeId]
	if not progress then
		progress = { won = {}, claimed = {} }
		data.routes[routeId] = progress
	end
	return progress
end

-- Contexte des conditions d'ouverture des branches (Config/Routes.Context) : histoire battue, quêtes terminées,
-- niveau d'équipe, progression de toutes les routes. Calculé côté serveur à chaque demande.
function RouteService.context(player: Player): Routes.Context?
	local data = PlayerData.get(player)
	if not data then
		return nil
	end
	for _, route in Routes.LIST do
		RouteService.progress(player, route.id) -- crée la progression manquante
	end
	return {
		storyBeaten = data.storyBeaten,
		quests = data.questLog.done,
		level = TeamLevel.of(data),
		routes = data.routes,
	}
end

-- Nœud jouable ? Renvoie l'élément de route si le match est « open » (ou déjà gagné : rejouer est permis).
function RouteService.playable(player: Player, routeId: string, nodeId: string): Routes.Item?
	local route = Routes.get(routeId)
	local progress = RouteService.progress(player, routeId)
	local context = RouteService.context(player)
	if not route or not progress or not context then
		return nil
	end
	if not Routes.conditionsMet(route.visible, context) then
		return nil
	end
	local item = Routes.find(route, nodeId)
	if not item or item.kind ~= "match" then
		return nil
	end
	local state = Routes.states(route, progress, context)[nodeId]
	return if state == "open" or state == "done" then item else nil
end

-- Victoire sur un nœud : note gardée (la meilleure). Renvoie true à la première victoire.
function RouteService.recordWin(player: Player, routeId: string, nodeId: string, goalDiff: number): boolean
	local progress = RouteService.progress(player, routeId)
	if not progress then
		return false
	end
	local grade = Routes.grade(goalDiff)
	local before = progress.won[nodeId]
	local order = { S = 4, A = 3, B = 2, C = 1 }
	if not before or (order[grade] or 0) > (order[before] or 0) then
		progress.won[nodeId] = grade
	end
	return before == nil
end

-- Nom d'un nœud cité par une condition « route:<route>:<nœud> » : « ??? » tant que ce nœud (de n'importe quelle
-- route) est verrouillé ou inconnu pour ce coach, pour ne pas révéler les équipes à venir.
local HIDDEN_NAME = "???"

local function conditionNodeName(routeId: string, nodeId: string, context: Routes.Context): string?
	local other = Routes.get(routeId)
	local item = if other then Routes.find(other, nodeId) else nil
	local progress = context.routes[routeId]
	if not other or not item or not progress then
		return nil
	end
	local state = Routes.states(other, progress, context)[nodeId]
	if state == "locked" or state == "unknown" then
		return HIDDEN_NAME
	end
	return item.name
end

-- Texte d'une condition d'ouverture, sans nom de nœud encore caché.
local function safeConditionText(condition: string, context: Routes.Context): string
	local routeId, nodeId = string.match(condition, "^route:([%w_]+):([%w_]+)$")
	if routeId and nodeId then
		local name = conditionNodeName(routeId, nodeId, context)
		if name == HIDDEN_NAME then
			return "Gagne " .. HIDDEN_NAME
		end
	end
	return Routes.conditionText(condition)
end

local function publicRoute(route: Routes.Route, progress: Progress, context: Routes.Context)
	-- Route encore invisible : ni branches ni nœuds (rien à deviner), seulement l'id, le nom et visible = false.
	if not Routes.conditionsMet(route.visible, context) then
		return { id = route.id, name = route.displayName, visible = false }
	end
	local states = Routes.states(route, progress, context)
	local branches = {}
	for _, b in route.branches do
		local items = {}
		local matchCount = 0
		for _, item in b.items do
			if item.kind == "match" then
				matchCount += 1
			end
		end
		local matchIndex = 0
		for _, item in b.items do
			local state = states[item.id]
			local entry: { [string]: any } =
				{ id = item.id, kind = item.kind, c = item.cell.c, r = item.cell.r, state = state }
			if item.kind == "match" then
				matchIndex += 1
				entry.index = matchIndex
				entry.total = matchCount
				if state ~= "locked" and state ~= "unknown" then
					local team = Teams.get(item.team or "")
					entry.name = item.name
					entry.level = item.level
					entry.crest = if team then team.crest else nil
					entry.grade = progress.won[item.id]
				end
			else
				entry.rarity = item.rarity
			end
			table.insert(items, entry)
		end
		-- Conditions d'ouverture : texte de chacune et si elle est remplie. `unlockName` (ancien champ) = nom du
		-- match à gagner pour la première condition « route » non remplie (si ce match est déjà connu).
		local conditions = {}
		local unlockName: string? = nil
		local unlockText: string? = nil
		for _, condition in b.unlock do
			local met = Routes.conditionMet(condition, context)
			local conditionText = safeConditionText(condition, context)
			table.insert(conditions, { text = conditionText, met = met })
			if not met and unlockText == nil then
				unlockText = conditionText
				local routeId, nodeId = string.match(condition, "^route:([%w_]+):([%w_]+)$")
				if routeId and nodeId then
					unlockName = conditionNodeName(routeId, nodeId, context)
				end
			end
		end
		table.insert(branches, {
			index = b.index,
			title = b.title,
			fromC = if b.from then b.from.c else nil,
			fromR = if b.from then b.from.r else nil,
			open = Routes.branchOpen(b, context),
			unlockName = unlockName,
			unlockText = unlockText,
			conditions = conditions,
			items = items,
			endChest = {
				id = b.endChest.id,
				c = b.endChest.cell.c,
				r = b.endChest.cell.r,
				rarity = b.endChest.rarity,
				state = states[b.endChest.id],
			},
		})
	end
	return {
		id = route.id,
		name = route.displayName,
		visible = true,
		startC = route.start.c,
		startR = route.start.r,
		branches = branches,
	}
end

-- `routeIds` (optionnel) : ne renvoyer que ces routes (celles du PNJ à qui le coach parle).
function RouteService.snapshot(player: Player, routeIds: { string }?)
	local list = {}
	local context = RouteService.context(player)
	if not context then
		return list
	end
	for _, route in Routes.LIST do
		local progress = if routeIds == nil or table.find(routeIds, route.id)
			then RouteService.progress(player, route.id)
			else nil
		if progress then
			table.insert(list, publicRoute(route, progress, context))
		end
	end
	return list
end

function RouteService.start()
	Remotes.GetRoutes.OnServerInvoke = function(player: Player, filter: unknown)
		if not RateLimit.allowed(player, "GetRoutes", 0.25) then
			return { ok = false, error = "cooldown" }
		end
		-- Filtre optionnel : id de PNJ (Npcs) ; le serveur en déduit les routes (jamais une liste du client).
		local npc = Npcs.get(filter)
		local routeIds = if npc and npc.routes then npc.routeIds else nil
		return { ok = true, routes = RouteService.snapshot(player, routeIds) }
	end

	Remotes.ClaimRouteChest.OnServerInvoke = function(player: Player, routeId: unknown, chestId: unknown)
		if not RateLimit.allowed(player, "ClaimRouteChest", 1) then
			return { ok = false, error = "cooldown" }
		end
		if type(routeId) ~= "string" or type(chestId) ~= "string" then
			return { ok = false, error = "bad_request" }
		end
		local route = Routes.get(routeId)
		local progress = RouteService.progress(player, routeId)
		local data = PlayerData.get(player)
		if not route or not progress or not data then
			return { ok = false, error = "not_loaded" }
		end
		local context = RouteService.context(player)
		local item = Routes.find(route, chestId)
		if
			not context
			or not item
			or item.kind ~= "chest"
			or Routes.states(route, progress, context)[chestId] ~= "ready"
		then
			return { ok = false, error = "chest_locked" }
		end
		local loot = Routes.CHEST[item.rarity or "common"]
		local prestige = rng:NextInteger(loot.prestige[1], loot.prestige[2])
		local notoriety = rng:NextInteger(loot.notoriety[1], loot.notoriety[2])
		progress.claimed[chestId] = true
		data.prestige += prestige
		data.notoriety += notoriety
		data.notorietyLifetime += notoriety
		local sku = "RouteChest_" .. (item.rarity or "common")
		Analytics.currencyEarned(player, "Prestige", prestige, data.prestige, sku)
		Analytics.currencyEarned(player, "Notoriety", notoriety, data.notoriety, sku)
		CoachService.push(player)
		return {
			ok = true,
			rewards = { prestige = prestige, notoriety = notoriety },
			routes = RouteService.snapshot(player),
		}
	end
end

return RouteService
