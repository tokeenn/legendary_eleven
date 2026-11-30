--!strict
-- Progression des joueurs (docs/design/PROGRESSION.md, GD-001) : objets d'XP et migration des anciens profils.
-- • Le niveau ne monte que par les matchs (MatchService) et par les objets d'XP (ici), jusqu'au plafond de la rareté.
-- • Migration : les anciens points d'entraînement par stat sont convertis en Étincelles (1 point = 1 objet).
-- Tout est validé ici ; le client n'envoie que « tel objet, tant de fois, sur tel joueur ».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local PlayerCatalog = require(Config:WaitForChild("PlayerCatalog"))
local XpItems = require(Config:WaitForChild("XpItems"))
local Progression = require(Shared:WaitForChild("Progression"))

local PlayerData = require(script.Parent.PlayerData)
local Remotes = require(script.Parent.Remotes)
local CoachService = require(script.Parent.CoachService)

local COOLDOWN = 0.3

local ProgressionService = {}

local lastUse: { [Player]: number } = {}

-- Anciens points d'entraînement → Étincelles (une seule fois : les points sont remis à zéro).
local function migrateTraining(data: PlayerData.Data)
	local converted = 0
	for _, owned in data.roster do
		-- Plafond de rareté (GD-001) : un joueur au-dessus y est ramené.
		local def = PlayerCatalog.get(owned.playerId)
		if def and owned.level > Progression.maxLevel(def.rarity) then
			owned.level = Progression.maxLevel(def.rarity)
			owned.xp = 0
		end
		for stat, points in owned.trained do
			if type(points) == "number" and points > 0 then
				converted += math.floor(points)
			end
			owned.trained[stat] = nil
		end
	end
	if converted > 0 then
		local id = XpItems.TRAINING_POINT_ITEM
		data.inventory[id] = (data.inventory[id] or 0) + converted
	end
end

-- Donne des objets d'XP (récompenses de match, de boss, d'événement, achats…). Serveur uniquement.
function ProgressionService.grantItems(data: PlayerData.Data, itemId: string, count: number)
	if XpItems.get(itemId) and count > 0 then
		data.inventory[itemId] = (data.inventory[itemId] or 0) + math.floor(count)
	end
end

function ProgressionService.start()
	PlayerData.onLoaded(function(player, data)
		migrateTraining(data)
		-- Test en Studio uniquement : attribut « DevGrantXpItem » = "spark:5" sur le joueur → ajoute ces objets.
		if RunService:IsStudio() then
			player:GetAttributeChangedSignal("DevGrantXpItem"):Connect(function()
				local spec = player:GetAttribute("DevGrantXpItem")
				if type(spec) ~= "string" then
					return
				end
				local itemId, count = string.match(spec, "^(%w+):(%d+)$")
				if itemId and XpItems.get(itemId) then
					ProgressionService.grantItems(data, itemId, math.min(tonumber(count) or 0, 99))
					CoachService.push(player)
				end
			end)
		end
	end)

	Remotes.UseXpItem.OnServerInvoke = function(player: Player, uid: unknown, itemId: unknown, count: unknown)
		local now = os.clock()
		if now - (lastUse[player] or 0) < COOLDOWN then
			return { ok = false, error = "cooldown" }
		end
		lastUse[player] = now

		local item = XpItems.get(itemId)
		if type(uid) ~= "string" or not item or type(count) ~= "number" or count ~= count then
			return { ok = false, error = "invalid" }
		end
		local wanted = math.clamp(math.floor(count), 1, XpItems.MAX_USE)
		local data = PlayerData.get(player)
		if not data then
			return { ok = false, error = "not_loaded" }
		end
		local owned = nil
		for _, entry in data.roster do
			if entry.uid == uid then
				owned = entry
				break
			end
		end
		local def = if owned then PlayerCatalog.get(owned.playerId) else nil
		if not owned or not def then
			return { ok = false, error = "invalid" }
		end
		local have = data.inventory[item.id] or 0
		if have <= 0 then
			return { ok = false, error = "no_item" }
		end
		local cap = Progression.maxLevel(def.rarity)
		if owned.level >= cap then
			return { ok = false, error = "max_level" }
		end
		-- Ne consommer que le nécessaire pour atteindre le plafond (pas de gaspillage).
		local needed = Progression.xpToCap(owned.level, owned.xp, cap)
		local used = math.min(wanted, have, math.max(1, math.ceil(needed / item.xp)))
		data.inventory[item.id] = have - used
		if data.inventory[item.id] <= 0 then
			data.inventory[item.id] = nil -- pas de zéro qui traîne dans les données
		end
		owned.level, owned.xp = Progression.addXP(owned.level, owned.xp, used * item.xp, cap)
		CoachService.push(player)
		return { ok = true, used = used, level = owned.level, xp = owned.xp, maxLevel = cap }
	end

	Players.PlayerRemoving:Connect(function(player)
		lastUse[player] = nil
	end)
end

return ProgressionService
