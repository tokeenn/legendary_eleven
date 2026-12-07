--!strict
-- Routes de match 11v11 du palier 1 (Config/Routes). Le serveur fait autorité :
-- - GetRoutes() renvoie les états ; l'équipe d'un nœud verrouillé ou inconnu n'est jamais envoyée ;
-- - le lancement d'un match passe par StartMatch("route", "<route>:<nœud>") (MatchService revalide le nœud) ;
-- - ClaimRouteChest(route, coffre) tire le contenu côté serveur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config")
local Routes = require(Config:WaitForChild("Routes"))
local Teams = require(Config:WaitForChild("Teams"))

local Remotes = require(script.Parent.Remotes)
local PlayerData = require(script.Parent.PlayerData)
local Analytics = require(script.Parent.Analytics)
local CoachService = require(script.Parent.CoachService)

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

-- Nœud jouable ? Renvoie l'élément de route si le match est « open » (ou déjà gagné : rejouer est permis).
function RouteService.playable(player: Player, routeId: string, nodeId: string): Routes.Item?
	local route = Routes.get(routeId)
	local progress = RouteService.progress(player, routeId)
	if not route or not progress then
		return nil
	end
	local item = Routes.find(route, nodeId)
	if not item or item.kind ~= "match" then
		return nil
	end
	local state = Routes.states(route, progress)[nodeId]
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

local function publicRoute(route: Routes.Route, progress: Progress)
	local states = Routes.states(route, progress)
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
		local unlockName: string? = nil
		if b.unlock and states[b.unlock] ~= "locked" and states[b.unlock] ~= "unknown" then
			local item = Routes.find(route, b.unlock)
			unlockName = if item then item.name else nil
		end
		table.insert(branches, {
			index = b.index,
			title = b.title,
			fromC = if b.from then b.from.c else nil,
			fromR = if b.from then b.from.r else nil,
			open = Routes.branchOpen(b, progress),
			unlockName = unlockName,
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
		startC = route.start.c,
		startR = route.start.r,
		branches = branches,
	}
end

function RouteService.snapshot(player: Player)
	local list = {}
	for _, route in Routes.LIST do
		local progress = RouteService.progress(player, route.id)
		if progress then
			table.insert(list, publicRoute(route, progress))
		end
	end
	return list
end

function RouteService.start()
	Remotes.GetRoutes.OnServerInvoke = function(player: Player)
		return { ok = true, routes = RouteService.snapshot(player) }
	end

	Remotes.ClaimRouteChest.OnServerInvoke = function(player: Player, routeId: unknown, chestId: unknown)
		if type(routeId) ~= "string" or type(chestId) ~= "string" then
			return { ok = false, error = "bad_request" }
		end
		local route = Routes.get(routeId)
		local progress = RouteService.progress(player, routeId)
		local data = PlayerData.get(player)
		if not route or not progress or not data then
			return { ok = false, error = "not_loaded" }
		end
		local item = Routes.find(route, chestId)
		if not item or item.kind ~= "chest" or Routes.states(route, progress)[chestId] ~= "ready" then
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
