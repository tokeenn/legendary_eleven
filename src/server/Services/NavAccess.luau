--!strict
-- Contrôle d'accès commun aux déplacements (carte de navigation Navigate + bus / bouton GoTo) :
-- déblocage par l'histoire / les quêtes (Config/Navigation.unlock) et niveau d'équipe requis.
-- Studio et propriétaire de l'expérience : contrôles ignorés pour inspecter les lieux déjà livrés.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Navigation = require(Shared:WaitForChild("Config"):WaitForChild("Navigation"))

local PlayerData = require(script.Parent.PlayerData)

local NavAccess = {}

export type Result = {
	ok: boolean,
	error: string?,
	unlock: string?,
	required: number?,
	current: number?,
	lineup: number?,
}

-- Niveau d'équipe = moyenne des 11 titulaires (même calcul que MatchService/le menu Histoire).
local function teamLevel(player: Player): (number?, number)
	local data = PlayerData.get(player)
	if not data then
		return nil, 0
	end
	local levels: { [string]: number } = {}
	for _, owned in ipairs(data.roster) do
		levels[owned.uid] = owned.level
	end
	local slots = data.lineups and data.lineups.full
	if type(slots) ~= "table" then
		return nil, 0
	end
	local total, count = 0, 0
	for index = 1, 11 do
		local uid = slots[index]
		local level = if type(uid) == "string" then levels[uid] else nil
		if level then
			total += level
			count += 1
		end
	end
	if count < 11 then
		return nil, count
	end
	return math.max(1, math.floor(total / count + 0.5)), count
end

-- Le joueur peut-il aller à cette épingle ? { ok = true } ou { ok = false, error = ... }.
function NavAccess.check(player: Player, pin: Navigation.Pin): Result
	local bypass = RunService:IsStudio() or player.UserId == game.CreatorId
	if bypass then
		return { ok = true }
	end
	if pin.unlock then
		local data = PlayerData.get(player)
		local unlocked = if data
			then Navigation.unlockedFor(data.storyBeaten, data.questLog.done, data.questLog.active)
			else nil
		if not unlocked or not unlocked[pin.id] then
			return { ok = false, error = "nav_locked", unlock = pin.unlock }
		end
	end
	if pin.requiredLevel then
		local current, count = teamLevel(player)
		if current == nil or current < pin.requiredLevel then
			return {
				ok = false,
				error = "level_low",
				required = pin.requiredLevel,
				current = current,
				lineup = count,
			}
		end
	end
	return { ok = true }
end

-- Même contrôle à partir d'un lieu (attribut Location) : toutes les épingles de ce lieu doivent être accessibles.
function NavAccess.checkLocation(player: Player, location: string): Result
	for _, pin in Navigation.PINS do
		if pin.location == location then
			local result = NavAccess.check(player, pin)
			if not result.ok then
				return result
			end
		end
	end
	return { ok = true }
end

return NavAccess
